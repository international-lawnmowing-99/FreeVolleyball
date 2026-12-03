extends Attempt
class_name AttackAttempt

## A spike is either an error (net, antenna) or in play (M2b). A spike heading out is in
## play until it lands: the block may touch it, the defence may play it or leave it. Whether a ball in play
## scores is decided by the block and the dig.
##
## The flight (M2c): the attacker picks a landing spot between line and cross-court and
## hits at a speed from spike skill. If that hard a shot from this contact can't clear the
## net, they roll it over instead (the parabola through a point just over the tape).
## Execution error turns the launch by an amount that grows with a worse set and a weaker
## hitter, and an error at the net comes out of the actual flight. The record leaves the ball at the
## block plane; BlockAttempt carries it on from there.

## Spike speed (m/s) = base + per skill point × spike/100.
const BASE_SPEED: float = 16.0
const SPEED_PER_SKILL: float = 12.0
## Effective gravity of a topspin spike. Topspin (and drag, which the flight doesn't
## integrate) brings a hard spike down much faster than gravity alone: legacy used 3.0.
## At 1.3 a hard ball from 0.8 m off the net could only clear the tape by going long.
const SPIKE_GRAVITY_SCALE: float = 2.0
## Gap over the tape below which the attacker gives up on a hard shot and rolls it.
const MIN_HARD_CLEARANCE: float = 0.15
const ROLL_SHOT_CLEARANCE: float = 0.35
## Fractions of full speed tried, hardest first, before falling back to a roll shot.
const SPEED_STEPS: Array[float] = [1.0, 0.85, 0.7, 0.55]
## How far inside the end line a hard ball aimed deep lands.
const DEEP_MARGIN: float = 1.0
## Execution error at error factor 1 (radians, radians, fraction of speed).
const ELEVATION_ERROR: float = 0.035
const AZIMUTH_ERROR: float = 0.08
const SPEED_ERROR: float = 0.07
## Blockers' hands meet the ball this far into the blocking side.
const BLOCK_PLANE_DEPTH: float = 0.25
const DIG_CONTACT_HEIGHT: float = 0.8
## The hitter's read of the block and defence (M3b): metres of misjudgement per unit of
## ThreatModel.misread_for, candidate spots, and how spots are scored.
const READ_ERROR_METRES: float = 1.5
const TARGET_DEPTHS: Array[float] = [3.5, 5.5, 7.5]
const TARGET_ACROSS: Array[float] = [-3.6, -1.8, 0.0, 1.8, 3.6]
const OPEN_SPACE_CAP: float = 6.0
const BLOCK_SHADOW_PENALTY: float = 3.0
const BLOCK_HALF_WIDTH: float = 0.45
## Contact this far above a blocker's reach goes over their hands.
const OVER_BLOCK_MARGIN: float = 0.15
const AIM_JITTER: float = 0.8

func resolve() -> AttackOutcome:
	var outcome := AttackOutcome.new()
	var chosen_option: Dictionary = ctx.chosen_set_option
	var set_difficulty: float = float(chosen_option.get("set_difficulty", 0.45))
	var spike_skill: float = float(actor.spike) if actor != null else 0.0
	var attacking_side: float = ctx.court_side_for(ctx.team_with_ball)
	var defending_side: float = ctx.court_side_for(ctx.team_without_ball)
	var contact: Vector3 = chosen_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO:
		contact = CourtGeometry.to_world(Vector3(1.0, ctx.rules.net_height + 0.35, 0.0), attacking_side)
	var target: Vector3 = _landing_target(contact, defending_side)
	if ctx.decide.is_valid():
		# M7b: the attacking team's provider may aim elsewhere (in the defenders' frame).
		var ai_spot := CourtGeometry.to_team_relative(target, defending_side)
		var spot: Variant = ctx.decide.call(ctx, "attack", ctx.team_with_ball, [], ai_spot, actor)
		if spot is Vector3 and spot != ai_spot:
			target = CourtGeometry.to_world(spot, defending_side)
	# Forward momentum from the approach adds a little (docs/spike-contact.md, step 7).
	var share: float = float(chosen_option.get("horizontal_share", SpikeJump.FRONT_HORIZONTAL_SHARE))
	var speed: float = (BASE_SPEED + SPEED_PER_SKILL * clampf(spike_skill / 100.0, 0.0, 1.2)) * rng.randf_range(0.9, 1.0) \
		+ SpikeJump.momentum_speed_bonus(actor, share)
	var intended: Vector3 = intended_velocity(contact, target, speed, SPIKE_GRAVITY_SCALE, ctx.rules.net_height)
	var error_factor: float = error_factor_for(spike_skill, set_difficulty)
	var actual: Vector3 = BallFlight.perturbed(
		intended,
		rng.randfn(0.0, ELEVATION_ERROR * error_factor),
		rng.randfn(0.0, AZIMUTH_ERROR * error_factor),
		1.0 + rng.randfn(0.0, SPEED_ERROR * error_factor)
	)
	var flight: Dictionary = BallFlight.judge(contact, actual, SPIKE_GRAVITY_SCALE, ctx.rules.net_height, DIG_CONTACT_HEIGHT)

	outcome.actor = actor
	outcome.metadata["action"] = "spike"
	outcome.metadata["set_difficulty"] = set_difficulty
	outcome.metadata["error_factor"] = error_factor
	outcome.metadata["attack_lane"] = str(chosen_option.get("attack_lane", ""))
	outcome.metadata["flight_origin"] = _serialise_vector3(contact)
	outcome.metadata["gravity_scale"] = SPIKE_GRAVITY_SCALE
	outcome.metadata["projected_topspin"] = SPIKE_GRAVITY_SCALE
	outcome.metadata["intended_velocity"] = _serialise_vector3(intended)
	outcome.metadata["attack_target"] = _serialise_vector3(target)
	outcome.metadata["spike_speed_kmh"] = actual.length() * 3.6
	outcome.metadata["net_clearance"] = float(flight.get("net_clearance", -1.0))
	outcome.metadata["landing_position"] = _serialise_vector3(flight["landing"])
	outcome.metadata["projected_velocity"] = _serialise_vector3(actual)

	var fault: String = str(flight["fault"])
	if not fault.is_empty():
		outcome.success = false
		outcome.terminal = true
		# An attack error gives the point to the other side.
		outcome.point_winner = ctx.team_without_ball
		outcome.metadata["result"] = AttemptResults.SPIKE_ERROR
		outcome.metadata["error_kind"] = fault
		outcome.metadata["projected_target_position"] = _serialise_vector3(flight["end"])
		outcome.metadata["projected_flight_time"] = float(flight["end_time"])
		return outcome

	# In play: the record stops at the block plane, where the block meets or misses it.
	var block_plane_x: float = CourtGeometry.to_world(Vector3(BLOCK_PLANE_DEPTH, 0.0, 0.0), defending_side).x
	var time_to_block: float = maxf(BallFlight.time_to_plane_x(contact, actual, block_plane_x), 0.0)
	var time_to_dig: float = maxf(float(flight["end_time"]), time_to_block)
	var block_point: Vector3 = BallFlight.position_at(contact, actual, time_to_block, SPIKE_GRAVITY_SCALE)
	outcome.metadata["lands_in"] = bool(flight["lands_in"])
	outcome.metadata["out_kind"] = str(flight["out_kind"])
	ctx.attack_flight = {
		"origin": contact,
		"velocity": actual,
		"gravity_scale": SPIKE_GRAVITY_SCALE,
		"time_to_block": time_to_block,
		"block_point": block_point,
		"time_to_dig": time_to_dig,
		"dig_point": flight["end"],
		"landing": flight["landing"],
		"lands_in": bool(flight["lands_in"]),
	}
	outcome.success = true
	outcome.terminal = false
	outcome.metadata["result"] = AttemptResults.SPIKE_IN_PLAY
	outcome.metadata["projected_target_position"] = _serialise_vector3(block_point)
	outcome.metadata["projected_flight_time"] = time_to_block
	return outcome

## The attacker's shot: as hard as they can to the chosen spot if that clears the tape
## comfortably; else as hard as they can deeper along the same line (a hard ball from a
## contact off the net has to go long to get over); else slower, which arcs the ball over;
## and as a last resort a roll shot just over the tape.
static func intended_velocity(contact: Vector3, target: Vector3, speed: float, gravity_scale: float,
		net_height: float = RulesProfile.DEFAULT_NET_HEIGHT) -> Vector3:
	var targets: Array[Vector3] = [target, _deeper_target(contact, target)]
	for speed_scale in SPEED_STEPS:
		for aim in targets:
			var shot: Vector3 = BallFlight.velocity_for_speed(contact, aim, speed * speed_scale, false, gravity_scale)
			if shot == Vector3.ZERO:
				continue
			var crossing: Dictionary = BallFlight.net_crossing(contact, shot, net_height, gravity_scale)
			if not crossing.is_empty() and float(crossing["clearance"]) >= MIN_HARD_CLEARANCE:
				return shot
	var to_net: float = (BallFlight.NET_X - contact.x) / (target.x - contact.x) if absf(target.x - contact.x) > 1e-4 else 0.5
	var over_tape: Vector3 = contact.lerp(target, clampf(to_net, 0.05, 0.95))
	over_tape.y = maxf(net_height + BallFlight.BALL_RADIUS + ROLL_SHOT_CLEARANCE, contact.y + 0.1)
	var roll: Vector3 = BallFlight.velocity_through(contact, over_tape, target, gravity_scale)
	if roll != Vector3.ZERO:
		return roll
	return BallFlight.velocity_for_speed(contact, target, BallFlight.minimum_speed(contact, target, gravity_scale) * 1.01, false, gravity_scale)

## The same direction from the contact, landing DEEP_MARGIN inside the end line.
static func _deeper_target(contact: Vector3, target: Vector3) -> Vector3:
	var flat := Vector2(target.x - contact.x, target.z - contact.z)
	if absf(flat.x) < 1e-4:
		return target
	var end_line_x: float = signf(target.x) * (CourtGeometry.HALF_LENGTH - DEEP_MARGIN)
	var scale: float = (end_line_x - contact.x) / flat.x
	if scale <= 1.0:
		return target
	var deeper := Vector3(contact.x + flat.x * scale, 0.0, contact.z + flat.y * scale)
	deeper.z = clampf(deeper.z, -(CourtGeometry.HALF_WIDTH - 0.5), CourtGeometry.HALF_WIDTH - 0.5)
	return deeper

## How wild the swing is: a harder set and a weaker hitter both widen it.
static func error_factor_for(spike_skill: float, set_difficulty: float) -> float:
	return clampf(1.25 - spike_skill / 100.0, 0.3, 1.25) + clampf(set_difficulty, 0.0, 1.0) * 0.8

## Where the attacker aims, on the floor of the defending half (M3b). They read the block
## and the defence, imperfectly (the read is off by an amount that shrinks with game_read),
## and pick the spot that is furthest from the defenders they see, avoiding the shadow of
## the block unless they can hit over it. Spots are a grid between the 3 m line and the
## end line, in the defending team's frame so both ends of the court behave alike.
func _landing_target(contact: Vector3, defending_side: float) -> Vector3:
	var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, defending_side)
	var misread: float = ThreatModel.misread_for(float(actor.game_read) if actor != null else 0.5) * READ_ERROR_METRES
	var blockers: Array = _seen_blockers(defending_side, misread)
	var defenders: Array = _seen_defenders(defending_side, misread)
	var best := Vector3(CourtGeometry.HALF_LENGTH - 2.0, 0.0, -contact_local.z)
	var best_score: float = -INF
	for depth in TARGET_DEPTHS:
		for across in TARGET_ACROSS:
			var spot := Vector3(depth, 0.0, across)
			var score: float = _open_space(spot, defenders) - (BLOCK_SHADOW_PENALTY if _in_block_shadow(contact_local, spot, blockers, contact.y) else 0.0)
			score += rng.randf_range(0.0, AIM_JITTER)
			if score > best_score:
				best_score = score
				best = spot
	return CourtGeometry.to_world(best, defending_side)

## The block as the hitter sees it: {"z", "reach"} per blocker in the defending frame.
func _seen_blockers(defending_side: float, misread: float) -> Array:
	var seen: Array = []
	var assignments: Dictionary = ctx.defensive_positioning_plan.get("lane_assignments", {})
	for blocker_plan in assignments.get(str(ctx.chosen_set_option.get("attack_lane", "middle")), []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		if athlete == null:
			continue
		var start: Vector3 = blocker_plan.get("start_position", blocker_plan.get("base_position", Vector3.ZERO))
		var local: Vector3 = CourtGeometry.to_team_relative(start, defending_side)
		seen.append({"z": local.z + rng.randfn(0.0, misread), "reach": float(athlete.block_height)})
	return seen

## The back-court defenders as the hitter sees them, in the defending frame.
func _seen_defenders(defending_side: float, misread: float) -> Array:
	var seen: Array = []
	for defender_plan in ctx.defensive_positioning_plan.get("backcourt", []):
		var base: Vector3 = defender_plan.get("base_position", Vector3.ZERO)
		var local: Vector3 = CourtGeometry.to_team_relative(base, defending_side)
		seen.append(Vector2(local.x + rng.randfn(0.0, misread), local.z + rng.randfn(0.0, misread)))
	return seen

static func _open_space(spot: Vector3, defenders: Array) -> float:
	var nearest: float = OPEN_SPACE_CAP
	for defender in defenders:
		nearest = minf(nearest, (defender as Vector2).distance_to(Vector2(spot.x, spot.z)))
	return nearest

## Whether a line from the contact to the spot crosses the net where a blocker's hands
## are, and the hitter can't go over them.
static func _in_block_shadow(contact_local: Vector3, spot: Vector3, blockers: Array, contact_height: float) -> bool:
	# contact_local is in the defending frame, so the contact has negative x (other side).
	var span: float = spot.x - contact_local.x
	if absf(span) < 0.01:
		return false
	var share: float = (BLOCK_PLANE_DEPTH - contact_local.x) / span
	var z_at_block: float = lerpf(contact_local.z, spot.z, clampf(share, 0.0, 1.0))
	for blocker in blockers:
		if absf(z_at_block - float(blocker["z"])) <= BLOCK_HALF_WIDTH and contact_height <= float(blocker["reach"]) + OVER_BLOCK_MARGIN:
			return true
	return false

func _serialise_vector3(value: Vector3) -> Dictionary:
	return {"x": value.x, "y": value.y, "z": value.z}
