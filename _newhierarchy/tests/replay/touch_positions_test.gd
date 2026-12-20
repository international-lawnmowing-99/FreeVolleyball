extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M12 (docs/movement-review.md): the timeline places the players as they stood at each
## contact (change 3), a passer stays where they played the ball (4), whoever plays a ball
## is at it, the hitter's approach planned backwards from the hit (1), and the server's
## sequence ends at the serve's contact (5). How fast players had to move to get there is
## for the shared movement model (change 2).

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

func test_every_toucher_can_reach_the_ball() -> void:
	var gaps: Dictionary = TouchGaps.gaps_by_type(_match().timeline)
	for type in ["serve", "receive", "set", "spike", "dig"]:
		var list: Array = gaps.get(type, [])
		list.sort()
		# M15: a passer or setter plays it at a stretch, a hitter at arm's length; nobody is
		# put on the ball.
		var reach: float = PlayerMovementPlanner.HITTING_ARM if type in ["serve", "spike"] else MovementModel.LUNGE_REACH
		check(not list.is_empty() and float(list.back()) < reach + MovementCheck.TOLERANCE, "%s: within reach of the ball (worst %.2f m)" % [type, float(list.back()) if not list.is_empty() else -1.0])

func test_hitters_only_need_a_hitters_speed() -> void:
	var speeds: Dictionary = TouchGaps.speeds_by_type(_match().timeline)
	var spikes: Array = speeds.get("spike", [])
	spikes.sort()
	check(not spikes.is_empty(), "spikes measured")
	var median: float = spikes[spikes.size() / 2]
	check(median < 5.0, "the median hitter covers their approach at a running pace (%.2f m/s)" % median)
	var over := spikes.filter(func(v: float) -> bool: return v > 7.0).size()
	check(over * 5 < spikes.size(), "few need more than 7 m/s (%d of %d)" % [over, spikes.size()])

func test_receivers_move_on_their_read_of_the_serve() -> void:
	# Change 6: the receiver whose ball it looks like moves on their read (or lets a ball
	# they read out go); nobody tracks the server's aim any more.
	var actions := {}
	for event in _match().timeline.of_type("receive"):
		for player in event.players:
			actions[str(player["action"])] = true
	check(actions.has("track_serve_read"), "receivers track their read of the serve (%s)" % str(actions.keys()))
	check_false(actions.has("track_serve_target"), "not the server's aim")

func test_the_playback_follows_each_players_path() -> void:
	# Waypoints (M12): every touch's players carry their path to the next contact, and the
	# playback is on that path, not on a straight line between the two snapshots.
	var timeline := _match().timeline
	var controller := MatchPlaybackController.new(timeline)
	var followed := 0
	var off_line := 0
	for i in range(timeline.events.size() - 1):
		var event: TimelineEvent = timeline.events[i]
		var next: TimelineEvent = timeline.events[i + 1]
		if event.players.is_empty() or next.players.is_empty() or next.rally != event.rally or next.time - event.time < 0.4:
			continue
		var middle := (event.time + next.time) / 2.0
		var state: Dictionary = controller.state_at(middle)
		for player in event.players:
			var path: Array = player.get("path", [])
			if path.is_empty():
				continue
			followed += 1
			check(absf(float(path[0][0]) - event.time) < 0.2, "the path starts at its touch")
			var shown: Vector3 = state["players"][player["athlete"]]["position"]
			var on_line: Vector3 = (player["position"] as Vector3).lerp(_position_of(next, player["athlete"], shown), 0.5)
			if shown.distance_to(on_line) > 0.3:
				off_line += 1
	check(followed > 100, "players carry paths (%d)" % followed)
	check(off_line > 0, "and the playback follows them where they bend (%d)" % off_line)

func _position_of(event: TimelineEvent, athlete: String, fallback: Vector3) -> Vector3:
	for player in event.players:
		if player["athlete"] == athlete:
			return player["position"]
	return fallback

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
			# M14: a passer who is a hitter goes into their own approach instead.
			check(str(player["intent"]) in ["transition_after_pass", "attack_runup_start", "arrive_at_contact"],
				"the passer is recovering or approaching, not chasing the pass: %s" % player["intent"])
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
