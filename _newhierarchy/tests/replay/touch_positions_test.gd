extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M12, first stage (changes 3 and 4 of docs/movement-review.md): the timeline places the
## players as they stood at each contact, and a passer stays where they played the ball.
## The gaps that remain (the server, the hitter) close with the planner changes that follow.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const TouchGaps = preload("res://_newhierarchy/tools/replay/touch_gaps.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _played: MatchSimulation

func test_first_contacts_are_recorded_near_the_ball() -> void:
	var gaps: Dictionary = TouchGaps.gaps_by_type(_match().timeline)
	for type in ["receive", "dig", "block"]:
		var list: Array = gaps.get(type, [])
		check(not list.is_empty(), "%s touches recorded" % type)
		list.sort()
		var median: float = list[list.size() / 2]
		check(median < 2.0, "%s: the toucher is near the ball at contact (median %.2f m)" % [type, median])

func test_the_serve_shows_the_rally_start() -> void:
	var sim := _match()
	var serve: TimelineEvent = sim.timeline.of_type("serve")[0]
	var receive: TimelineEvent = sim.timeline.of_type("receive")[0]
	check(not serve.players.is_empty(), "the serve has its own snapshot")
	var moved := 0
	var at_serve := {}
	for player in serve.players:
		at_serve[player["athlete"]] = player["position"]
	for player in receive.players:
		if at_serve.has(player["athlete"]) and (at_serve[player["athlete"]] as Vector3).distance_to(player["position"]) > 0.1:
			moved += 1
	check(moved > 0, "and the players have moved by the reception (%d)" % moved)

func test_the_passer_recovers_from_where_they_played_it() -> void:
	var events: Array = _match().timeline.events
	var checked := 0
	for i in range(events.size() - 1):
		var receive: TimelineEvent = events[i]
		var next: TimelineEvent = events[i + 1]
		if receive.type != "receive" or next.type != "set" or next.rally != receive.rally:
			continue
		var contact: Vector3 = receive.ball["origin"]
		for player in next.players:
			if str(player["athlete"]) != receive.actor:
				continue
			checked += 1
			check_eq(str(player["intent"]), "transition_after_pass", "the passer is recovering, not chasing the pass")
			var position: Vector3 = player["position"]
			var moved := Vector2(position.x - contact.x, position.z - contact.z).length()
			check(moved <= 10.0 * float(receive.ball["duration"]) + 0.01,
				"from the contact (%.2f m in %.2f s)" % [moved, float(receive.ball["duration"])])
	check(checked > 0, "passes followed by sets (%d)" % checked)

func _match() -> MatchSimulation:
	if _played != null:
		return _played
	_played = _sim(7)
	while not _played.match_over:
		_played.play_point()
	return _played

func _sim(seed_value: int) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value, null, MatchFixtures.short_rules())
