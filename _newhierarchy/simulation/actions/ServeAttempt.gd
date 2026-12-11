extends Attempt
class_name ServeAttempt

enum ServeType {
	UNDERARM,
	FLOAT,
	JUMP
}

enum ServeAggression {
	SAFETY,
	MODERATE,
	AGGRESSIVE
}

## Fault chance for a moderate serve by an average server. Aggression scales it and serve
## skill shrinks it. M2c replaces this roll with faults that come out of the ball flight.
## The serve's flight (M2c). The server picks a target (the serve plan) and how much to
## clear the net by, from aggression; if they have the power to hit that flat a ball, the
## flight is the parabola through contact, that point over the net and the target.
## Otherwise they hit as hard as they can and the clearance is whatever that gives.
## Execution error then turns the launch by an amount scaled by skill, aggression and serve
## type. A serve that hits the net or crosses outside the antennae is a fault right then;
## one heading long or wide stays in play until it lands (the receivers may play it).

## Gap between ball and tape the server aims for, by aggression (metres).
const AIMED_CLEARANCE := {"safety": 0.6, "moderate": 0.35, "aggressive": 0.2}
## Fraction of the server's top speed they swing at, by aggression.
const SPEED_FRACTION := {"safety": 0.8, "moderate": 0.9, "aggressive": 0.98}
## Top speed (m/s) = base + per_skill × serve/100, by serve type. Replaces legacy's single
## 140 km/h cap. Speeds are at contact; drag is BallFlight.arrival_speed().
const TOP_SPEED := {"underarm": [9.0, 3.0], "float": [15.0, 6.0], "jump": [20.0, 12.0]}
## Effective gravity per serve type: topspin pulls a jump serve down; a float has none.
const JUMP_GRAVITY_SCALE_RANGE := Vector2(2.0, 3.0)
## Execution error at error factor 1 (radians, radians, fraction of speed).
## M10b: raised a fifth from 0.011, 0.035 and 0.035, which missed 10 % of serves (elite
## men miss about 15 %).
const ELEVATION_ERROR: float = 0.013
const AZIMUTH_ERROR: float = 0.042
const SPEED_ERROR: float = 0.042
const AGGRESSION_ERROR := {"safety": 0.6, "moderate": 1.0, "aggressive": 1.5}
const TYPE_ERROR := {"underarm": 0.6, "float": 1.0, "jump": 1.3}
## Where the receiver plays the ball.
const RECEIVE_CONTACT_HEIGHT: float = 0.9
## A float's wobble at serve skill 100: how much it takes off readability (0..1).
const FLOAT_WOBBLE: float = 0.3
## How far into the tape (ball bottom below it, metres) a serve can clip it and still
## roll over; deeper is a plain net fault.
const NET_CORD_BAND: float = 0.1
## After a net cord: share of the speed kept along the court, and of the vertical speed
## turned into a pop upwards.
const NET_CORD_SPEED_KEPT: float = 0.2
const NET_CORD_POP: float = 0.2

## Where the server hits the ball, in world space. The engine sets it before resolve().
var contact_point: Vector3 = Vector3.ZERO

func resolve() -> ServeOutcome:
	var outcome: ServeOutcome = ServeOutcome.new()
	var serve_type: int = _planned_serve_type()
	var serve_aggression: int = _planned_serve_aggression()
	var type_name: String = _serve_type_name(serve_type)
	var aggression_name: String = _serve_aggression_name(serve_aggression)
	var attack_target: Vector3 = ctx.serve_target

	var gravity_scale: float = 1.0
	if serve_type == ServeType.JUMP:
		gravity_scale = rng.randf_range(JUMP_GRAVITY_SCALE_RANGE.x, JUMP_GRAVITY_SCALE_RANGE.y)

	outcome.actor = actor

	outcome.metadata["action"] = "serve"
	outcome.metadata["serve_type"] = type_name
	outcome.metadata["serve_aggression"] = aggression_name
	outcome.metadata["attack_target"] = VectorData.to_dict(attack_target)
	outcome.metadata["serve_target_strategy"] = ctx.serve_target_strategy
	outcome.metadata["target_receiver_name"] = ctx.serve_target_receiver_name
	outcome.metadata["target_receiver_reception"] = ctx.serve_target_reception
	outcome.metadata["topspin"] = gravity_scale
	outcome.metadata["floating"] = serve_type == ServeType.FLOAT

	var origin: Vector3 = contact_point
	if attack_target == Vector3.ZERO:
		attack_target = CourtGeometry.to_world(Vector3(6.0, 0.0, 0.0), ctx.court_side_for(ctx.team_with_ball))
	var target := Vector3(attack_target.x, 0.0, attack_target.z)
	var top_speed: float = top_speed_for(type_name, float(actor.serve) if actor != null else 50.0)
	var intended: Vector3 = intended_velocity(origin, target, top_speed * float(SPEED_FRACTION[aggression_name]),
		float(AIMED_CLEARANCE[aggression_name]), gravity_scale, ctx.rules.net_height)

	var error_factor: float = _error_factor(type_name, aggression_name)
	var elevation_error: float = rng.randfn(0.0, ELEVATION_ERROR * error_factor)
	var azimuth_error: float = rng.randfn(0.0, AZIMUTH_ERROR * error_factor)
	var speed_error: float = rng.randfn(0.0, SPEED_ERROR * error_factor)
	var actual: Vector3 = BallFlight.perturbed(intended, elevation_error, azimuth_error, 1.0 + speed_error)
	if ctx.tracing:
		RallyTrace.roll(ctx, "error factor %.2f: rolled %+.2f° up or down, %+.2f° across, %+.1f %% speed" % [error_factor,
			rad_to_deg(elevation_error), rad_to_deg(azimuth_error), speed_error * 100.0], RallyTrace.error_short(elevation_error, azimuth_error, speed_error))
	var flight: Dictionary = BallFlight.judge(origin, actual, gravity_scale, ctx.rules.net_height, RECEIVE_CONTACT_HEIGHT, ctx.court())

	outcome.metadata["flight_origin"] = VectorData.to_dict(origin)
	outcome.metadata["gravity_scale"] = gravity_scale
	outcome.metadata["intended_velocity"] = VectorData.to_dict(intended)
	outcome.metadata["error_factor"] = error_factor
	outcome.metadata["serve_speed_kmh"] = actual.length() * 3.6
	outcome.metadata["net_clearance"] = float(flight.get("net_clearance", -1.0))
	outcome.metadata["landing_position"] = VectorData.to_dict(flight["landing"])
	outcome.metadata["arrival_speed"] = BallFlight.arrival_speed(actual.length(), Vector2(flight["landing"].x - origin.x, flight["landing"].z - origin.z).length())
	outcome.metadata["projected_velocity"] = VectorData.to_dict(actual)
	outcome.metadata["projected_topspin"] = gravity_scale
	outcome.metadata["projected_target_position"] = VectorData.to_dict(flight["end"])
	outcome.metadata["projected_flight_time"] = float(flight["end_time"])

	outcome.metadata["lands_in"] = bool(flight["lands_in"])
	outcome.metadata["out_kind"] = str(flight["out_kind"])
	var fault: String = str(flight["fault"])
	# How much a float wobbles (and so how hard it is to read) grows with the server's skill.
	var wobble: float = FLOAT_WOBBLE * clampf(float(actor.serve) / 100.0, 0.0, 1.2) if serve_type == ServeType.FLOAT and actor != null else 0.0
	outcome.metadata["wobble"] = wobble
	var net_cord: Dictionary = {}
	if fault == "net" and flight.has("net_clearance") and float(flight["net_clearance"]) >= -NET_CORD_BAND:
		# The ball clips the tape. The higher it hits it the likelier it rolls over; a serve
		# that touches the net and goes over is legal.
		var over_chance: float = (float(flight["net_clearance"]) + NET_CORD_BAND) / NET_CORD_BAND
		var cord_roll: float = rng.randf()
		outcome.metadata["net_cord_roll"] = cord_roll
		if ctx.tracing:
			RallyTrace.roll(ctx, "clips the tape; rolls over? " + RallyTrace.against(cord_roll, over_chance))
		if cord_roll < over_chance:
			net_cord = _net_cord_flight(flight["end"], BallFlight.velocity_at(actual, float(flight["end_time"]), gravity_scale), ctx.court())
			fault = ""
	if not fault.is_empty():
		outcome.success = false
		outcome.service_error = true
		outcome.terminal = true
		outcome.point_winner = ctx.team_with_ball
		outcome.metadata["result"] = AttemptResults.SERVE_FAULT
		outcome.metadata["fault_kind"] = fault
	else:
		# A serve heading out is still in play: the receivers may play it, or leave it and
		# let it land (the fault is recorded then, by the engine).
		outcome.success = true
		outcome.terminal = false
		outcome.metadata["result"] = AttemptResults.SERVE_IN_PLAY
		ctx.incoming_flight = {
			"origin": origin, "velocity": actual, "gravity_scale": gravity_scale,
			"now": float(flight["end_time"]), "read_time": float(flight["end_time"]),
			"source": "serve", "readability": 1.0 - wobble,
			"sender": actor, "sender_team": ctx.team_without_ball,
		}
		if not net_cord.is_empty():
			# The serve's record stops at the tape; the engine records the net cord and the
			# ball's new path from there, which the receivers can hardly read.
			outcome.metadata["net_cord"] = net_cord
			ctx.incoming_flight = {
				"origin": net_cord["origin"], "velocity": net_cord["velocity"], "gravity_scale": 1.0,
				"now": float(net_cord["time"]), "read_time": float(net_cord["time"]),
				"source": "serve", "readability": PassAttempt.READABILITY["net_cord"],
				"sender": actor, "sender_team": ctx.team_without_ball,
			}

	return outcome

## The ball's path after clipping the tape: it keeps a share of its speed along the
## court and pops up a little. {"origin", "velocity", "target", "time"}; target and time
## are where the receivers would play it.
static func _net_cord_flight(cord_point: Vector3, incoming: Vector3, court: CourtGeometry = null) -> Dictionary:
	var velocity := Vector3(incoming.x * NET_CORD_SPEED_KEPT, absf(incoming.y) * NET_CORD_POP + 0.5, incoming.z * NET_CORD_SPEED_KEPT)
	var after: Dictionary = BallFlight.follow(cord_point, velocity, 1.0, RECEIVE_CONTACT_HEIGHT, court)
	return {"origin": cord_point, "velocity": velocity, "target": after["end"], "time": float(after["end_time"])}

## Contact height for the serve type: underarm at the hip, a standing float at full
## reach, a jump serve at reach plus jump.
static func contact_height_for(athlete: AthleteData, serve_type: String) -> float:
	var height: float = float(athlete.height) if athlete != null and athlete.height > 0.0 else 1.85
	var jump: float = float(athlete.vertical_jump) if athlete != null else 0.8
	match serve_type:
		"underarm":
			return 1.0
		"jump":
			return height * 1.25 + jump
	return height * 1.25

static func top_speed_for(serve_type: String, serve_skill: float) -> float:
	var row: Array = TOP_SPEED.get(serve_type, TOP_SPEED["float"])
	return float(row[0]) + float(row[1]) * clampf(serve_skill / 100.0, 0.0, 1.2)

## The launch the server means to make: through the aimed point over the net if they can
## hit that hard, otherwise at the speed they have (the clearance is then the result).
static func intended_velocity(origin: Vector3, target: Vector3, speed: float, aimed_clearance: float, gravity_scale: float,
		net_height: float = RulesProfile.DEFAULT_NET_HEIGHT) -> Vector3:
	var to_net: float = (BallFlight.NET_X - origin.x) / (target.x - origin.x) if absf(target.x - origin.x) > 1e-4 else 0.5
	var net_point: Vector3 = origin.lerp(target, clampf(to_net, 0.05, 0.95))
	net_point.y = net_height + BallFlight.BALL_RADIUS + aimed_clearance
	var through: Vector3 = BallFlight.velocity_through(origin, net_point, target, gravity_scale)
	if through != Vector3.ZERO and through.length() <= speed:
		return through
	# Not strong enough for that flat a ball: hit as hard as possible, flat if that still
	# gets over the tape, otherwise lofted.
	var usable: float = maxf(speed, BallFlight.minimum_speed(origin, target, gravity_scale) * 1.01)
	var flat: Vector3 = BallFlight.velocity_for_speed(origin, target, usable, false, gravity_scale)
	var crossing: Dictionary = BallFlight.net_crossing(origin, flat, net_height, gravity_scale)
	if not crossing.is_empty() and float(crossing["clearance"]) >= aimed_clearance:
		return flat
	var lofted: Vector3 = BallFlight.velocity_for_speed(origin, target, usable, true, gravity_scale)
	return lofted if lofted != Vector3.ZERO else flat

func _error_factor(type_name: String, aggression_name: String) -> float:
	var skill: float = float(actor.serve) / 100.0 if actor != null else 0.5
	return clampf(1.2 - skill, 0.25, 1.2) * float(AGGRESSION_ERROR[aggression_name]) * float(TYPE_ERROR[type_name])

func _choose_serve_type() -> int:
	return rng.randi_range(0, 2)

func _choose_serve_aggression() -> int:
	return rng.randi_range(0, 2)

func _planned_serve_type() -> int:
	match ctx.serve_type:
		"underarm":
			return ServeType.UNDERARM
		"jump":
			return ServeType.JUMP
		_:
			return ServeType.FLOAT

func _planned_serve_aggression() -> int:
	match ctx.serve_aggression:
		"safety":
			return ServeAggression.SAFETY
		"aggressive":
			return ServeAggression.AGGRESSIVE
		_:
			return ServeAggression.MODERATE

func _serve_type_name(serve_type: int) -> String:
	match serve_type:
		ServeType.UNDERARM:
			return "underarm"
		ServeType.FLOAT:
			return "float"
		_:
			return "jump"

func _serve_aggression_name(serve_aggression: int) -> String:
	match serve_aggression:
		ServeAggression.SAFETY:
			return "safety"
		ServeAggression.MODERATE:
			return "moderate"
		_:
			return "aggressive"
