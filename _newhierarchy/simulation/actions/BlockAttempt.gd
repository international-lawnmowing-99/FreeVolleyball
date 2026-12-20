extends Attempt
class_name BlockAttempt

## How far the block roll must beat the attack roll for the ball to go straight down.
## Between the reflection gradient and this, the block sends the ball back and the
## attackers can cover it (M2). M2b turns these bands into the design's outcome set.
## M10b: the bands were tuned so blocks score about a tenth of points: a block that
## merely beats the attack sends the ball soft to its own defence (a deflection), one well
## clear of it sends it back (a reflection), and only an overwhelming one goes straight down.
const KILL_BLOCK_GRADIENT: float = 3.0
const REFLECT_GRADIENT: float = 1.0
## The block's roll ceiling, as a share of its rating (after alignment and support), so a
## square double block on an equal hitter is about an even contest (M10b).
const BLOCK_ROLL_SCALE: float = 0.8
## Blocking errors come from the flight (M2c): when the hands meet the ball this close
## above the tape, the ball drives them into the net. A badly aligned block (reaching
## sideways) is caught lower down, so the band widens as squareness falls. Halved in M3b,
## when squareness started to vary (before, the plan had no primary blocker and it was
## always 1), which had tripled blocking errors.
const NET_TOUCH_BAND: float = 0.1
## Speed kept by the ball off the block, as a fraction of the attack's speed at the hands,
## scaled by how square the hands are (0 = reaching, 1 = square).
const KILL_REBOUND := Vector2(0.35, 0.6)
const REFLECTION_REBOUND := Vector2(0.15, 0.3)
const DEFLECTION_REBOUND := Vector2(0.45, 0.2)
const DIG_CONTACT_HEIGHT: float = 0.8
## Chance that a ball that beat the block brushed the fingers on its way (a snick, M3):
## the touch is imperceptible, so the flight is unchanged. A hitter tooling the block aims
## at the hands' outside edge, which makes a touch far more likely.
const SNICK_CHANCE: float = 0.06
const TOOL_SNICK_CHANCE: float = 0.55
## A recycle is the hitter's own soft touch on the hands: the block rarely kills it.
const RECYCLE_CONTROL: float = 0.5
## A ball this close along the net to the middle of a blocker's body meets square hands (M15).
const SQUARE_WITHIN: float = 0.35
## Flight times used when no launch at the rebound speed reaches the chosen spot.
const FALLBACK_TIMES := {"kill_block": 0.35, "reflection": 0.8, "deflection": 0.9}

## How square the block was, 0 to 1, from block_alignment (0.72 to 1.2).
var squareness: float = 1.0
## Each blocker's hands when the ball gets to the net (metres up).
var hands: Dictionary = {}

func resolve() -> BlockOutcome:
	var outcome := BlockOutcome.new()
	var actual_option: Dictionary = ctx.chosen_set_option
	var positioning_plan: Dictionary = ctx.defensive_positioning_plan
	# Judged where the attack actually crosses the block plane (M3b).
	var ball_z: Variant = null
	if ctx.attack_flight.has("block_point"):
		ball_z = (ctx.attack_flight["block_point"] as Vector3).z
	# M15: the blockers who are up at the net beside it, where the movement plan has them; a
	# block not planned in time (a dump, an overpass hit straight back) has nobody up.
	var available_blocker_plans: Array[Dictionary] = _up_at_the_net(positioning_plan, float(ball_z) if ball_z != null else 0.0) \
		if not ctx.tracking_by_athlete.is_empty() and ctx.movement_time > 0.0 \
		else SetPlayAnalysis.identify_reachable_blockers(positioning_plan, actual_option, ball_z)
	var available_blockers: Array[AthleteData] = []
	for blocker_plan in available_blocker_plans:
		var blocker: AthleteData = blocker_plan.get("athlete")
		if blocker != null:
			available_blockers.append(blocker)
	ctx.available_blocker_plans = available_blocker_plans
	ctx.available_blockers = available_blockers

	# How square the best-placed blocker got (M3b): time to spare means square hands.
	var best_squareness: float = 0.0
	var best_placed: AthleteData = null
	for blocker_plan in available_blocker_plans:
		var plan_squareness: float = float(blocker_plan.get("squareness", 0.0))
		if best_placed == null or plan_squareness > best_squareness:
			best_placed = blocker_plan.get("athlete")
		best_squareness = maxf(best_squareness, plan_squareness)
	# M15: and has the hands up to it.
	if best_placed != null and not hands.is_empty():
		var ball_bottom: float = (ctx.attack_flight.get("block_point", Vector3.ZERO) as Vector3).y - BallFlight.BALL_RADIUS
		if float(hands.get(actor, 0.0)) < ball_bottom:
			actor = null
			for blocker in available_blockers:
				if float(hands[blocker]) >= ball_bottom and (actor == null or float(hands[blocker]) > float(hands[actor])):
					actor = blocker
			if actor == null:
				actor = best_placed
	# M14.1: the block is played by a blocker who reaches the ball, not one named for an
	# attack nobody could reach (whose hands are lanes away from where it crosses the net).
	if best_placed != null and not available_blockers.has(actor):
		actor = best_placed
	var block_alignment: float = lerpf(0.72, 1.2, best_squareness) if not available_blocker_plans.is_empty() else 1.0

	if ctx.tracing:
		_trace_reach(available_blocker_plans)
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
	squareness = clampf((block_alignment - 0.72) / (1.2 - 0.72), 0.0, 1.0)
	outcome.metadata["squareness"] = squareness
	if actor == null or available_blockers.is_empty():
		outcome.success = false
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_NO_TOUCH
		outcome.metadata["reason"] = "no_reachable_blocker"
		_write_flight(outcome)
		return outcome

	# The attack's flight decides whether the hands can get to the ball at all.
	var block_point: Vector3 = ctx.attack_flight.get("block_point", Vector3(0.0, ctx.rules.net_height + 0.5, 0.0))
	var highest_reach: float = 0.0
	for blocker in available_blockers:
		highest_reach = maxf(highest_reach, float(hands.get(blocker, blocker.block_height)))
	var height_over_tape: float = block_point.y - ctx.rules.net_height
	outcome.metadata["ball_height_at_block"] = block_point.y
	outcome.metadata["highest_reach"] = highest_reach
	if block_point.y - BallFlight.BALL_RADIUS > highest_reach:
		outcome.success = false
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_NO_TOUCH
		outcome.metadata["reason"] = "over_the_block"
		_write_flight(outcome)
		return outcome

	var support_factor: float = 1.0 + max(0.0, float(available_blockers.size() - 1)) * 0.18
	var block_roll: float = rng.randf_range(1.0, max(actor.block * block_alignment * support_factor * BLOCK_ROLL_SCALE, 1.0))
	var attacking_athlete: AthleteData = actual_option.get("attacker", null)
	var attack_skill: float = float(ctx.chosen_set_option.get("spike_skill", attacking_athlete.spike if attacking_athlete != null else 1.0))
	var attack_roll: float = rng.randf_range(1.0, max(attack_skill, 1.0))
	var lane_delta: float = 0.0
	if not available_blocker_plans.is_empty():
		lane_delta = float(available_blocker_plans[0].get("lane_delta", 0.0))

	outcome.metadata["attack_roll"] = attack_roll
	outcome.metadata["block_roll"] = block_roll
	outcome.metadata["support_factor"] = support_factor
	outcome.metadata["lane_delta"] = lane_delta
	outcome.metadata["primary_blocker_name"] = "%s %s" % [actor.first_name, actor.last_name]

	if ctx.tracing:
		RallyTrace.roll(ctx, "block rolled %.1f (up to %.1f) against the attack's %.1f (up to %.1f)" % [block_roll,
			max(actor.block * block_alignment * support_factor * BLOCK_ROLL_SCALE, 1.0), attack_roll, max(attack_skill, 1.0)],
			"rolled %.0f against the attack's %.0f" % [block_roll, attack_roll])
	var net_touch_band: float = NET_TOUCH_BAND * (1.5 - squareness)
	outcome.metadata["net_touch_band"] = net_touch_band
	var attack_type: String = str(ctx.attack_flight.get("attack_type", ""))
	outcome.metadata["attack_type"] = attack_type
	if attack_type == AttackAttempt.TYPE_RECYCLE:
		# Played softly into the hands on purpose: it comes back for the attackers to cover,
		# unless the block is so much better that it goes straight down.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_KILL if block_roll * RECYCLE_CONTROL > attack_roll * (1.0 + KILL_BLOCK_GRADIENT) \
			else AttemptResults.BLOCK_REFLECTION
	elif height_over_tape < net_touch_band and attack_roll > block_roll:
		# Caught at the tape by a stronger hit: the hands go into the net.
		outcome.success = false
		outcome.terminal = true
		outcome.point_winner = ctx.team_with_ball
		outcome.metadata["result"] = AttemptResults.BLOCK_ERROR
		outcome.metadata["error_kind"] = "net_touch"
	elif attack_roll > block_roll:
		# The attack beats the block and carries on to its landing point, perhaps off the
		# fingertips (a snick: the flight is the same, but the blockers touched it last).
		outcome.success = false
		outcome.terminal = false
		var tooled: bool = str(ctx.attack_flight.get("attack_type", "")) == AttackAttempt.TYPE_TOOL
		var snick_roll: float = rng.randf()
		var snick: bool = snick_roll < (TOOL_SNICK_CHANCE if tooled else SNICK_CHANCE)
		if ctx.tracing:
			RallyTrace.roll(ctx, "brushes the fingers on the way past? " + RallyTrace.against(snick_roll, TOOL_SNICK_CHANCE if tooled else SNICK_CHANCE))
		outcome.metadata["result"] = AttemptResults.BLOCK_SNICK if snick else AttemptResults.BLOCK_NO_TOUCH
	elif block_roll > attack_roll * (1.0 + KILL_BLOCK_GRADIENT):
		# Straight back down into the attackers' court. The point is scored when it lands
		# (the engine records the landing), not at the touch.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_KILL
	elif block_roll > attack_roll * (1.0 + REFLECT_GRADIENT):
		# Blocked back, but not straight down: the attacking team can cover it.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_REFLECTION
	else:
		# A soft touch that slows the ball down for the blockers' own defence.
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.BLOCK_DEFLECTION

	_write_flight(outcome)
	return outcome

## The plans of the blockers with their hands over the tape and near enough along the net to
## the ball, with how far off it they are and how square that leaves them.
func _up_at_the_net(positioning_plan: Dictionary, ball_z: float) -> Array[Dictionary]:
	var up: Array[Dictionary] = []
	for blocker_plan: Dictionary in positioning_plan.get("blockers", []):
		var blocker: AthleteData = blocker_plan.get("athlete")
		if not ctx.tracking_by_athlete.has(blocker):
			continue
		var at: Array = PlayerMovementPlanner.hands_at_block(ctx, blocker)
		var off: float = absf(float(at[1]) - ball_z)
		if float(at[0]) < ctx.rules.net_height or off > PlayerMovementPlanner.BLOCK_SPAN:
			continue
		hands[blocker] = at[0]
		var entry: Dictionary = blocker_plan.duplicate()
		entry["lane_delta"] = off
		entry["lateral_reach"] = PlayerMovementPlanner.BLOCK_SPAN
		entry["squareness"] = clampf((PlayerMovementPlanner.BLOCK_SPAN - off) / (PlayerMovementPlanner.BLOCK_SPAN - SQUARE_WITHIN), 0.0, 1.0)
		up.append(entry)
	return up

## The match log's view of who got their hands to the ball's line.
func _trace_reach(plans: Array[Dictionary]) -> void:
	var rows: Array = []
	for plan in plans:
		rows.append(RallyTrace.player_row(ctx, ctx.team_without_ball, plan.get("athlete"), "%s: ball %.2f m along the net, reach %.2f m, squareness %.2f, hands at %.2f m" % [
			str(plan.get("athlete_name", "")), float(plan.get("lane_delta", 0.0)), float(plan.get("lateral_reach", 0.0)),
			float(plan.get("squareness", 0.0)), float(hands.get(plan["athlete"], plan["athlete"].block_height))]))
	RallyTrace.note(ctx, RallyTrace.READ, "block", ctx.team_without_ball, actor, "%d blocker%s can reach the ball's line" % [
		plans.size(), "" if plans.size() == 1 else "s"], rows)

## The ball's flight from the block plane, by result. A ball the block didn't touch
## carries on along the attack's flight to the dig; one it did leaves the hands with a
## share of its speed that depends on how square they were.
func _write_flight(outcome: AttemptOutcome) -> void:
	var flight: Dictionary = ctx.attack_flight
	var attack_scale: float = float(flight.get("gravity_scale", 1.0))
	var attack_velocity: Vector3 = flight.get("velocity", Vector3.ZERO)
	var time_to_block: float = float(flight.get("time_to_block", 0.0))
	var origin: Vector3 = flight.get("block_point", ctx.ball_position)
	var incoming: Vector3 = BallFlight.velocity_at(attack_velocity, time_to_block, attack_scale)
	var result: String = str(outcome.metadata.get("result", ""))
	var blocking_side: float = ctx.court_side_for(ctx.team_without_ball)
	var attacking_side: float = ctx.court_side_for(ctx.team_with_ball)
	var velocity: Vector3 = incoming
	var target: Vector3 = flight.get("dig_point", origin)
	var time: float = maxf(float(flight.get("time_to_dig", time_to_block)) - time_to_block, 0.0)
	var gravity_scale: float = attack_scale

	if result == AttemptResults.BLOCK_ERROR:
		target = origin
		time = 0.0
	elif result in [AttemptResults.BLOCK_KILL, AttemptResults.BLOCK_REFLECTION, AttemptResults.BLOCK_DEFLECTION]:
		gravity_scale = 1.0
		var block_z_attacking: float = CourtGeometry.to_team_relative(origin, attacking_side).z
		var block_z_blocking: float = CourtGeometry.to_team_relative(origin, blocking_side).z
		var rebound: Vector2
		var high: bool = false
		match result:
			AttemptResults.BLOCK_KILL:
				rebound = KILL_REBOUND
				target = CourtGeometry.to_world(Vector3(rng.randf_range(0.5, 2.5), 0.0, block_z_attacking), attacking_side)
			AttemptResults.BLOCK_REFLECTION:
				rebound = REFLECTION_REBOUND
				target = CourtGeometry.to_world(Vector3(rng.randf_range(1.0, 3.5), DIG_CONTACT_HEIGHT, block_z_attacking), attacking_side)
			_:
				rebound = DEFLECTION_REBOUND
				high = true
				var z: float = clampf(block_z_blocking + rng.randf_range(-1.0, 1.0), -(ctx.court().half_width - 0.3), ctx.court().half_width - 0.3)
				target = CourtGeometry.to_world(Vector3(rng.randf_range(2.0, 4.5), DIG_CONTACT_HEIGHT, z), blocking_side)
		var speed: float = incoming.length() * lerpf(rebound.x, rebound.y, squareness)
		velocity = BallFlight.velocity_for_speed(origin, target, speed, high, gravity_scale)
		if velocity == Vector3.ZERO:
			velocity = BallFlight.velocity_for_time(origin, target, float(FALLBACK_TIMES[result]), gravity_scale)
		var horizontal: float = Vector2(velocity.x, velocity.z).length()
		time = Vector2(target.x - origin.x, target.z - origin.z).length() / maxf(horizontal, 0.01)
		outcome.metadata["rebound_speed"] = velocity.length()

	outcome.metadata["flight_origin"] = VectorData.to_dict(origin)
	outcome.metadata["gravity_scale"] = gravity_scale
	outcome.metadata["projected_topspin"] = gravity_scale
	outcome.metadata["projected_velocity"] = VectorData.to_dict(velocity)
	outcome.metadata["projected_target_position"] = VectorData.to_dict(target)
	outcome.metadata["projected_flight_time"] = time
