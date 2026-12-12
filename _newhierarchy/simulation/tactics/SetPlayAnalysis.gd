extends RefCounted

class_name SetPlayAnalysis

const GRAVITY: float = BallFlight.GRAVITY
const MAX_SET_VELOCITY: float = 10.0
const MIN_BINARY_SEARCH_SPEED: float = 0.1
const BINARY_SEARCH_STEPS: int = 18
const PERFECT_PASS_SETTER_X: float = 1.0

static func evaluate_attacking_options(
	set_origin: Vector3,
	team_side: float,
	team_match_data: TeamMatchData,
	setter: AthleteData,
	team_strategy: TeamStrategy
) -> Array[Dictionary]:
	var candidates := _eligible_attackers(team_match_data, setter)
	var options: Array[Dictionary] = []
	var strongest_spike: float = 1.0

	for attacker in candidates:
		strongest_spike = max(strongest_spike, float(attacker.spike))

	for attacker in candidates:
		var contact_position := _attack_contact_position(team_match_data, attacker, team_side)
		var trajectory := _minimum_speed_trajectory(set_origin, contact_position)
		if trajectory.is_empty():
			continue

		var velocity: Vector3 = trajectory["velocity"]
		var flight_time: float = _time_till_ball_at_position(set_origin, velocity, contact_position)
		var difficulty: float = _set_difficulty(
			set_origin,
			contact_position,
			flight_time,
			attacker,
			team_side,
			max(float(setter.jump_set_height), 2.4)
		)
		var tendency_weight: float = 1.0
		if team_strategy != null:
			tendency_weight = team_strategy.setting_preference_weight_for_attacker(attacker, team_match_data)

		options.append({
			"attacker": attacker,
			"attacker_name": _name_in(team_match_data, attacker),
			"contact_position": contact_position,
			"set_velocity": velocity,
			"set_speed": velocity.length(),
			"set_time": flight_time,
			"set_difficulty": difficulty,
			"role_bucket": RoleResolver.attack_kind(team_match_data, attacker),
			"court_bucket": _court_bucket(attacker),
			"attack_lane": _attack_lane(team_match_data, attacker, contact_position, team_side),
			"tendency_weight": tendency_weight,
			"spike_skill": float(attacker.spike),
			"spike_skill_ratio": float(clamp(attacker.spike / strongest_spike, 0.35, 1.15))
		})

	return options

static func choose_attacking_option(options: Array[Dictionary], team_strategy: TeamStrategy, rng: RandomNumberGenerator) -> Dictionary:
	return pick_weighted_option(weigh_attacking_options(options, team_strategy), rng)

## Draws one option by its "attack_weight" (from weigh_attacking_options).
## `rows` (RallyState.trace_rows) gets the roll as text.
static func pick_weighted_option(weighted_options: Array[Dictionary], rng: RandomNumberGenerator, rows: Variant = null) -> Dictionary:
	return _weighted_option_choice(weighted_options, "attack_weight", rng, rows)

## Each option with "attack_weight": how likely the setter is to choose it, from its
## tendency, the team's set distribution preference (spread or feed the best hitter) and
## how attackable the set is.
static func weigh_attacking_options(options: Array[Dictionary], team_strategy: TeamStrategy) -> Array[Dictionary]:
	if options.is_empty():
		return []

	var preference_for_best: float = 0.55
	if team_strategy != null:
		preference_for_best = team_strategy.set_distribution_preference

	var weighted_options: Array[Dictionary] = []
	for option in options:
		var tendency_weight: float = float(option.get("tendency_weight", 1.0))
		var skill_ratio: float = float(option.get("spike_skill_ratio", 1.0))
		var difficulty: float = float(option.get("set_difficulty", 0.5))
		var hitter_usage_weight: float = lerp(1.0, skill_ratio, clamp(preference_for_best, 0.0, 1.0))
		var attackability: float = clamp(1.2 - difficulty * 0.7, 0.35, 1.25)
		var total_weight: float = max(0.01, tendency_weight * hitter_usage_weight * attackability)
		var enriched: Dictionary = option.duplicate(true)
		enriched["attack_weight"] = total_weight
		weighted_options.append(enriched)

	return weighted_options

static func build_defensive_positioning_plan(
	team_side: float,
	defending_match_data: TeamMatchData,
	defending_strategy: TeamStrategy,
	options: Array[Dictionary]
) -> Dictionary:
	if defending_match_data == null:
		return {}

	if options.is_empty():
		return {}
	# P2: during a rally the plan follows from the team's kept behaviours and phase positions
	# alone, so it is kept with them (TeamMatchData.resolved_plans) and each caller gets its
	# own copy to move (ThreatModel.apply_to_plan).
	if defending_match_data.behaviour_cache == null:
		return _new_defensive_positioning_plan(team_side, defending_match_data)
	var kept: Variant = defending_match_data.resolved_plans.get(team_side)
	if kept == null:
		kept = _new_defensive_positioning_plan(team_side, defending_match_data)
		defending_match_data.resolved_plans[team_side] = kept
	return _copy_positioning_plan(kept)

## A copy of a positioning plan to change freely: each blocker's and defender's entry
## copied once, and each lane listing the copies of the blockers it listed (the lanes and
## "blockers" share their entries, and apply_to_plan relies on that).
static func _copy_positioning_plan(plan: Dictionary) -> Dictionary:
	var source_blockers: Array = plan["blockers"]
	var blockers: Array[Dictionary] = []
	for entry: Dictionary in source_blockers:
		blockers.append(entry.duplicate())
	var backcourt: Array[Dictionary] = []
	for entry: Dictionary in plan["backcourt"]:
		backcourt.append(entry.duplicate())
	var lanes: Dictionary = {}
	var source_lanes: Dictionary = plan["lane_assignments"]
	for lane in source_lanes:
		# duplicate() keeps the array's type; then each entry becomes its copy.
		var entries: Array = (source_lanes[lane] as Array).duplicate()
		for i in range(entries.size()):
			var index := -1
			for j in range(source_blockers.size()):
				if is_same(source_blockers[j], entries[i]):
					index = j
					break
			entries[i] = blockers[index] if index >= 0 else (entries[i] as Dictionary).duplicate()
		lanes[lane] = entries
	return {
		"blockers": blockers,
		"backcourt": backcourt,
		"lane_assignments": lanes
	}

static func _new_defensive_positioning_plan(team_side: float, defending_match_data: TeamMatchData) -> Dictionary:
	var blocker_positions: Array[Dictionary] = []
	var backcourt_positions: Array[Dictionary] = []
	var sorted_front_row: Array[Dictionary] = []

	for athlete in defending_match_data.court_players:
		var base_position: Vector3 = defending_match_data.get_phase_position_for_player(athlete, "block", team_side, athlete, false)
		# Blockers are the players whose role (after the rules) gives them a block lane;
		# a blocker who moves to help in other lanes pulls harder (M5g).
		if TeamBlockStrategy.blocks(athlete, defending_match_data):
			var role_pull: float = 1.0 if TeamBlockStrategy.shifts(athlete, defending_match_data) else 0.72
			var assignment: Dictionary = {
				"athlete": athlete,
				"athlete_name": _name_in(defending_match_data, athlete),
				"base_position": base_position,
				"block_role_pull": role_pull
			}
			blocker_positions.append(assignment)

			sorted_front_row.append(assignment)
		else:
			backcourt_positions.append({
				"athlete": athlete,
				"athlete_name": _name_in(defending_match_data, athlete),
				"base_position": base_position,
			})

	# Lanes are named from the ATTACKING team's point of view (its left is the
	# position-4 side), so sort blockers by z in the attackers' frame: the first
	# blocker faces the attackers' left.
	var attacking_side: float = -team_side
	sorted_front_row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return CourtGeometry.to_team_relative(a.get("base_position", Vector3.ZERO), attacking_side).z \
			> CourtGeometry.to_team_relative(b.get("base_position", Vector3.ZERO), attacking_side).z
	)
	var lane_assignments := _build_lane_assignments(sorted_front_row)

	return {
		"blockers": blocker_positions,
		"backcourt": backcourt_positions,
		"lane_assignments": lane_assignments
	}

## The blocker who reacts to this attack: of those who can reach it
## (identify_reachable_blockers), the best block rating for how far along the net they are.
## P2: the same choice as scoring identify_reachable_blockers' list, without copying each
## blocker's plan as that does (the copies' extra facts aren't read here).
static func choose_reacting_blocker(positioning_plan: Dictionary, actual_option: Dictionary) -> AthleteData:
	if positioning_plan.is_empty() or actual_option.is_empty():
		return null
	var target_position: Vector3 = actual_option.get("contact_position", Vector3.ZERO)
	var target_z: float = target_position.z
	var set_time: float = float(actual_option.get("set_time", 1.0))
	var attacker: AthleteData = actual_option.get("attacker", null)
	var attack_lane: String = str(actual_option.get("attack_lane", "middle"))
	var lane_assignments: Dictionary = positioning_plan.get("lane_assignments", {})
	var prioritised_blockers: Array = lane_assignments.get(attack_lane, [])
	if prioritised_blockers.is_empty():
		prioritised_blockers = positioning_plan.get("blockers", [])

	var best: AthleteData = null
	var best_score: float = -INF
	for blocker_plan_variant in prioritised_blockers:
		var blocker_plan: Dictionary = blocker_plan_variant
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete == null:
			continue
		# Whether they reach it, as identify_reachable_blockers judges it.
		var reach_from: Vector3 = blocker_plan.get("start_position", blocker_plan.get("base_position", Vector3.ZERO))
		var committed_to = blocker_plan.get("committed_to", null)
		var committed_elsewhere: bool = committed_to != null and committed_to != attacker
		if absf(target_z - reach_from.z) > ThreatModel.lateral_reach(athlete, set_time, committed_elsewhere):
			continue
		var start_position: Vector3 = blocker_plan.get("start_position", Vector3.ZERO)
		var fit: float = clamp(1.4 - abs(start_position.z - target_position.z) * 0.22, 0.55, 1.4)
		var score: float = float(athlete.block) * fit
		if score > best_score:
			best_score = score
			best = athlete

	return best

## The blockers who can get their hands to this attack (M3b): those assigned to its lane
## (or all blockers if none is), each judged on reaching the ball where it crosses the
## block plane, from the spot the threat model put them in, in the time the set gives them
## (ThreatModel.lateral_reach). Whether the ball goes over their hands is the block's own
## check (BlockAttempt). `ball_z` is the ball's world z at the block plane when the attack
## has been hit; before that, the contact point's z.
static func identify_reachable_blockers(positioning_plan: Dictionary, actual_option: Dictionary, ball_z: Variant = null) -> Array[Dictionary]:
	var reachable: Array[Dictionary] = []
	if positioning_plan.is_empty() or actual_option.is_empty():
		return reachable

	var contact_position: Vector3 = actual_option.get("contact_position", Vector3.ZERO)
	var target_z: float = float(ball_z) if ball_z != null else contact_position.z
	var set_time: float = float(actual_option.get("set_time", 1.0))
	var attacker: AthleteData = actual_option.get("attacker", null)
	var attack_lane: String = str(actual_option.get("attack_lane", "middle"))
	var lane_assignments: Dictionary = positioning_plan.get("lane_assignments", {})
	var prioritised_blockers: Array = lane_assignments.get(attack_lane, [])
	if prioritised_blockers.is_empty():
		prioritised_blockers = positioning_plan.get("blockers", [])

	for blocker_plan_variant in prioritised_blockers:
		var blocker_plan: Dictionary = blocker_plan_variant
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete == null:
			continue
		var start_position: Vector3 = blocker_plan.get("start_position", blocker_plan.get("base_position", Vector3.ZERO))
		var committed_to = blocker_plan.get("committed_to", null)
		var committed_elsewhere: bool = committed_to != null and committed_to != attacker
		var lateral_reach: float = ThreatModel.lateral_reach(athlete, set_time, committed_elsewhere)
		var lane_delta: float = absf(target_z - start_position.z)
		if lane_delta > lateral_reach:
			continue

		var enriched_plan: Dictionary = blocker_plan.duplicate(true)
		enriched_plan["lane_delta"] = lane_delta
		enriched_plan["lateral_reach"] = lateral_reach
		# Square hands when there was time to spare; reaching at full stretch, not.
		var arm: float = maxf(float(athlete.height) * ThreatModel.ARM_REACH_PER_HEIGHT, 0.1)
		enriched_plan["squareness"] = clampf((lateral_reach - lane_delta) / arm, 0.0, 1.0)
		enriched_plan["height_margin"] = float(athlete.block_height) - contact_position.y
		reachable.append(enriched_plan)

	return reachable

static func _eligible_attackers(team_match_data: TeamMatchData, setter: AthleteData) -> Array[AthleteData]:
	var attackers: Array[AthleteData] = []
	if team_match_data == null:
		return attackers

	for athlete in team_match_data.court_players:
		if athlete == null or athlete == setter:
			continue
		# Only players whose role (after the libero rules) gives them an attack from
		# where they stand (M5f).
		if not TeamAttackStrategy.can_attack(athlete, team_match_data):
			continue
		if athlete.spike <= 0.0:
			continue
		attackers.append(athlete)

	return attackers

## The planned contact: the role's spot along the net, at the hitter's maximum reach, at
## the distance from the net the spike jump puts the hand (SpikeJump, docs/spike-contact.md).
static func _attack_contact_position(team_match_data: TeamMatchData, attacker: AthleteData, team_side: float) -> Vector3:
	var role_spot: Vector3 = CourtGeometry.to_team_relative(
		team_match_data.get_phase_position_for_player(attacker, "attack", team_side, attacker, true),
		team_side
	)
	var back_row: bool = attacker.rotation_position < 2 or attacker.rotation_position > 4
	var attack_height: float = max(float(attacker.spike_height), 2.2)
	if back_row:
		# A broad jump from behind the 3 m line reaches slightly lower.
		attack_height = max(attack_height - 0.08, 2.25)
	var distance: float = SpikeJump.ideal_contact_distance(attacker, back_row)
	return CourtGeometry.to_world(Vector3(distance, attack_height, role_spot.z), team_side)

static func _set_difficulty(
	set_origin: Vector3,
	contact_position: Vector3,
	flight_time: float,
	attacker: AthleteData,
	team_side: float,
	setter_reference_height: float
) -> float:
	var time_cost: float = clamp((flight_time - 0.28) / 0.95, 0.0, 1.0)
	var angle_cost := 0.0
	if attacker.rotation_position >= 2 and attacker.rotation_position <= 4:
		angle_cost = _front_court_angle_cost(set_origin, contact_position)
	else:
		angle_cost = _back_court_angle_cost(set_origin, contact_position, setter_reference_height, team_side)
	return clamp(time_cost * 0.58 + angle_cost * 0.42, 0.0, 1.0)

static func _front_court_angle_cost(set_origin: Vector3, contact_position: Vector3) -> float:
	var direction := Vector3(contact_position.x - set_origin.x, 0.0, contact_position.z - set_origin.z)
	if direction.length() <= 0.001:
		return 0.0
	var angle: float = min(direction.angle_to(Vector3.FORWARD), direction.angle_to(Vector3.BACK))
	return clamp(angle / (PI * 0.5), 0.0, 1.0)

static func _back_court_angle_cost(set_origin: Vector3, contact_position: Vector3, perfect_height: float, team_side: float) -> float:
	var perfect_origin := Vector3(team_side * PERFECT_PASS_SETTER_X, perfect_height, 0.0)
	var actual_direction := Vector3(contact_position.x - set_origin.x, 0.0, contact_position.z - set_origin.z)
	var perfect_direction := Vector3(contact_position.x - perfect_origin.x, 0.0, contact_position.z - perfect_origin.z)
	if actual_direction.length() <= 0.001 or perfect_direction.length() <= 0.001:
		return 0.0
	return clamp(actual_direction.angle_to(perfect_direction) / (PI * 0.5), 0.0, 1.0)

static func _minimum_speed_trajectory(start_pos: Vector3, target: Vector3) -> Dictionary:
	# P2: both arcs share one search for the slowest feasible speed (see _slowest_speed).
	var speed := _slowest_speed(start_pos, target)
	var high_arc: Dictionary = _trajectory_at(start_pos, target, speed, true)
	var low_arc: Dictionary = _trajectory_at(start_pos, target, speed, false)

	if high_arc.is_empty():
		return low_arc
	if low_arc.is_empty():
		return high_arc
	if float(low_arc.get("time", INF)) < float(high_arc.get("time", INF)):
		return low_arc
	return high_arc

static func _binary_search_trajectory(start_pos: Vector3, target: Vector3, aiming_up: bool) -> Dictionary:
	return _trajectory_at(start_pos, target, _slowest_speed(start_pos, target), aiming_up)

## The binary search's answer: the slowest speed, to BINARY_SEARCH_STEPS halvings, at which a
## parabola reaches `target`, or -1 if even MAX_SET_VELOCITY can't. P2: it tests only whether a
## parabola exists (the same test _find_parabola_for_given_speed makes, so the same answer as
## searching with whole velocities), and the velocity is worked out once, at the end.
static func _slowest_speed(start_pos: Vector3, target: Vector3) -> float:
	# The distances once, not at every step.
	var xz_dist := Vector3(start_pos.x, 0.0, start_pos.z).distance_to(Vector3(target.x, 0.0, target.z))
	var y_dist := target.y - start_pos.y
	if not _parabola_exists_over(xz_dist, y_dist, MAX_SET_VELOCITY):
		return -1.0
	var low := MIN_BINARY_SEARCH_SPEED
	var high := MAX_SET_VELOCITY
	if xz_dist <= 0.001:
		for _i in range(BINARY_SEARCH_STEPS):
			var mid: float = (low + high) * 0.5
			if not _parabola_exists_over(xz_dist, y_dist, mid):
				low = mid
				continue
			high = mid
		return high
	# P2: _parabola_exists_over's test written out, with the parts that don't depend on the
	# speed worked out once (the same products in the same order, so the same bits): a call
	# per step was most of the search's cost.
	var g: float = GRAVITY
	var g_xz_xz: float = g * xz_dist * xz_dist
	var two_y: float = 2.0 * y_dist
	for _i in range(BINARY_SEARCH_STEPS):
		var mid: float = (low + high) * 0.5
		if not (pow(mid, 4) - g * (g_xz_xz + two_y * mid * mid) >= 0.0):
			low = mid
			continue
		high = mid
	return high

static func _trajectory_at(start_pos: Vector3, target: Vector3, speed: float, aiming_up: bool) -> Dictionary:
	if speed < 0.0:
		return {}
	var best_velocity: Vector3 = _find_parabola_for_given_speed(start_pos, target, speed, aiming_up)
	var flight_time: float = _time_till_ball_at_position(start_pos, best_velocity, target)
	if is_inf(flight_time) or is_nan(flight_time):
		return {}

	return {
		"velocity": best_velocity,
		"time": flight_time,
		"aiming_up": aiming_up
	}

## Whether _find_parabola_for_given_speed would find a parabola (not null) at `speed`, for a
## target `xz_dist` away along the ground and `y_dist` above.
static func _parabola_exists_over(xz_dist: float, y_dist: float, speed: float) -> bool:
	var g: float = GRAVITY
	if xz_dist <= 0.001:
		return abs(y_dist) <= 0.001
	var discriminant := pow(speed, 4) - g * (g * xz_dist * xz_dist + 2.0 * y_dist * speed * speed)
	return discriminant >= 0.0

static func _find_parabola_for_given_speed(start_pos: Vector3, target: Vector3, speed: float, aiming_up: bool) -> Variant:
	var g: float = GRAVITY
	var xz_direction := target - start_pos
	xz_direction.y = 0.0

	var xz_dist := Vector3(start_pos.x, 0.0, start_pos.z).distance_to(Vector3(target.x, 0.0, target.z))
	var y_dist := target.y - start_pos.y
	if xz_dist <= 0.001:
		if abs(y_dist) <= 0.001:
			return Vector3.ZERO
		return null

	var discriminant := pow(speed, 4) - g * (g * xz_dist * xz_dist + 2.0 * y_dist * speed * speed)
	if discriminant < 0.0:
		return null

	var angle1 := atan((speed * speed + sqrt(discriminant)) / (g * xz_dist))
	var angle2 := atan((speed * speed - sqrt(discriminant)) / (g * xz_dist))
	var ideal_angle: float = max(angle1, angle2) if aiming_up else min(angle1, angle2)

	var projectile_velocity := Vector3.ZERO
	projectile_velocity.y = speed * sin(ideal_angle)
	var xz_speed: float = speed * cos(ideal_angle)
	var normalised_direction: Vector3 = xz_direction.normalized()
	projectile_velocity.x = normalised_direction.x * xz_speed
	projectile_velocity.z = normalised_direction.z * xz_speed
	return projectile_velocity

static func _time_till_ball_at_position(position: Vector3, linear_velocity: Vector3, reception_target: Vector3) -> float:
	var ball_xz_speed := Vector3(linear_velocity.x, 0.0, linear_velocity.z).length()
	if ball_xz_speed <= 0.0:
		return INF
	var ball_xz_distance := Vector3(position.x - reception_target.x, 0.0, position.z - reception_target.z).length()
	return ball_xz_distance / ball_xz_speed

static func _weighted_option_choice(options: Array[Dictionary], weight_key: String, rng: RandomNumberGenerator, rows: Variant = null) -> Dictionary:
	if options.is_empty():
		return {}

	var total: float = 0.0
	for option in options:
		total += max(0.0, float(option.get(weight_key, 0.0)))
	if total <= 0.0:
		return options[0]

	var roll: float = rng.randf_range(0.0, total)
	if rows != null:
		rows.append("rolled %.3f of %.3f, counting down the options' weights in order" % [roll, total])
	var cumulative: float = 0.0
	for option in options:
		cumulative += max(0.0, float(option.get(weight_key, 0.0)))
		if roll <= cumulative:
			return option

	return options[0]



static func _build_lane_assignments(sorted_front_row: Array[Dictionary]) -> Dictionary:
	var lane_assignments := {
		"left": [],
		"middle": [],
		"right": []
	}
	if sorted_front_row.is_empty():
		return lane_assignments

	if sorted_front_row.size() == 1:
		for lane in lane_assignments.keys():
			lane_assignments[lane] = [sorted_front_row[0]]
		return lane_assignments

	var left_blocker: Dictionary = sorted_front_row[0]
	var right_blocker: Dictionary = sorted_front_row[sorted_front_row.size() - 1]
	var middle_index: int = mini(1, sorted_front_row.size() - 1)
	if sorted_front_row.size() >= 3:
		middle_index = 1
	var middle_blocker: Dictionary = sorted_front_row[middle_index]

	lane_assignments["left"] = _compact_blocker_group([left_blocker, middle_blocker])
	lane_assignments["middle"] = _compact_blocker_group([middle_blocker, left_blocker, right_blocker])
	lane_assignments["right"] = _compact_blocker_group([right_blocker, middle_blocker])
	return lane_assignments

static func _compact_blocker_group(candidates: Array) -> Array[Dictionary]:
	var unique_by_name := {}
	var compacted: Array[Dictionary] = []
	for candidate_variant in candidates:
		var candidate: Dictionary = candidate_variant
		var athlete: AthleteData = candidate.get("athlete")
		if athlete == null:
			continue
		# The name the plan already holds (the same text), not formatted again (P2).
		var athlete_name: String = candidate["athlete_name"] if candidate.has("athlete_name") else _athlete_name(athlete)
		if unique_by_name.has(athlete_name):
			continue
		unique_by_name[athlete_name] = true
		compacted.append(candidate)
	return compacted

static func _court_bucket(attacker: AthleteData) -> String:
	if attacker.rotation_position >= 2 and attacker.rotation_position <= 4:
		return "front"
	return "back"

## Lane from the attacking team's point of view ("left" = its position-4 side). A
## middle attacker (by role) is always "middle"; everyone else by where they contact.
static func _attack_lane(team_match_data: TeamMatchData, attacker: AthleteData, contact_position: Vector3, team_side: float) -> String:
	if RoleResolver.attack_kind(team_match_data, attacker) == "middle":
		return "middle"
	var across := CourtGeometry.to_team_relative(contact_position, team_side).z
	if across >= 1.2:
		return "left"
	if across <= -1.2:
		return "right"
	return "middle"

static func _athlete_name(athlete: AthleteData) -> String:
	if athlete == null:
		return ""
	return "%s %s" % [athlete.first_name, athlete.last_name]

## The same name as _athlete_name, kept for the match (TeamMatchData.labels_for, P2): the
## set assessment named every hitter and defender at every second ball.
static func _name_in(team_match_data: TeamMatchData, athlete: AthleteData) -> String:
	if athlete == null:
		return ""
	return team_match_data.labels_for(athlete)[1]
