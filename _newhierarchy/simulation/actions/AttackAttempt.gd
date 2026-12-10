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
## Execution error at error factor 1 (radians, radians, fraction of speed). M10b: cut by a
## fifth from 0.035, 0.08 and 0.07, at which 15 % of attacks were errors (real: about 10 %).
const ELEVATION_ERROR: float = 0.028
const AZIMUTH_ERROR: float = 0.064
const SPEED_ERROR: float = 0.056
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

## Attack types (M3). The hitter picks one by weight, shaped by the set and by the block
## they see; the frequencies are first guesses for M10b calibration (decision 40).
const TYPE_SPIKE := "spike"
## A slower, safer swing: less pace, much less execution error. More likely off a bad set.
const TYPE_CONTROLLED := "controlled"
## A soft ball over or around the block into the short zone behind it.
const TYPE_TIP := "tip"
## A hard ball aimed off the block's outside hand and out (tooling): a touch makes it the
## attackers' point, no touch leaves it going out.
const TYPE_TOOL := "tool"
## A soft ball into the block on purpose, to cover it and attack again (recycling).
const TYPE_RECYCLE := "recycle"
const TYPES: Array[String] = [TYPE_SPIKE, TYPE_CONTROLLED, TYPE_TIP, TYPE_TOOL, TYPE_RECYCLE]
## Weights: the spike's is fixed at 1; the others are a base plus terms for a hard set
## and a block the hitter can't go over.
const CONTROLLED_WEIGHT := Vector2(0.05, 0.25)  ## base, per unit of set difficulty
const TIP_WEIGHT := Vector2(0.06, 0.08)         ## base, extra when the block is up
const TOOL_WEIGHT: float = 0.1                  ## only with a block the hitter can't clear
const RECYCLE_WEIGHT := Vector2(0.02, 0.2)      ## with a block: base, per unit of set difficulty over 0.5
const CONTROLLED_SPEED: float = 0.72
const CONTROLLED_ERROR: float = 0.6
## Tip: pace, where it lands (metres behind the net) and how far above the hands it passes.
const TIP_SPEED := Vector2(6.0, 8.5)
const TIP_DEPTH := Vector2(0.8, 2.5)
const TIP_OVER_HANDS: float = 0.2
const TIP_ERROR: float = 0.5
## Tool: how far in from the outside edge of the hands the hitter aims, how far out the
## line is followed, and the depth used when there is no block to aim at.
const TOOL_EDGE: float = 0.85
const TOOL_OUT: float = 1.0
const TOOL_DEPTH: float = 5.0
## Recycle: a soft ball at the hands.
const RECYCLE_SPEED := Vector2(7.0, 9.0)

## Set by the engine for an attack whose type is already decided (a setter's dump is a
## tip); empty lets the hitter choose.
var forced_type: String = ""
## The rating the attack is judged with instead of `spike` (a dump uses `dump`); negative
## for none.
var skill_override: float = -1.0

func resolve() -> AttackOutcome:
	var outcome := AttackOutcome.new()
	var chosen_option: Dictionary = ctx.chosen_set_option
	var set_difficulty: float = float(chosen_option.get("set_difficulty", 0.45))
	var spike_skill: float = float(actor.spike) if actor != null else 0.0
	if skill_override >= 0.0:
		spike_skill = skill_override
	var attacking_side: float = ctx.court_side_for(ctx.team_with_ball)
	var defending_side: float = ctx.court_side_for(ctx.team_without_ball)
	var contact: Vector3 = chosen_option.get("contact_position", Vector3.ZERO)
	if contact == Vector3.ZERO:
		contact = CourtGeometry.to_world(Vector3(1.0, ctx.rules.net_height + 0.35, 0.0), attacking_side)
	var contact_local: Vector3 = CourtGeometry.to_team_relative(contact, defending_side)
	var misread: float = ThreatModel.misread_for(float(actor.game_read) if actor != null else 0.5) * READ_ERROR_METRES
	var blockers: Array = _seen_blockers(defending_side, misread)
	var defenders: Array = _seen_defenders(defending_side, misread)
	var rows: Variant = ctx.trace_rows()
	var aim: Dictionary = _best_spot(contact_local, contact.y, blockers, defenders, rows)
	var attack_type: String = forced_type if not forced_type.is_empty() \
		else _choose_attack_type(contact_local, contact.y, set_difficulty, blockers, bool(aim["shadowed"]), rows)
	if forced_type.is_empty() and ctx.decide.is_valid():
		# M7b: the attacking team's provider may call the attack type (the AI's draw first).
		var called: Variant = ctx.decide.call(ctx, "attack_type", ctx.team_with_ball, TYPES.duplicate(), attack_type, actor)
		if called is String and TYPES.has(called):
			attack_type = called
	var target: Vector3 = CourtGeometry.to_world(aim["spot"], defending_side)
	var gravity_scale: float = SPIKE_GRAVITY_SCALE
	var speed_scale: float = 1.0
	var error_scale: float = 1.0
	match attack_type:
		TYPE_CONTROLLED:
			speed_scale = CONTROLLED_SPEED
			error_scale = CONTROLLED_ERROR
		TYPE_TOOL:
			target = CourtGeometry.to_world(_tool_spot(contact_local, blockers, ctx.court()), defending_side)
		TYPE_TIP:
			target = CourtGeometry.to_world(_tip_spot(contact_local, blockers), defending_side)
			gravity_scale = 1.0
			error_scale = TIP_ERROR
		TYPE_RECYCLE:
			target = CourtGeometry.to_world(_recycle_spot(contact_local, blockers, ctx.court()), defending_side)
			gravity_scale = 1.0
			error_scale = TIP_ERROR
	if ctx.decide.is_valid():
		# M7b: the attacking team's provider may aim elsewhere (in the defenders' frame).
		var ai_spot := CourtGeometry.to_team_relative(target, defending_side)
		var spot: Variant = ctx.decide.call(ctx, "attack", ctx.team_with_ball, [], ai_spot, actor)
		if spot is Vector3 and spot != ai_spot:
			target = CourtGeometry.to_world(spot, defending_side)
	if rows != null:
		_trace_plan(attack_type, target, aim, blockers, defenders, misread, defending_side, rows)
	# Forward momentum from the approach adds a little (docs/spike-contact.md, step 7).
	var share: float = float(chosen_option.get("horizontal_share", SpikeJump.FRONT_HORIZONTAL_SHARE))
	var swing: float = rng.randf_range(0.9, 1.0)
	var speed: float = (BASE_SPEED + SPEED_PER_SKILL * clampf(spike_skill / 100.0, 0.0, 1.2)) * swing \
		+ SpikeJump.momentum_speed_bonus(actor, share)
	if ctx.tracing:
		RallyTrace.roll(ctx, "swings at %.1f %% of full power with a rating of %.1f: up to %.1f m/s" % [swing * 100.0, spike_skill, speed])
	var intended: Vector3
	match attack_type:
		TYPE_TIP:
			intended = _soft_velocity(contact, target, rng.randf_range(TIP_SPEED.x, TIP_SPEED.y), blockers)
		TYPE_RECYCLE:
			intended = _soft_velocity(contact, target, rng.randf_range(RECYCLE_SPEED.x, RECYCLE_SPEED.y), [])
		_:
			intended = intended_velocity(contact, target, speed * speed_scale, gravity_scale, ctx.rules.net_height, ctx.court())
	var error_factor: float = error_factor_for(spike_skill, set_difficulty) * error_scale
	var elevation_error: float = rng.randfn(0.0, ELEVATION_ERROR * error_factor)
	var azimuth_error: float = rng.randfn(0.0, AZIMUTH_ERROR * error_factor)
	var speed_error: float = rng.randfn(0.0, SPEED_ERROR * error_factor)
	var actual: Vector3 = BallFlight.perturbed(intended, elevation_error, azimuth_error, 1.0 + speed_error)
	if ctx.tracing:
		RallyTrace.roll(ctx, "error factor %.2f: rolled %+.2f° up or down, %+.2f° across, %+.1f %% speed" % [error_factor,
			rad_to_deg(elevation_error), rad_to_deg(azimuth_error), speed_error * 100.0], RallyTrace.error_short(elevation_error, azimuth_error, speed_error))
	var flight: Dictionary = BallFlight.judge(contact, actual, gravity_scale, ctx.rules.net_height, DIG_CONTACT_HEIGHT, ctx.court())

	outcome.actor = actor
	outcome.metadata["action"] = "spike"
	outcome.metadata["attack_type"] = attack_type
	outcome.metadata["set_difficulty"] = set_difficulty
	outcome.metadata["error_factor"] = error_factor
	outcome.metadata["attack_lane"] = str(chosen_option.get("attack_lane", ""))
	outcome.metadata["flight_origin"] = VectorData.to_dict(contact)
	outcome.metadata["gravity_scale"] = gravity_scale
	outcome.metadata["projected_topspin"] = gravity_scale
	outcome.metadata["intended_velocity"] = VectorData.to_dict(intended)
	outcome.metadata["attack_target"] = VectorData.to_dict(target)
	outcome.metadata["spike_speed_kmh"] = actual.length() * 3.6
	outcome.metadata["net_clearance"] = float(flight.get("net_clearance", -1.0))
	outcome.metadata["landing_position"] = VectorData.to_dict(flight["landing"])
	outcome.metadata["projected_velocity"] = VectorData.to_dict(actual)

	var fault: String = str(flight["fault"])
	if not fault.is_empty():
		outcome.success = false
		outcome.terminal = true
		# An attack error gives the point to the other side.
		outcome.point_winner = ctx.team_without_ball
		outcome.metadata["result"] = AttemptResults.SPIKE_ERROR
		outcome.metadata["error_kind"] = fault
		outcome.metadata["projected_target_position"] = VectorData.to_dict(flight["end"])
		outcome.metadata["projected_flight_time"] = float(flight["end_time"])
		return outcome

	# In play: the record stops at the block plane, where the block meets or misses it.
	var block_plane_x: float = CourtGeometry.to_world(Vector3(BLOCK_PLANE_DEPTH, 0.0, 0.0), defending_side).x
	var time_to_block: float = maxf(BallFlight.time_to_plane_x(contact, actual, block_plane_x), 0.0)
	var time_to_dig: float = maxf(float(flight["end_time"]), time_to_block)
	var block_point: Vector3 = BallFlight.position_at(contact, actual, time_to_block, gravity_scale)
	outcome.metadata["lands_in"] = bool(flight["lands_in"])
	outcome.metadata["out_kind"] = str(flight["out_kind"])
	ctx.attack_flight = {
		"origin": contact,
		"velocity": actual,
		"gravity_scale": gravity_scale,
		"attack_type": attack_type,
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
	outcome.metadata["projected_target_position"] = VectorData.to_dict(block_point)
	outcome.metadata["projected_flight_time"] = time_to_block
	return outcome

## The attacker's shot: as hard as they can to the chosen spot if that clears the tape
## comfortably; else as hard as they can deeper along the same line (a hard ball from a
## contact off the net has to go long to get over); else slower, which arcs the ball over;
## and as a last resort a roll shot just over the tape.
static func intended_velocity(contact: Vector3, target: Vector3, speed: float, gravity_scale: float,
		net_height: float = RulesProfile.DEFAULT_NET_HEIGHT, court: CourtGeometry = null) -> Vector3:
	var targets: Array[Vector3] = [target, _deeper_target(contact, target, court)]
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
static func _deeper_target(contact: Vector3, target: Vector3, court: CourtGeometry = null) -> Vector3:
	court = CourtGeometry.or_standard(court)
	var flat := Vector2(target.x - contact.x, target.z - contact.z)
	if absf(flat.x) < 1e-4:
		return target
	var end_line_x: float = signf(target.x) * (court.half_length - DEEP_MARGIN)
	var scale: float = (end_line_x - contact.x) / flat.x
	if scale <= 1.0:
		return target
	var deeper := Vector3(contact.x + flat.x * scale, 0.0, contact.z + flat.y * scale)
	deeper.z = clampf(deeper.z, -(court.half_width - 0.5), court.half_width - 0.5)
	return deeper

## How wild the swing is: a harder set and a weaker hitter both widen it.
static func error_factor_for(spike_skill: float, set_difficulty: float) -> float:
	return clampf(1.25 - spike_skill / 100.0, 0.3, 1.25) + clampf(set_difficulty, 0.0, 1.0) * 0.8

## Where the attacker aims a hard ball, on the floor of the defending half (M3b). They
## read the block and the defence, imperfectly (the read is off by an amount that shrinks
## with game_read), and pick the spot that is furthest from the defenders they see,
## avoiding the shadow of the block unless they can hit over it. Spots are a grid between
## the 3 m line and the end line, in the defending team's frame so both ends of the court
## behave alike. Returns {"spot" (defending frame), "shadowed": whether even the best spot
## is behind the block}.
func _best_spot(contact_local: Vector3, contact_height: float, blockers: Array, defenders: Array, rows: Variant = null) -> Dictionary:
	var court: CourtGeometry = ctx.court()
	var best := Vector3(court.half_length - 2.0, 0.0, -contact_local.z)
	var best_score: float = -INF
	var best_shadowed: bool = false
	# The grid is laid out for the standard court; on another it keeps its proportions
	# (the ratios are exactly 1 on the standard court).
	var depth_ratio: float = court.half_length / CourtGeometry.HALF_LENGTH
	var across_ratio: float = court.half_width / CourtGeometry.HALF_WIDTH
	for standard_depth in TARGET_DEPTHS:
		var depth: float = standard_depth * depth_ratio
		var scores := PackedStringArray()
		for standard_across in TARGET_ACROSS:
			var across: float = standard_across * across_ratio
			var spot := Vector3(depth, 0.0, across)
			var shadowed: bool = _in_block_shadow(contact_local, spot, blockers, contact_height)
			var score: float = _open_space(spot, defenders) - (BLOCK_SHADOW_PENALTY if shadowed else 0.0)
			score += rng.randf_range(0.0, AIM_JITTER)
			if rows != null:
				scores.append("z %+.1f scores %.2f%s" % [across, score, " behind the block" if shadowed else ""])
			if score > best_score:
				best_score = score
				best = spot
				best_shadowed = shadowed
		if rows != null:
			rows.append("spots %.1f m deep: %s" % [depth, ", ".join(scores)])
	return {"spot": best, "shadowed": best_shadowed}

## Which attack the hitter goes for (M3): a weighted draw. A hard set pushes towards the
## controlled swing and, with a block up, the recycle; a block the hitter can't go over
## makes tooling and tipping worth more, and more so when even the best hard line is
## behind the hands. The spike's weight is 1.
func _choose_attack_type(contact_local: Vector3, contact_height: float, set_difficulty: float,
		blockers: Array, shadowed: bool, rows: Variant = null) -> String:
	var difficulty: float = clampf(set_difficulty, 0.0, 1.0)
	var blocked: bool = false
	for blocker in blockers:
		if contact_height <= float(blocker["reach"]) + OVER_BLOCK_MARGIN \
				and absf(float(blocker["z"]) - contact_local.z) < 2.5:
			blocked = true
	var weights := {
		TYPE_SPIKE: 1.0,
		TYPE_CONTROLLED: CONTROLLED_WEIGHT.x + CONTROLLED_WEIGHT.y * difficulty,
		TYPE_TIP: TIP_WEIGHT.x + (TIP_WEIGHT.y if blocked else 0.0),
		TYPE_TOOL: (TOOL_WEIGHT * (2.0 if shadowed else 1.0)) if blocked else 0.0,
		TYPE_RECYCLE: (RECYCLE_WEIGHT.x + RECYCLE_WEIGHT.y * maxf(difficulty - 0.5, 0.0)) if blocked else 0.0,
	}
	var total: float = 0.0
	for attack_type in TYPES:
		total += float(weights[attack_type])
	var roll: float = rng.randf() * total
	var draw := {"weights": weights, "total": total, "roll": roll}
	for attack_type in TYPES:
		roll -= float(weights[attack_type])
		if roll < 0.0:
			if rows != null:
				rows.append(RallyTrace.draw_row("attack type", draw, attack_type))
			return attack_type
	return TYPE_SPIKE

## The match log's view of the plan: what the hitter saw, and what they go for.
func _trace_plan(attack_type: String, target: Vector3, aim: Dictionary, blockers: Array, defenders: Array, misread: float,
		defending_side: float, rows: Array) -> void:
	for blocker in blockers:
		rows.append("sees a blocker at z %+.1f, reach %.2f m" % [
			CourtGeometry.to_world(Vector3(0.0, 0.0, float(blocker["z"])), defending_side).z, float(blocker["reach"])])
	for defender in defenders:
		rows.append("sees a defender at %s" % RallyTrace.at(CourtGeometry.to_world(Vector3(defender.x, 0.0, defender.y), defending_side)))
	rows.append("reads positions to within about %.2f m (spots and their z are from the defenders' own side)" % misread)
	RallyTrace.note(ctx, RallyTrace.INTENTION, "attack", ctx.team_with_ball, actor, "%s to %s%s" % [
		{TYPE_SPIKE: "hit hard", TYPE_CONTROLLED: "a controlled swing", TYPE_TIP: "tip", TYPE_TOOL: "tool the block, out off the hands",
			TYPE_RECYCLE: "play it softly into the block to cover it"}.get(attack_type, attack_type),
		RallyTrace.at(target), " (called by the rally, not chosen)" if not forced_type.is_empty() else (", even the best line is behind the block" if bool(aim["shadowed"]) else "")], rows)

## The blocker the hitter is attacking around: the one nearest the contact, across the net.
static func _nearest_blocker(contact_local: Vector3, blockers: Array) -> Dictionary:
	var nearest: Dictionary = {}
	for blocker in blockers:
		if nearest.is_empty() or absf(float(blocker["z"]) - contact_local.z) < absf(float(nearest["z"]) - contact_local.z):
			nearest = blocker
	return nearest

## Tooling: the line from the contact through the outside edge of the nearest blocker's
## hands (towards the nearer sideline), followed until it is TOOL_OUT beyond the sideline
## or the end line. It lands out on purpose: off the hands, out is the attackers' point.
static func _tool_spot(contact_local: Vector3, blockers: Array, court: CourtGeometry = null) -> Vector3:
	court = CourtGeometry.or_standard(court)
	var blocker: Dictionary = _nearest_blocker(contact_local, blockers)
	var outside: float = signf(contact_local.z) if absf(contact_local.z) > 0.01 else 1.0
	var edge_z: float = contact_local.z
	if not blocker.is_empty():
		var blocker_z: float = float(blocker["z"])
		outside = signf(blocker_z) if absf(blocker_z) > 0.01 else outside
		edge_z = blocker_z + outside * BLOCK_HALF_WIDTH * TOOL_EDGE
	var direction := Vector2(BLOCK_PLANE_DEPTH - contact_local.x, edge_z - contact_local.z)
	if direction.x < 0.01:
		return Vector3(TOOL_DEPTH, 0.0, outside * (court.half_width + TOOL_OUT))
	# How far along the line until it is out over the end line or the sideline.
	var to_end: float = (court.half_length + TOOL_OUT - contact_local.x) / direction.x
	var to_side: float = INF
	if absf(direction.y) > 1e-4:
		to_side = (signf(direction.y) * (court.half_width + TOOL_OUT) - contact_local.z) / direction.y
		if to_side <= 0.0:
			to_side = INF
	var along: float = minf(to_end, to_side)
	return Vector3(contact_local.x + direction.x * along, 0.0, contact_local.z + direction.y * along)

## Tip: just behind the block, on the side of the nearest blocker away from the hitter's
## usual line, short of the back-court defence.
func _tip_spot(contact_local: Vector3, blockers: Array) -> Vector3:
	var depth: float = rng.randf_range(TIP_DEPTH.x, TIP_DEPTH.y)
	var blocker: Dictionary = _nearest_blocker(contact_local, blockers)
	var z: float = contact_local.z + rng.randf_range(-1.5, 1.5)
	if not blocker.is_empty():
		var away: float = -signf(float(blocker["z"])) if absf(float(blocker["z"])) > 0.01 else 1.0
		z = float(blocker["z"]) + away * rng.randf_range(0.8, 2.0)
	var half_width: float = ctx.court().half_width
	return Vector3(depth, 0.0, clampf(z, -(half_width - 0.5), half_width - 0.5))

## Recycle: at the hands of the nearest blocker, landing just behind them if the block
## isn't there.
static func _recycle_spot(contact_local: Vector3, blockers: Array, court: CourtGeometry = null) -> Vector3:
	var half_width: float = CourtGeometry.or_standard(court).half_width
	var blocker: Dictionary = _nearest_blocker(contact_local, blockers)
	var z: float = float(blocker["z"]) if not blocker.is_empty() else contact_local.z
	return Vector3(1.5, 0.0, clampf(z, -(half_width - 0.5), half_width - 0.5))

## A soft ball at about `speed`: the high solution to the target, else one through a point
## above the hands (or the tape) at the net, else the slowest ball that gets there.
func _soft_velocity(contact: Vector3, target: Vector3, speed: float, blockers: Array) -> Vector3:
	var clear: float = ctx.rules.net_height + BallFlight.BALL_RADIUS + ROLL_SHOT_CLEARANCE
	for blocker in blockers:
		clear = maxf(clear, float(blocker["reach"]) + TIP_OVER_HANDS)
	var to_net: float = (BallFlight.NET_X - contact.x) / (target.x - contact.x) if absf(target.x - contact.x) > 1e-4 else 0.5
	var over: Vector3 = contact.lerp(target, clampf(to_net, 0.05, 0.95))
	over.y = maxf(clear, contact.y + 0.05)
	var through: Vector3 = BallFlight.velocity_through(contact, over, target, 1.0)
	if through != Vector3.ZERO and through.length() <= speed * 1.5:
		return through
	var high: Vector3 = BallFlight.velocity_for_speed(contact, target, speed, true, 1.0)
	if high != Vector3.ZERO:
		var crossing: Dictionary = BallFlight.net_crossing(contact, high, ctx.rules.net_height, 1.0)
		if not crossing.is_empty() and float(crossing["clearance"]) >= 0.0:
			return high
	if through != Vector3.ZERO:
		return through
	return BallFlight.velocity_for_speed(contact, target, BallFlight.minimum_speed(contact, target, 1.0) * 1.05, true, 1.0)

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
