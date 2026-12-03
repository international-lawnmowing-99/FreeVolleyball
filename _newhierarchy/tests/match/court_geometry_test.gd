extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Court dimensions are real (9 m x 9 m halves) and conversions are consistent.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo"]
## Players may leave the court (serving, chasing), but not by more than this.
const RUN_OFF := 4.0

func test_real_court_dimensions() -> void:
	check_eq(CourtGeometry.HALF_LENGTH, 9.0, "half-court depth")
	check_eq(CourtGeometry.HALF_WIDTH, 4.5, "half width")
	check_eq(CourtGeometry.ATTACK_LINE, 3.0, "attack line")

func test_conversion_round_trips_and_keeps_left_left() -> void:
	var left_front := Vector3(1.5, 0.0, 3.0)
	for side in [-1.0, 1.0]:
		var world := CourtGeometry.to_world(left_front, side)
		check_eq(CourtGeometry.to_team_relative(world, side), left_front, "round trip on side %s" % side)
		check(CourtGeometry.is_on_side(world, side), "team-relative point should land on the team's side")
	# The same team-relative point on opposite ends is a 180-degree rotation.
	check_eq(CourtGeometry.to_world(left_front, -1.0), Vector3(-1.5, 0.0, -3.0), "side -1 rotation")
	check_eq(CourtGeometry.to_world(left_front, 1.0), Vector3(1.5, 0.0, 3.0), "side +1 is identity")

func test_rallies_use_the_full_court() -> void:
	var sim := _sim(31)
	var deepest_serve := 0.0
	for _i in range(60):
		var point: Dictionary = sim.play_point()
		var replay: Dictionary = point.get("replay", {})
		var events: Array = replay.get("events", [])
		if events.is_empty():
			continue
		var serve_meta: Dictionary = events[0].get("metadata", {})
		var target: Dictionary = serve_meta.get("attack_target", {})
		if not target.is_empty():
			var depth := absf(float(target.x))
			deepest_serve = maxf(deepest_serve, depth)
			check(depth <= CourtGeometry.HALF_LENGTH + 0.01, "serve target beyond the end line: %s" % target)
			check(absf(float(target.z)) <= CourtGeometry.HALF_WIDTH + 0.01, "serve target outside the sidelines: %s" % target)
		for snapshot in replay.get("context_snapshots", []):
			for team in snapshot.get("teams", []):
				for player in team.get("players", []):
					var p: Dictionary = player.get("position", {})
					if p.is_empty():
						continue
					check(absf(float(p.x)) <= CourtGeometry.HALF_LENGTH + RUN_OFF, "player too far behind the court: %s" % p)
					check(absf(float(p.z)) <= CourtGeometry.HALF_WIDTH + RUN_OFF, "player too far outside the sidelines: %s" % p)
	check(deepest_serve > 6.0, "some serves should land deep in a 9 m half (deepest was %.2f m)" % deepest_serve)

func test_server_contacts_near_the_end_line() -> void:
	# The serve record's flight origin is the contact point (M2c). A jump server may
	# already be in the air over the court, so allow contact up to 1 m inside the end
	# line. The first snapshot is taken when the serve arrives, so it is only used to
	# check who served.
	var sim := _sim(32)
	for _i in range(20):
		var serving_team_name: String = sim.serving_team.team_name
		var point: Dictionary = sim.play_point()
		var snapshots: Array = point.get("replay", {}).get("context_snapshots", [])
		if snapshots.is_empty():
			continue
		var servers: Array = []
		for team in snapshots[0].get("teams", []):
			for player in team.get("players", []):
				if bool(player.get("internal_state", {}).get("is_server", false)):
					servers.append({"team": team.get("team_name", ""), "x": absf(float(player.get("position", {}).get("x", 0.0)))})
		if not check_eq(servers.size(), 1, "exactly one server per rally"):
			continue
		check_eq(servers[0]["team"], serving_team_name, "server belongs to the serving team")
		var serve_event: Dictionary = point.get("replay", {}).get("events", [{}])[0]
		var contact_x: float = absf(float(serve_event.get("metadata", {}).get("flight_origin", {}).get("x", 0.0)))
		check(contact_x >= CourtGeometry.HALF_LENGTH - 1.0, "server should contact near the 9 m end line, was at %.2f m" % contact_x)

func _sim(seed_value: int) -> MatchSimulation:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(team_a, team_b, seed_value)
