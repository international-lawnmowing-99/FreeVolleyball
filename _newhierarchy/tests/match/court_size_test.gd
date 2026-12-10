extends "res://_newhierarchy/tests/framework/TestCase.gd"

## F8.1: a match played under a profile with a smaller court keeps its line calls,
## serves and players to that court. The standard court is unchanged (fingerprint probes,
## court_geometry_test, court_symmetry_test).

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
const HALF_LENGTH := 7.5
const HALF_WIDTH := 4.0
const ATTACK_LINE := 2.5

func test_a_ball_is_judged_on_this_court() -> void:
	var small := CourtGeometry.new(HALF_LENGTH, HALF_WIDTH, ATTACK_LINE)
	var deep := Vector3(8.2, 0.0, 0.0)
	check(BallFlight.lands_in(deep), "in on the standard court")
	check(not BallFlight.lands_in(deep, small), "long on the small one")
	check(not BallFlight.inside_antennae(Vector3(0.0, 2.6, 4.2), small), "outside the small court's antennae")
	check(BallFlight.inside_antennae(Vector3(0.0, 2.6, 4.2)), "inside the standard antennae")
	# The same flight, judged on each court.
	var origin := Vector3(-9.5, 3.0, 0.0)
	var velocity := BallFlight.velocity_for_speed(origin, deep, 20.0, false)
	var standard: Dictionary = BallFlight.judge(origin, velocity, 1.0, 2.43, 0.8)
	var on_small: Dictionary = BallFlight.judge(origin, velocity, 1.0, 2.43, 0.8, small)
	check_eq([standard["lands_in"], on_small["lands_in"], on_small["out_kind"]], [true, false, "long"], "the small court calls it long")

	# In a match on the small court, every serve's call agrees with the court and every
	# aimed serve is inside it.
	var sim := _sim(41)
	check(sim.court.half_length == HALF_LENGTH and sim._create_rally_context().court() == sim.court, "the rally plays on the match's court")
	var serves := 0
	var outs := 0
	for _i in range(60):
		var point: Dictionary = sim.play_point()
		var events: Array = point.get("replay", {}).get("events", [])
		if events.is_empty():
			continue
		var meta: Dictionary = events[0].get("metadata", {})
		if not meta.has("landing_position"):
			continue
		serves += 1
		var landing := VectorData.from_dict(meta["landing_position"], Vector3.ZERO)
		var expected := small.contains(landing, BallFlight.BALL_RADIUS)
		check_eq(bool(meta["lands_in"]), expected, "the serve's call follows the court: %s" % landing)
		if not expected:
			outs += 1
		var target := VectorData.from_dict(meta.get("attack_target", {}), Vector3.ZERO)
		if target != Vector3.ZERO:
			check(absf(target.x) <= HALF_LENGTH and absf(target.z) <= HALF_WIDTH, "aimed inside the small court: %s" % target)
	check(serves > 30, "enough serves (%d)" % serves)

func test_no_player_is_planned_off_court() -> void:
	var sim := _sim(42)
	var limit_x := HALF_LENGTH + CourtGeometry.FREE_ZONE + 0.001
	var limit_z := HALF_WIDTH + CourtGeometry.FREE_ZONE + 0.001
	var deepest := 0.0
	for _i in range(40):
		var point: Dictionary = sim.play_point()
		var replay: Dictionary = point.get("replay", {})
		var events: Array = replay.get("events", [])
		if not events.is_empty():
			var origin: Dictionary = events[0].get("metadata", {}).get("flight_origin", {})
			if not origin.is_empty():
				var contact_x := absf(float(origin.x))
				check(contact_x >= HALF_LENGTH - 1.0 and contact_x <= HALF_LENGTH + 2.5,
					"the server contacts near this court's end line, was at %.2f m" % contact_x)
		for snapshot in replay.get("context_snapshots", []):
			for team in snapshot.get("teams", []):
				for player in team.get("players", []):
					var p: Dictionary = player.get("position", {})
					if p.is_empty():
						continue
					deepest = maxf(deepest, absf(float(p.x)))
					check(absf(float(p.x)) <= limit_x and absf(float(p.z)) <= limit_z, "player outside the free zone: %s" % p)
					var goal: Dictionary = player.get("goal_position", {})
					if not goal.is_empty():
						check(absf(float(goal.x)) <= limit_x and absf(float(goal.z)) <= limit_z, "goal outside the free zone: %s" % goal)
	check(deepest > 0.0, "positions were recorded")

func test_a_small_court_match_finishes() -> void:
	var sim := _sim(43)
	sim.record_detail = false
	sim.play_match()
	check(sim.match_over, "a seeded match on a 15 m x 8 m court plays to the end")
	check_eq(sim.timeline.court, {"half_length": HALF_LENGTH, "half_width": HALF_WIDTH, "attack_line": ATTACK_LINE},
		"the timeline records the court")
	var copy := MatchTimeline.from_dict(sim.timeline.to_dict())
	check_eq(copy.court_geometry().half_length, HALF_LENGTH, "and it survives a round trip")

func _sim(seed_value: int) -> MatchSimulation:
	var rules := RulesProfile.new()
	rules.profile_id = "small_court"
	rules.court_half_length = HALF_LENGTH
	rules.court_half_width = HALF_WIDTH
	rules.attack_line = ATTACK_LINE
	check_eq(rules.validate(), "", "the small court is playable")
	return MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value, null, rules)

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
