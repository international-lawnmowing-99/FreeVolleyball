extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M2c: serve, attack and block fly real trajectories (BallFlight), and their faults come
## out of the flight rather than separate probability rolls.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 120
const SEED := 5
const NET := 2.43
const EPSILON := 0.001

var _played: Dictionary = {}

# --- BallFlight maths ---

func test_three_point_fit_passes_through_net_point_and_target() -> void:
	var start := Vector3(-9.5, 2.3, 1.0)
	var over_net := Vector3(0.0, 2.9, 0.2)
	var target := Vector3(6.0, 0.0, -1.0)
	# Put the middle point on the straight start-target line in plan view.
	over_net = Vector3(0.0, 2.9, lerpf(start.z, target.z, (0.0 - start.x) / (target.x - start.x)))
	for gravity_scale in [1.0, 2.5]:
		var velocity := BallFlight.velocity_through(start, over_net, target, gravity_scale)
		check(velocity != Vector3.ZERO, "a fit exists")
		var crossing := BallFlight.net_crossing(start, velocity, NET, gravity_scale)
		check(absf(crossing["position"].y - over_net.y) < EPSILON, "passes the net point (g x%.1f): %s" % [gravity_scale, str(crossing["position"])])
		_check_reaches(start, velocity, gravity_scale, target, "three-point fit")

func test_legacy_over_net_solver_matches_the_three_point_fit() -> void:
	# Kept by decision: the legacy solver must give the same flight as velocity_through().
	var start := Vector3(-9.5, 2.3, 1.0)
	var target := Vector3(6.0, 0.0, -1.0)
	var over_net := Vector3(0.0, 2.9, lerpf(start.z, target.z, (0.0 - start.x) / (target.x - start.x)))
	for gravity_scale in [1.0, 2.5]:
		var legacy := BallFlight.legacy_velocity_over_net(start, target, over_net.y, gravity_scale)
		var fit := BallFlight.velocity_through(start, over_net, target, gravity_scale)
		check(legacy != Vector3.ZERO, "legacy solver finds a flight (g x%.1f)" % gravity_scale)
		check(legacy.distance_to(fit) < EPSILON, "legacy %s equals fit %s" % [str(legacy), str(fit)])
		_check_reaches(start, legacy, gravity_scale, target, "legacy solver")
	check_eq(BallFlight.legacy_velocity_over_net(Vector3(-9.0, 3.0, 0.0), Vector3(6.0, 0.0, 0.0), 1.0), Vector3.ZERO, "no fit under the line")

func test_three_point_fit_rejects_a_middle_point_under_the_line() -> void:
	var velocity := BallFlight.velocity_through(Vector3(-9.0, 3.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(6.0, 0.0, 0.0))
	check_eq(velocity, Vector3.ZERO, "no downward-curving parabola fits")

func test_speed_solutions_land_on_target_at_that_speed() -> void:
	var start := Vector3(-1.0, 3.2, 0.5)
	var target := Vector3(6.0, 0.0, -2.0)
	for high in [false, true]:
		var velocity := BallFlight.velocity_for_speed(start, target, 20.0, high, 1.3)
		check(absf(velocity.length() - 20.0) < EPSILON, "speed kept")
		_check_reaches(start, velocity, 1.3, target, "high" if high else "low")
	check_eq(BallFlight.velocity_for_speed(start, target, 2.0, false), Vector3.ZERO, "too slow to get there")
	var slowest := BallFlight.minimum_speed(start, target)
	check(BallFlight.velocity_for_speed(start, target, slowest * 1.001, false) != Vector3.ZERO, "minimum speed reaches")

func test_judge_faults_only_at_the_net_and_reads_long_and_wide() -> void:
	var start := Vector3(-9.5, 2.3, 0.0)
	var in_play := BallFlight.judge(start, _through(start, 0.4, Vector3(6.0, 0.0, 0.0)), 1.0, NET, 0.9)
	check_eq([in_play["fault"], in_play["lands_in"]], ["", true], "clears and lands in")
	check_eq(BallFlight.judge(start, _through(start, -0.2, Vector3(6.0, 0.0, 0.0)), 1.0, NET, 0.9)["fault"], "net", "into the tape")
	var antenna_start := Vector3(-9.5, 2.3, 9.0)
	check_eq(BallFlight.judge(antenna_start, _through(antenna_start, 0.4, Vector3(2.0, 0.0, 4.0)), 1.0, NET, 0.9)["fault"], "antenna", "crosses outside the antenna")
	# Long and wide are not faults at the hit: the ball is still in play until it lands.
	var long_ball := BallFlight.judge(start, _through(start, 0.4, Vector3(10.5, 0.0, 0.0)), 1.0, NET, 0.9)
	check_eq([long_ball["fault"], long_ball["lands_in"], long_ball["out_kind"]], ["", false, "long"], "past the end line")
	var wide_ball := BallFlight.judge(start, _through(start, 0.4, Vector3(4.0, 0.0, 6.0)), 1.0, NET, 0.9)
	check_eq([wide_ball["fault"], wide_ball["lands_in"], wide_ball["out_kind"]], ["", false, "wide"], "outside the sideline")
	check(float(long_ball["end"].y) > 0.5, "a ball going long still has a point where it can be played")
	# A ball on the line is in.
	check(BallFlight.lands_in(Vector3(9.0 + BallFlight.BALL_RADIUS * 0.5, 0.0, 0.0)), "touching the end line is in")

func test_net_clearance_counts_the_ball_radius() -> void:
	var start := Vector3(-9.0, 2.6, 0.0)
	var target := Vector3(6.0, 0.0, 0.0)
	var tape_level := BallFlight.velocity_through(start, Vector3(0.0, NET + 0.05, 0.0), target)
	check(float(BallFlight.net_crossing(start, tape_level, NET)["clearance"]) < 0.0, "a ball whose centre is 5 cm over the tape still hits it")

func test_flight_maths_mirrors_with_the_court() -> void:
	var start := Vector3(-9.5, 2.3, 1.5)
	var target := Vector3(6.0, 0.0, -2.0)
	var velocity := BallFlight.velocity_for_speed(start, target, 18.0, false, 1.5)
	var mirrored := BallFlight.velocity_for_speed(CourtGeometry.to_world(start, -1.0), CourtGeometry.to_world(target, -1.0), 18.0, false, 1.5)
	check(mirrored.is_equal_approx(CourtGeometry.direction_to_world(velocity, -1.0)), "velocity mirrors")
	var turned := BallFlight.perturbed(velocity, 0.02, 0.05, 1.03)
	var turned_mirrored := BallFlight.perturbed(mirrored, 0.02, 0.05, 1.03)
	check(turned_mirrored.is_equal_approx(CourtGeometry.direction_to_world(turned, -1.0)), "execution error mirrors")

func test_serve_contact_height_and_speed_by_type() -> void:
	var athlete := AthleteData.new()
	athlete.height = 1.9
	athlete.vertical_jump = 0.85
	check(ServeAttempt.contact_height_for(athlete, "jump") > ServeAttempt.contact_height_for(athlete, "float"), "a jump serve is hit higher")
	check(ServeAttempt.contact_height_for(athlete, "float") > ServeAttempt.contact_height_for(athlete, "underarm"), "a float is hit above the head")
	check(ServeAttempt.top_speed_for("jump", 80.0) > ServeAttempt.top_speed_for("float", 80.0), "jump serves are faster")
	check(ServeAttempt.top_speed_for("jump", 90.0) > ServeAttempt.top_speed_for("jump", 40.0), "better servers hit harder")

func test_a_strong_server_aims_at_the_chosen_clearance() -> void:
	var start := Vector3(-9.5, 2.3, 0.0)
	var target := Vector3(6.0, 0.0, 0.0)
	var velocity := ServeAttempt.intended_velocity(start, target, 30.0, 0.3, 1.0)
	var clearance := float(BallFlight.net_crossing(start, velocity, NET)["clearance"])
	check(absf(clearance - 0.3) < 0.01, "clears by the aimed 0.3 m, got %.3f" % clearance)
	_check_reaches(start, velocity, 1.0, target, "aimed serve")
	var weak := ServeAttempt.intended_velocity(start, target, 12.0, 0.3, 1.0)
	check(float(BallFlight.net_crossing(start, weak, NET)["clearance"]) >= 0.3, "a weaker server arcs it higher instead of hitting the net")

# --- seeded rallies ---

func test_every_serve_attack_and_block_lands_on_its_target() -> void:
	var played := _seeded_rallies()
	check(played.flights_checked > 200, "expected many flights, got %d" % played.flights_checked)
	check_eq(played.missed_target, [], "flights that don't arrive where the record says")

func test_each_flight_starts_where_the_last_touch_left_the_ball() -> void:
	check_eq(_seeded_rallies().broken_chain, [], "flight origin differs from the previous touch's position")

func test_faults_come_from_the_flight_when_the_rule_is_broken() -> void:
	var played := _seeded_rallies()
	check(played.serve_faults > 0, "some serves should go into the net")
	check(played.landings > 0, "some balls should be left to land")
	check_eq(played.fault_mismatch, [], "a recorded fault the flight doesn't show (or the reverse)")

# --- helpers ---

func _through(start: Vector3, clearance: float, target: Vector3) -> Vector3:
	var to_net := (0.0 - start.x) / (target.x - start.x)
	var over := start.lerp(target, to_net)
	over.y = NET + BallFlight.BALL_RADIUS + clearance
	return BallFlight.velocity_through(start, over, target)

func _check_reaches(start: Vector3, velocity: Vector3, gravity_scale: float, target: Vector3, label: String) -> void:
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var time := Vector2(target.x - start.x, target.z - start.z).length() / horizontal
	var arrival := BallFlight.position_at(start, velocity, time, gravity_scale)
	check(arrival.distance_to(target) < EPSILON, "%s: arrives at %s, not %s" % [label, str(arrival), str(target)])

func _seeded_rallies() -> Dictionary:
	if _played.is_empty():
		_played = _play(SEED, RALLIES)
	return _played

func _play(seed_value: int, rally_count: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	var flights_checked := 0
	var missed_target: Array[String] = []
	var broken_chain: Array[String] = []
	var fault_mismatch: Array[String] = []
	var serve_faults := 0
	var spike_errors := 0
	var landings := 0
	for _i in range(rally_count):
		if sim.match_over:
			break
		var point: Dictionary = sim.play_point()
		var events: Array = point["replay"].get("events", [])
		var touches: Array = point["replay"].get("ball_touches", [])
		for index in range(events.size()):
			var event: Dictionary = events[index]
			var action := str(event.get("action", ""))
			if not action in ["serve", "spike", "block", "landing", "net_cord"]:
				continue
			var metadata: Dictionary = event.get("metadata", {})
			var origin := _vec(metadata.get("flight_origin", {}))
			var velocity := _vec(metadata.get("projected_velocity", {}))
			var target := _vec(metadata.get("projected_target_position", {}))
			var gravity_scale := float(metadata.get("gravity_scale", 1.0))
			var time := float(metadata.get("projected_flight_time", 0.0))
			flights_checked += 1
			var arrival := BallFlight.position_at(origin, velocity, time, gravity_scale)
			if arrival.distance_to(target) > EPSILON:
				missed_target.append("%s: %s vs %s" % [action, str(arrival), str(target)])
			# The replay's topspin field carries the same gravity scale.
			if index < touches.size() and absf(float(touches[index].get("topspin", 0.0)) - gravity_scale) > EPSILON:
				missed_target.append("%s: replay gravity %.3f vs %.3f" % [action, float(touches[index].get("topspin", 0.0)), gravity_scale])
			if index > 0 and index - 1 < touches.size():
				var previous := _vec(touches[index - 1].get("position", {}))
				if previous.distance_to(origin) > EPSILON:
					broken_chain.append("%s from %s, last touch left it at %s" % [action, str(origin), str(previous)])
			if action in ["serve", "spike"]:
				# Only a rule broken at the net is a fault at the hit. A ball heading out is
				# in play, and becomes a fault only if it lands ("landing" out).
				var contact_height: float = ServeAttempt.RECEIVE_CONTACT_HEIGHT if action == "serve" else AttackAttempt.DIG_CONTACT_HEIGHT
				var judged: Dictionary = BallFlight.judge(origin, velocity, gravity_scale, NET, contact_height)
				var faulted: bool = str(event.get("result", "")) in ["fault", "error"]
				var recorded := str(metadata.get("fault_kind" if action == "serve" else "error_kind", "")) if faulted else ""
				if action == "serve":
					serve_faults += 1 if faulted else 0
				else:
					spike_errors += 1 if faulted else 0
				# A serve that clips the tape and rolls over (a net cord) is legal and in play.
				if action == "serve" and metadata.has("net_cord") and str(judged["fault"]) == "net" and recorded.is_empty():
					continue
				if str(judged["fault"]) != recorded:
					fault_mismatch.append("%s: judged '%s', recorded '%s'" % [action, judged["fault"], recorded])
				if not faulted and bool(event.get("terminal", false)):
					fault_mismatch.append("%s heading %s ended the rally at the hit" % [action, judged["out_kind"]])
			elif action == "landing":
				landings += 1
				# The point goes by where it lands: out, against whoever touched it last.
				if str(event.get("result", "")) == "out" and str(touches[index].get("team_name", "")) == str(point.get("point_winner_name", "")):
					fault_mismatch.append("a ball landing out scored for the team that sent it")
	return {
		"flights_checked": flights_checked,
		"missed_target": missed_target,
		"broken_chain": broken_chain,
		"fault_mismatch": fault_mismatch,
		"serve_faults": serve_faults,
		"spike_errors": spike_errors,
		"landings": landings,
	}

func _vec(serialised: Variant) -> Vector3:
	if typeof(serialised) != TYPE_DICTIONARY:
		return Vector3.ZERO
	return Vector3(float(serialised.get("x", 0.0)), float(serialised.get("y", 0.0)), float(serialised.get("z", 0.0)))
