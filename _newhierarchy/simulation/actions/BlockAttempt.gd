extends Attempt
class_name BlockAttempt

## How far the block roll must beat the attack roll for the ball to go straight down.
## Between the deflection gradient (0.25) and this, the block sends the ball back and the
## attackers can cover it (M2). M2b turns these bands into the design's outcome set.
const KILL_BLOCK_GRADIENT: float = 0.6
## Chance the block touches the net or crosses the centre line. Worse when the blockers
## are out of position (low alignment). Placeholder until M10b calibration.
const BLOCKING_ERROR_CHANCE: float = 0.02

func resolve() -> BlockOutcome:
	var outcome := BlockOutcome.new()
	var actual_option: Dictionary = ctx.chosen_set_option
	var positioning_plan: Dictionary = ctx.defensive_positioning_plan
	var available_blocker_plans: Array[Dictionary] = SetPlayAnalysis.identify_reachable_blockers(positioning_plan, actual_option)
	var available_blockers: Array[AthleteStats] = []
	for blocker_plan in available_blocker_plans:
		var blocker: AthleteStats = blocker_plan.get("athlete")
		if blocker != null:
			available_blockers.append(blocker)
	ctx.available_blocker_plans = available_blocker_plans
	ctx.available_blockers = available_blockers

	var block_alignment: float = 1.0
	var primary_blocker: Dictionary = positioning_plan.get("primary_blocker", {})
	if not actual_option.is_empty() and not primary_blocker.is_empty():
		var target_position: Vector3 = actual_option.get("contact_position", Vector3.ZERO)
		var planned_position: Vector3 = primary_blocker.get("start_position", Vector3.ZERO)
		block_alignment = clamp(1.2 - abs(planned_position.z - target_position.z) * 0.18, 0.72, 1.2)

	outcome.actor = actor
	outcome.metadata["action"] = "block"
	outcome.metadata["block_alignment"] = block_alignment
	outcome.metadata["attack_lane"] = str(actual_option.get("attack_lane", ""))
	outcome.metadata["available_blockers"] = available_blockers.size()
	# Who was up at the net, so the box score can split solo blocks from assists (M9).
	var blocker_ids: Array[String] = []
	for blocker in available_blockers:
		blocker_ids.append(blocker.athlete_id)
	outcome.metadata["blocker_ids"] = blocker_ids

	# The block no longer ends the rally when the attack gets past it: the ball goes on
	# to the defence, which digs it or lets it drop (M2).
	if actor == null or available_blockers.is_empty():
		outcome.success = false
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_NO_TOUCH
		outcome.metadata["reason"] = "no_reachable_blocker"
		return outcome

	var support_factor: float = 1.0 + max(0.0, float(available_blockers.size() - 1)) * 0.18
	var block_roll: float = rng.randf_range(1.0, max(actor.block * block_alignment * support_factor, 1.0))
	var attacking_athlete: AthleteStats = actual_option.get("attacker", null)
	var attack_skill: float = float(ctx.chosen_set_option.get("spike_skill", attacking_athlete.spike if attacking_athlete != null else 1.0))
	var attack_roll: float = rng.randf_range(1.0, max(attack_skill, 1.0))
	var deflect_gradient: float = 0.25
	var lane_delta: float = 0.0
	if not available_blocker_plans.is_empty():
		lane_delta = float(available_blocker_plans[0].get("lane_delta", 0.0))

	outcome.metadata["attack_roll"] = attack_roll
	outcome.metadata["block_roll"] = block_roll
	outcome.metadata["support_factor"] = support_factor
	outcome.metadata["lane_delta"] = lane_delta
	outcome.metadata["primary_blocker_name"] = "%s %s" % [actor.firstName, actor.lastName]

	var error_chance: float = BLOCKING_ERROR_CHANCE * (2.2 - block_alignment)
	var error_roll: float = rng.randf()
	outcome.metadata["blocking_error_chance"] = error_chance
	if error_roll < error_chance:
		outcome.success = false
		outcome.terminal = true
		outcome.point_winner = ctx.team_with_ball
		outcome.metadata["result"] = AttemptResults.BLOCK_ERROR
		outcome.metadata["error_kind"] = "net_touch" if rng.randf() < 0.8 else "centre_line"
	elif attack_roll > block_roll * (1.0 + deflect_gradient):
		# The attack beats the block cleanly and carries on to its landing point.
		outcome.success = false
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_NO_TOUCH
	elif block_roll > attack_roll * (1.0 + KILL_BLOCK_GRADIENT):
		outcome.success = true
		outcome.terminal = true
		# A stuff block scores for the blocking team (the one without the ball).
		outcome.point_winner = ctx.team_without_ball
		outcome.metadata["result"] = AttemptResults.BLOCK_KILL
	elif block_roll > attack_roll * (1.0 + deflect_gradient):
		# Blocked back, but not straight down: the attacking team can cover it.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_REFLECTION
	else:
		# A soft touch that slows the ball down for the blockers' own defence.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_DEFLECTION

	return outcome
