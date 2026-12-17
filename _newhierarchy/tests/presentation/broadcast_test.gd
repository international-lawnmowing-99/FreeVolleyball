extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U12 (docs/ui-design.md §6.11 "The broadcast court", §7.8, §8.8, §8.14): the broadcast camera's
## projection (the style frame's camera, symmetry about the centre line, depth order), blockers
## drawn in the air, the point-by-point chart's data never ahead of playback, set point and
## match point from the rules, how points were won, and no point graphic while a rally plays.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _played: MatchSimulation

## The approved style frame's camera (gen/court.py: focal 1060 px, centre 742, 452 on a
## 1480 × 1080 court area, its axes x across and y along the court): its corners land where
## the frame drew them, so the repo's world axes are translated right.
func test_the_style_frames_camera() -> void:
	var camera := BroadcastCamera.new()
	camera.focal = 1060.0
	camera.centre = Vector2(742.0, 452.0)
	check_vec(camera.to_screen(Vector3(-9.0, 0.0, 4.5)), Vector2(1054.3, 957.3), "the near right corner")
	check_vec(camera.to_screen(Vector3(-9.0, 0.0, -4.5)), Vector2(429.7, 957.3), "the near left corner")
	check_vec(camera.to_screen(Vector3(9.0, 0.0, -4.5)), Vector2(570.9, 240.3), "the far left corner")
	check_vec(camera.to_screen(Vector3(-3.0, 0.0, 4.5)), Vector2(986.9, 615.2), "the near attack line's right end")
	check_vec(camera.to_screen(camera.target), camera.centre, "the camera looks at its target")

func test_the_court_is_symmetric_about_the_centre_line() -> void:
	var camera := BroadcastCamera.new()
	camera.fit(Rect2(0, 0, 800, 600))
	var middle := camera.to_screen(Vector3.ZERO).x
	check(absf(middle - 400.0) < 0.01, "the court's centre is in the middle across (%.2f)" % middle)
	for x in [-9.0, -3.0, 0.0, 3.0, 9.0]:
		for z in [0.5, 2.0, 4.5]:
			for y in [0.0, 2.43]:
				var left := camera.to_screen(Vector3(x, y, -z))
				var right := camera.to_screen(Vector3(x, y, z))
				check(absf((left.x + right.x) / 2.0 - middle) < 0.01 and absf(left.y - right.y) < 0.01,
					"(%.1f, %.1f, ±%.1f) mirrors about the centre line" % [x, y, z])
	check(camera.to_screen(Vector3(0, 0, 4.5)).x > middle, "world +Z is screen right")

func test_depth_and_size_follow_the_distance() -> void:
	var camera := BroadcastCamera.new()
	camera.fit(Rect2(0, 0, 800, 600))
	var near := camera.to_screen(Vector3(-9, 0, 0))
	var far := camera.to_screen(Vector3(9, 0, 0))
	check(far.y < near.y, "the far end line is higher on the screen")
	check(camera.depth(Vector3(9, 0, 0)) > camera.depth(Vector3(0, 0, 0)) and camera.depth(Vector3(0, 0, 0)) > camera.depth(Vector3(-9, 0, 0)),
		"depth grows down the court")
	check(camera.pixels_per_metre(Vector3(9, 0, 0)) < camera.pixels_per_metre(Vector3(-9, 0, 0)), "far things are smaller")
	var top := camera.to_screen(Vector3(0, 2.43, 0))
	check(top.y < camera.to_screen(Vector3.ZERO).y, "up is up the screen")
	for point in BroadcastCamera.framing_points(CourtGeometry.standard()):
		check(Rect2(0, 0, 800, 600).grow(0.5).has_point(camera.to_screen(point)), "fit keeps %s in view" % str(point))

func test_blockers_are_drawn_in_the_air() -> void:
	var block := {"time": 10.0, "team": "b", "height": 3.1}
	var blocker := {"team": "b", "position": Vector3(0.4, 0.0, 1.0)}
	var lifted := BroadcastCourtPainter.lifted_position(blocker, block, 10.0)
	check(lifted.y >= 0.3, "at the block, a blocker at the net is off the floor (%.2f)" % lifted.y)
	check(lifted.y + BroadcastCourtPainter.DISC_HEIGHT > RulesProfile.DEFAULT_NET_HEIGHT, "with the disc above the tape")
	check_eq(BroadcastCourtPainter.lifted_position(blocker, block, 11.0).y, 0.0, "and back down a second later")
	check_eq(BroadcastCourtPainter.lifted_position({"team": "b", "position": Vector3(6.0, 0.0, 1.0)}, block, 10.0).y, 0.0,
		"a back-row player stays down")
	check_eq(BroadcastCourtPainter.lifted_position({"team": "a", "position": Vector3(-0.4, 0.0, 1.0)}, block, 10.0).y, 0.0,
		"so does the attacking side")

func test_set_point_and_match_point_follow_the_rules() -> void:
	var rules := RulesProfile.fivb_men()
	check_eq(BroadcastFacts.point_tag(rules, 1, [24, 22], [0, 0]), {"slot": "a", "kind": "set"}, "24–22")
	check_eq(BroadcastFacts.point_tag(rules, 1, [23, 24], [0, 0]), {"slot": "b", "kind": "set"}, "23–24")
	check_eq(BroadcastFacts.point_tag(rules, 1, [24, 24], [0, 0]), {}, "24–24: win by two")
	check_eq(BroadcastFacts.point_tag(rules, 1, [27, 26], [0, 0]), {"slot": "a", "kind": "set"}, "27–26")
	check_eq(BroadcastFacts.point_tag(rules, 1, [20, 10], [0, 0]), {}, "20–10 is not a set point")
	check_eq(BroadcastFacts.point_tag(rules, 3, [24, 20], [2, 0]), {"slot": "a", "kind": "match"}, "two sets up: match point")
	check_eq(BroadcastFacts.point_tag(rules, 3, [20, 24], [2, 0]), {"slot": "b", "kind": "set"}, "the side behind only has a set point")
	check_eq(BroadcastFacts.point_tag(rules, 5, [14, 12], [2, 2]), {"slot": "a", "kind": "match"}, "the fifth set is to 15")
	check_eq(BroadcastFacts.point_tag(rules, 5, [14, 14], [2, 2]), {}, "14–14 in the fifth")
	check_eq(BroadcastFacts.point_tag(rules, 5, [16, 15], [2, 2]), {"slot": "a", "kind": "match"}, "16–15 in the fifth")
	check_eq(BroadcastFacts.point_tag(rules, 1, [25, 23], [0, 0]), {"slot": "a", "kind": "set_won"}, "25–23: the set is won")
	check_eq(BroadcastFacts.point_tag(rules, 4, [23, 25], [1, 2]), {"slot": "b", "kind": "match_won"}, "and the match")
	var short := MatchFixtures.short_rules(2, 7, 5)
	check_eq(BroadcastFacts.point_tag(short, 1, [6, 4], [0, 0]), {"slot": "a", "kind": "set"}, "a short format's target")
	check_eq(BroadcastFacts.point_tag(short, 3, [4, 2], [1, 1]), {"slot": "a", "kind": "match"}, "and its deciding set")

func test_the_chart_never_runs_ahead_of_playback() -> void:
	var timeline := _match().timeline
	var seen := 0
	var set_number := 1
	for i in range(timeline.events.size()):
		var event: TimelineEvent = timeline.events[i]
		if event.set_number != set_number:
			set_number = event.set_number
			seen = 0
		var points := BroadcastFacts.set_points(timeline, i, set_number)
		if event.type == "point":
			seen += 1
			var after: Array = event.details.get("score_after", event.score)
			if event.cause in ["set_over", "match_over"]:
				# The set's last point records the next set's 0–0; its set end has the final score.
				after = timeline.events[i + 1].score if i + 1 < timeline.events.size() and timeline.events[i + 1].type == "set_end" else after
			check_eq(points.count("a"), int(after[0]), "the chart's points for a match the score after event %d" % i)
			check_eq(points.count("b"), int(after[1]), "and b's")
			check_eq(points.back(), event.team, "the last bar is the point just played")
		check_eq(points.size(), seen, "event %d: only the points played back" % i)

func test_rally_length_and_run() -> void:
	var timeline := _match().timeline
	var points: Array[String] = ["a", "b", "b", "b"]
	check_eq(BroadcastFacts.current_run(points), {"team": "b", "length": 3}, "three in a row")
	check_eq(BroadcastFacts.current_run([] as Array[String]), {"team": "", "length": 0}, "none before the first point")
	var first_point := -1
	for i in range(timeline.events.size()):
		if timeline.events[i].type == "point":
			first_point = i
			break
	check(BroadcastFacts.last_rally(timeline, first_point - 1).is_empty(), "no rally before the first point is played back")
	var rally := BroadcastFacts.last_rally(timeline, first_point)
	check(int(rally["contacts"]) >= 1 and float(rally["seconds"]) >= 0.0, "the first rally's length (%s)" % str(rally))

func test_how_points_were_won() -> void:
	var timeline := _match().timeline
	var tags := {}
	for i in range(timeline.events.size()):
		var point: TimelineEvent = timeline.events[i]
		if point.type != "point":
			continue
		var story := BroadcastFacts.point_story(timeline, i)
		var tag := str(story["tag"])
		tags[tag] = int(tags.get(tag, 0)) + 1
		if tag == "":
			continue
		var touch: TimelineEvent = timeline.events[int(story["touch"])]
		check(touch.rally == point.rally, "the touch is from the point's rally")
		match tag:
			BroadcastFacts.KILL, BroadcastFacts.TIP:
				check(touch.type == "spike" and touch.team == point.team, "a kill is the winner's attack")
			BroadcastFacts.ACE:
				check(touch.type == "serve" and touch.team == point.team, "an ace is the winner's serve")
			BroadcastFacts.BLOCK:
				check(touch.type == "block" and touch.cause == "kill_block" and touch.team == point.team, "a block is a stuff block")
			BroadcastFacts.ERROR:
				check(touch.team != point.team, "an error is the other side's")
		check(str(story["how"]) != "", "every tag says how")
	check(int(tags.get(BroadcastFacts.KILL, 0)) > 0 and int(tags.get(BroadcastFacts.ERROR, 0)) > 0, "kills and errors happen (%s)" % str(tags))

func test_squad_numbers_are_stable_and_per_team() -> void:
	var timeline := _match().timeline
	var numbers := BroadcastFacts.squad_numbers(timeline)
	check(not numbers.is_empty(), "everyone named in the line-ups has a number")
	var names := BroadcastFacts.names_of(timeline)
	for key in names:
		check(numbers.has(key), "%s has a number" % key)
	check_eq(numbers, BroadcastFacts.squad_numbers(timeline), "the same each time")

func test_the_chart_has_a_text_equivalent() -> void:
	var points: Array[String] = ["a", "a", "b"]
	check_eq(PointByPointChart.describe(2, points, {"a": "VAL", "b": "CAS"}), "Set 2: VAL 2, CAS 1. Points in order: VAL, VAL, CAS.", "in words")
	var chart := PointByPointChart.new()
	chart.show_points(2, points, "a", {"a": Color.RED, "b": Color.BLUE}, {"a": "VAL", "b": "CAS"}, {"contacts": 9, "seconds": 11.4},
		{"team": "a", "length": 2})
	check_eq(chart.rally_chip.text, "Rally: 9 contacts · 11.4 s", "the rally chip")
	check(chart.bars.accessibility_description.begins_with("Set 2: VAL 2"), "the bars' description")
	chart.free()

## The live screen: the graphic only between rallies, never while one plays; the chart and the
## tag follow the moment played back; the ticker carries the graphic's words.
func test_no_graphic_while_a_rally_plays() -> void:
	var view := LiveMatchView.new()
	view.watch(_sim(61), "a")
	var shown := 0
	for _i in range(30):
		if view.sim.match_over:
			break
		view.next_rally()
		check(not view.between_rallies(), "the rally plays")
		check(not view.point_graphic.visible, "no point graphic while it plays")
		check_eq(view.momentum.score_label.text, "%d–%d" % [int(view.scorebug.state["points"][0]), int(view.scorebug.state["points"][1])],
			"the chart shows the score played back")
		view.skip_to_decision()
		if view.point_graphic.visible:
			shown += 1
			check(view.ticker.text.to_lower().contains(view.point_graphic.how.text.to_lower()), "the ticker says the same (%s)" % view.ticker.text)
	check(shown > 0, "the graphic showed between rallies")
	view.next_rally()
	if not view.sim.match_over or not view.between_rallies():
		check(not view.point_graphic.visible, "and goes when the next rally starts")
	view.free()

func test_the_graphic_goes_when_the_manager_acts() -> void:
	var view := LiveMatchView.new()
	view.watch(_sim(62), "a")
	for _i in range(30):
		view.next_rally()
		view.skip_to_decision()
		if view.point_graphic.visible:
			break
	check(view.point_graphic.visible, "a graphic to dismiss")
	view.open_panel("Tactics")
	check(not view.point_graphic.visible, "opening a panel dismisses it")
	view.free()

func _match() -> MatchSimulation:
	if _played == null:
		_played = _sim(60)
		_played.record_detail = false
		while not _played.match_over:
			_played.play_point()
	return _played

func _sim(seed_value: int) -> MatchSimulation:
	var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value, null,
		MatchFixtures.short_rules())
	sim.record_detail = false
	return sim

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team

func check_vec(got: Vector2, want: Vector2, message: String) -> void:
	check(got.distance_to(want) < 0.6, "%s: %s, want %s" % [message, str(got), str(want)])
