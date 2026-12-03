class_name ThreatModel
extends RefCounted

## Perception and the threat model (M3b). Pure static functions; every roll uses the
## RNG the engine passes in.
##
## The setting team's options (SetPlayAnalysis) are judged three ways:
## - The setter weighs each option by its chance to score against the block the hitter
##   would face (going over it counts most), read imperfectly: the read is off by an
##   amount that shrinks with the setter's game_read. Options needing a set faster than
##   MAX_SET_SPEED are out of reach, and a hitter who just played the first ball can't
##   be set fast before they are back in their run-up.
## - The blocking team estimates each option's threat as P(being set) x P(score). Their
##   read of P(being set) is the setter's real distribution seen through noise (their
##   game_read), blended with what this setter has done so far in the match (they adapt
##   to a spread or a feed-the-best setter). The threat moves the block: blockers shade
##   towards threats in their lanes (stacking), the blocker on a big quick threat commits
##   to it, and a blocker with nothing worth blocking in their lanes drops off to defend.
## - Whether a blocker reaches the ball is judged where the attack crosses the block
##   plane: arm reach plus how far they can move along the net in the time the set gives
##   them after reacting and before jumping (later if committed elsewhere).

## Sets faster than this can't be made (m/s; legacy and the process flow say 10-11).
const MAX_SET_SPEED: float = 10.5
## A hitter who played the first contact needs this long to get back to their run-up.
const RUNUP_RECOVERY_TIME: float = 1.2
const RECOVERING_HITTER_WEIGHT: float = 0.2
## How strongly the setter's choice follows the read chance to score.
const SCORE_WEIGHT_EXPONENT: float = 1.5
## Misjudgement (as a log-scale noise on a read probability) for the worst reader;
## the best reader (game_read 2+) reads with MIN_MISREAD.
const MAX_MISREAD: float = 0.8
const MIN_MISREAD: float = 0.1
## The blockers' history of this setter counts as this many rallies of prior belief.
const HISTORY_PRIOR: float = 8.0

## P(score) for an option: hitter's skill, how far the contact is above the best reach
## among the blockers in that lane (going over the block), and the set's difficulty.
const BASE_SCORE: float = 0.2
const SCORE_PER_SKILL: float = 0.4
const SCORE_PER_METRE_OVER: float = 0.8
const SCORE_PER_DIFFICULTY: float = 0.25

## Block reach along the net: arm reach as a share of height, plus moving along the net.
const ARM_REACH_PER_HEIGHT: float = 0.3
const NET_MOVE_SPEED: float = 3.5
const BLOCK_REACTION_BASE: float = 0.2
const BLOCK_REACTION_POOR_READER: float = 0.25
const BLOCK_JUMP_TIME: float = 0.35
## A committed blocker reacts this much later to anything but the option they committed to.
const COMMIT_DELAY: float = 0.35
## Thresholds on threat (times the team's block_commit_tendency for committing).
const COMMIT_THREAT: float = 0.18
const DROP_OFF_THREAT: float = 0.03
## How much a blocker weighs a lane they help in (not the first blocker for it).
const HELP_SHARE: float = 0.3
## How far (share of the gap) a blocker shades from their base spot towards the threat.
const STACK_SHARE: float = 0.5

## A read of `value` (a probability or weight) off by log-normal noise for a reader.
static func perceived(value: float, game_read: float, rng: RandomNumberGenerator) -> float:
	return value * exp(rng.randfn(0.0, misread_for(game_read)))

static func misread_for(game_read: float) -> float:
	var read: float = clampf(game_read / 2.0, 0.0, 1.0)
	return lerpf(MAX_MISREAD, MIN_MISREAD, read)

## The best block reach (block_height) among `blockers`, or 0 with none.
static func best_reach(blockers: Array) -> float:
	var best: float = 0.0
	for blocker in blockers:
		if blocker != null:
			best = maxf(best, float(blocker.block_height))
	return best

## Chance this option scores, from the attacking team's and the defenders' point of view
## alike (each then reads it with their own noise).
static func score_chance(option: Dictionary, lane_blockers: Array) -> float:
	var contact: Vector3 = option.get("contact_position", Vector3.ZERO)
	var reach: float = best_reach(lane_blockers)
	var over: float = clampf(contact.y - reach, -0.3, 0.3) if reach > 0.0 else 0.3
	return clampf(
		BASE_SCORE + SCORE_PER_SKILL * float(option.get("spike_skill", 50.0)) / 100.0
			+ SCORE_PER_METRE_OVER * over - SCORE_PER_DIFFICULTY * float(option.get("set_difficulty", 0.45)),
		0.05, 0.9)

## The blocking team's blockers who would face each lane: {lane: [AthleteData]}.
static func blockers_by_lane(plan: Dictionary) -> Dictionary:
	var lanes := {}
	var assignments: Dictionary = plan.get("lane_assignments", {})
	for lane in ["left", "middle", "right"]:
		var athletes: Array = []
		for blocker_plan in assignments.get(lane, []):
			athletes.append(blocker_plan.get("athlete"))
		lanes[lane] = athletes
	return lanes

## The setter's side: drops options that can't be set, holds back a hitter who is still
## recovering from the first contact, and scales each option's tendency by the setter's
## read of its chance to score against the block. Returns new option dictionaries.
static func setter_view(options: Array[Dictionary], setter: AthleteData, last_toucher: AthleteData,
		lane_blockers: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var viewed: Array[Dictionary] = []
	var setter_read: float = float(setter.game_read) if setter != null else 1.0
	for option_variant in options:
		var option: Dictionary = option_variant.duplicate(true)
		if float(option.get("set_speed", 0.0)) > MAX_SET_SPEED:
			continue
		var weight: float = float(option.get("tendency_weight", 1.0))
		if option.get("attacker") == last_toucher and last_toucher != null and float(option.get("set_time", 0.0)) < RUNUP_RECOVERY_TIME:
			weight *= RECOVERING_HITTER_WEIGHT
			option["hitter_recovering"] = true
		var chance: float = score_chance(option, lane_blockers.get(str(option.get("attack_lane", "middle")), []))
		var read_chance: float = clampf(perceived(chance, setter_read, rng), 0.01, 1.0)
		option["score_chance"] = chance
		option["setter_read_score_chance"] = read_chance
		option["tendency_weight"] = maxf(weight * pow(read_chance, SCORE_WEIGHT_EXPONENT), 0.0001)
		viewed.append(option)
	if viewed.is_empty():
		# Nothing settable by the rules above: keep the easiest option rather than none.
		var easiest: Dictionary = {}
		for option in options:
			if easiest.is_empty() or float(option.get("set_speed", INF)) < float(easiest.get("set_speed", INF)):
				easiest = option
		if not easiest.is_empty():
			viewed.append(easiest.duplicate(true))
	return viewed

## The true chance the setter sets each option: its weight as choose_attacking_option uses it.
static func set_probabilities(options: Array[Dictionary]) -> Array[float]:
	var weights: Array[float] = []
	var total: float = 0.0
	for option in options:
		var weight: float = maxf(float(option.get("attack_weight", option.get("tendency_weight", 1.0))), 0.0)
		weights.append(weight)
		total += weight
	for i in range(weights.size()):
		weights[i] = weights[i] / total if total > 0.0 else 1.0 / float(weights.size())
	return weights

## The blocking team's threat for each option: perceived P(being set) x P(score).
## `history` is this setter's lanes so far this match ({lane: count}).
static func threats(options: Array[Dictionary], lane_blockers: Dictionary, blocking_read: float,
		history: Dictionary, rng: RandomNumberGenerator) -> Array[float]:
	var true_probabilities: Array[float] = set_probabilities(options)
	var seen: float = 0.0
	for count in history.values():
		seen += float(count)
	var history_share: float = seen / (seen + HISTORY_PRIOR)
	var lane_counts := {}
	for option in options:
		var lane := str(option.get("attack_lane", "middle"))
		lane_counts[lane] = int(lane_counts.get(lane, 0)) + 1
	var read: Array[float] = []
	var total: float = 0.0
	for i in range(options.size()):
		var lane := str(options[i].get("attack_lane", "middle"))
		# What the setter has done: this lane's share of past sets, split between the
		# options in the lane.
		var from_history: float = (float(history.get(lane, 0)) / seen / float(lane_counts[lane])) if seen > 0.0 else true_probabilities[i]
		var belief: float = lerpf(perceived(true_probabilities[i], blocking_read, rng), from_history, history_share)
		read.append(maxf(belief, 0.0))
		total += read[i]
	var result: Array[float] = []
	for i in range(options.size()):
		var p_set: float = read[i] / total if total > 0.0 else 0.0
		var lane := str(options[i].get("attack_lane", "middle"))
		result.append(p_set * score_chance(options[i], lane_blockers.get(lane, [])))
	return result

## Moves the block to the threats. Adds to each blocker plan "start_position" (world),
## "threat" (the summed threat in its lanes), and "committed_to" (an attacker or null);
## blockers with almost no threat to block drop off into "backcourt".
static func apply_to_plan(plan: Dictionary, options: Array[Dictionary], option_threats: Array[float],
		commit_tendency: float, blocking_side: float) -> void:
	if plan.is_empty():
		return
	var assignments: Dictionary = plan.get("lane_assignments", {})
	var lane_threat := {"left": 0.0, "middle": 0.0, "right": 0.0}
	var lane_pull := {"left": 0.0, "middle": 0.0, "right": 0.0}
	var biggest_quick: Dictionary = {}
	var biggest_quick_threat: float = 0.0
	for i in range(options.size()):
		var lane := str(options[i].get("attack_lane", "middle"))
		var threat: float = option_threats[i]
		lane_threat[lane] = float(lane_threat.get(lane, 0.0)) + threat
		var contact: Vector3 = options[i].get("contact_position", Vector3.ZERO)
		lane_pull[lane] = float(lane_pull.get(lane, 0.0)) + threat * CourtGeometry.to_team_relative(contact, blocking_side).z
		if str(options[i].get("role_bucket", "")) == "middle" and threat > biggest_quick_threat:
			biggest_quick_threat = threat
			biggest_quick = options[i]

	var dropped: Array = []
	for blocker_plan in plan.get("blockers", []):
		var athlete: AthleteData = blocker_plan.get("athlete")
		# A blocker answers first for the lanes they lead and helps in the others.
		var own_threat: float = 0.0
		var threat: float = 0.0
		var pull: float = 0.0
		var leads_middle: bool = false
		for lane in ["left", "middle", "right"]:
			var entries: Array = assignments.get(lane, [])
			for index in range(entries.size()):
				if entries[index].get("athlete") != athlete:
					continue
				var share: float = 1.0 if index == 0 else HELP_SHARE
				if index == 0:
					own_threat += float(lane_threat[lane])
					leads_middle = leads_middle or lane == "middle"
				threat += float(lane_threat[lane]) * share
				pull += float(lane_pull[lane]) * share
		var base: Vector3 = blocker_plan.get("base_position", Vector3.ZERO)
		var base_local: Vector3 = CourtGeometry.to_team_relative(base, blocking_side)
		var target_z: float = pull / threat if threat > 0.0001 else base_local.z
		var start_local := Vector3(base_local.x, base_local.y, lerpf(base_local.z, target_z, STACK_SHARE))
		blocker_plan["threat"] = threat
		blocker_plan["own_lane_threat"] = own_threat
		blocker_plan["committed_to"] = null
		if not biggest_quick.is_empty() and leads_middle \
				and biggest_quick_threat >= COMMIT_THREAT / maxf(commit_tendency, 0.1):
			blocker_plan["committed_to"] = biggest_quick.get("attacker")
			start_local.z = CourtGeometry.to_team_relative(biggest_quick.get("contact_position", base), blocking_side).z
		blocker_plan["start_position"] = CourtGeometry.to_world(start_local, blocking_side)
		# Nothing worth blocking in the lanes they lead (and they don't lead the middle):
		# better to drop off the net and defend.
		if own_threat < DROP_OFF_THREAT and not leads_middle:
			dropped.append(blocker_plan)
	if dropped.size() < plan.get("blockers", []).size():
		for blocker_plan in dropped:
			_drop_off(plan, blocker_plan)

static func _drop_off(plan: Dictionary, blocker_plan: Dictionary) -> void:
	blocker_plan["dropped_off"] = true
	(plan["blockers"] as Array).erase(blocker_plan)
	var assignments: Dictionary = plan.get("lane_assignments", {})
	for lane in assignments.keys():
		(assignments[lane] as Array).erase(blocker_plan)
	(plan["backcourt"] as Array).append({
		"athlete": blocker_plan.get("athlete"),
		"athlete_name": blocker_plan.get("athlete_name", ""),
		"base_position": blocker_plan.get("base_position", Vector3.ZERO),
		"dropped_off": true,
	})

## How far along the net (metres) a blocker can get their hands in time for this option:
## arm reach plus moving for the set's flight after reacting and before jumping. A
## blocker committed to another hitter reacts late.
static func lateral_reach(athlete: AthleteData, set_time: float, committed_elsewhere: bool) -> float:
	var height: float = float(athlete.height) if athlete.height > 0.0 else 1.9
	var read: float = clampf(float(athlete.game_read) / 2.0, 0.0, 1.0)
	var reaction: float = BLOCK_REACTION_BASE + BLOCK_REACTION_POOR_READER * (1.0 - read) + (COMMIT_DELAY if committed_elsewhere else 0.0)
	var move_time: float = maxf(set_time - reaction - BLOCK_JUMP_TIME, 0.0)
	return height * ARM_REACH_PER_HEIGHT + NET_MOVE_SPEED * move_time
