extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R2: the 2D timeline player. The court maps world positions with real proportions and
## the net in the middle, a team changing ends mirrors exactly, and the player steps,
## jumps rally by rally, scrubs and plays from the timeline alone.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
const CANVAS := Vector2(1040.0, 600.0)

var _timeline: MatchTimeline

func before_each() -> void:
	if _timeline == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 31
		var a := TeamData.new()
		a.team_name = "Alpha"
		a.populate_squad(rng, NAMES, NAMES)
		var b := TeamData.new()
		b.team_name = "Bravo"
		b.populate_squad(rng, NAMES, NAMES)
		var sim := MatchSimulation.new(a, b, 32)
		for _i in range(4):
			sim.play_point()
		_timeline = sim.timeline

func test_court_mapping_keeps_proportions_and_mirrors() -> void:
	var centre := TimelineCourt2D.world_to_canvas(Vector3.ZERO, CANVAS)
	check(centre.is_equal_approx(CANVAS / 2.0), "the net's centre is the canvas centre")
	var scale := TimelineCourt2D.pixels_per_metre(CANVAS)
	var end_line := TimelineCourt2D.world_to_canvas(Vector3(CourtGeometry.HALF_LENGTH, 0.0, 0.0), CANVAS)
	var sideline := TimelineCourt2D.world_to_canvas(Vector3(0.0, 0.0, CourtGeometry.HALF_WIDTH), CANVAS)
	check(is_equal_approx(end_line.x - centre.x, CourtGeometry.HALF_LENGTH * scale), "+X is to the right, to scale")
	check(is_equal_approx(sideline.y - centre.y, CourtGeometry.HALF_WIDTH * scale), "+Z is down, at the same scale")
	check(scale * TimelineCourt2D.VIEW_LENGTH <= CANVAS.x + 0.001 and scale * TimelineCourt2D.VIEW_WIDTH <= CANVAS.y + 0.001,
		"the whole view fits")
	# Changing ends is a 180° turn about the net (CourtGeometry), so on the canvas a
	# position and its mirror sit symmetrically about the centre.
	var spot := Vector3(-6.2, 1.0, 2.7)
	var mirrored := CourtGeometry.to_world(CourtGeometry.to_team_relative(spot, -1.0), 1.0)
	var a := TimelineCourt2D.world_to_canvas(spot, CANVAS)
	var b := TimelineCourt2D.world_to_canvas(mirrored, CANVAS)
	check((a + b).is_equal_approx(CANVAS), "a team's mirror image is mirrored on screen")

## F8.1: the court drawn is the match's own, from the timeline.
func test_the_court_follows_the_profile() -> void:
	var player := TimelinePlayer2D.new()
	player.set_timeline(_timeline)
	check(player.court.court.is_standard(), "a standard match draws the standard court")
	var lines := TimelineCourt2D.court_lines(player.court.court)
	check_eq(lines["court"], Rect2(-9.0, -4.5, 18.0, 9.0), "18 m x 9 m")
	check_eq(lines["attack_lines"], [-3.0, 3.0], "3 m lines")
	var small := MatchTimeline.from_dict(_timeline.to_dict())
	small.court = {"half_length": 7.5, "half_width": 4.0, "attack_line": 2.5}
	player.set_timeline(small)
	lines = TimelineCourt2D.court_lines(player.court.court)
	check_eq(lines["court"], Rect2(-7.5, -4.0, 15.0, 8.0), "the small court's lines")
	check_eq(lines["attack_lines"], [-2.5, 2.5], "its attack lines")
	check_eq(lines["antennae"], [-4.0, 4.0], "antennae on its sidelines")
	player.free()

func test_short_names() -> void:
	check_eq(TimelineCourt2D._short("Ana Silva"), "A. Silva")
	check_eq(TimelineCourt2D._short("Ana Maria Silva"), "A. Silva")
	check_eq(TimelineCourt2D._short("[10] Tiglath-Pileser III"), "10 T. III")
	check_eq(TimelineCourt2D._short("Pelé"), "Pelé")

func test_sides_come_from_where_players_stand() -> void:
	var players := {
		"x1": {"team": "a", "position": Vector3(-4.0, 0.0, 1.0)},
		"x2": {"team": "a", "position": Vector3(-1.0, 0.0, -2.0)},
		"y1": {"team": "b", "position": Vector3(3.0, 0.0, 0.0)},
	}
	check_eq(TimelineCourt2D.sides_of(players), {"a": -1.0, "b": 1.0}, "each team's end")

func test_flight_in_state_matches_the_ball() -> void:
	var controller := MatchPlaybackController.new(_timeline)
	var flights := 0
	for i in range(200):
		var t := controller.end_time() * i / 200.0
		var state := controller.state_at(t)
		var flight: TimelineEvent = state["flight"]
		check_eq(flight == null, state["ball"] == null, "a ball in flight comes with its flight at %.2f" % t)
		if flight != null:
			flights += 1
			check((state["ball"] as Vector3).is_equal_approx(flight.ball_position_after(t - flight.time)), "the ball is on that flight")
	check(flights > 20, "the ball is in flight much of the time (%d samples)" % flights)

func test_player_steps_jumps_and_scrubs() -> void:
	var player := TimelinePlayer2D.new()
	player.set_timeline(_timeline)
	var controller := player.controller
	check_eq(player.header_label.text.begins_with("Alpha  0 – 0  Bravo"), true, "header: %s" % player.header_label.text)
	player.step(1)
	check_eq(controller.current_event(), _timeline.events[0], "the first event")
	check(player.event_label.text.contains("COIN TOSS"), "the event line describes it: %s" % player.event_label.text)
	var starts := _rally_starts()
	player.jump_rally(1)
	check_eq(controller.current_index(), starts[1], "to the first rally's first event")
	check(player.event_label.text.contains(_printer_line(starts[1])), "and it is shown: %s" % player.event_label.text)
	player.jump_rally(1)
	check_eq(controller.current_index(), starts[2], "to the second rally")
	player.step(1)
	player.step(1)
	player.jump_rally(-1)
	check_eq(controller.current_index(), starts[2], "back to the start of this rally")
	player.jump_rally(-1)
	check_eq(controller.current_index(), starts[1], "then the one before")
	player.jump_rally(-1)
	check_eq(controller.current_index(), -1, "then the start of the match")
	player.step(1)
	check_eq(controller.current_event(), _timeline.events[0], "stepping from the start")
	var start_3: float = _timeline.events[starts[3]].time
	# A dragged slider emits value_changed (a slider set from code before its first
	# frame doesn't, so emit it as a drag would).
	player.scrubber.value_changed.emit(start_3 + 0.5)
	check(is_equal_approx(controller.time, start_3 + 0.5), "the scrubber seeks")
	check(is_equal_approx(player.scrubber.value, controller.time), "and follows the clock")
	player.set_speed_index(4)
	check_eq(controller.speed, TimelinePlayer2D.SPEEDS[4], "speed choice")
	# The whole clock, dead ball included (MatchPlaybackController cuts that short).
	controller.dead_ball_hold = -1.0
	player.play_pause()
	check(controller.playing, "plays")
	player._process(1.0)
	check(is_equal_approx(controller.time, start_3 + 0.5 + TimelinePlayer2D.SPEEDS[4]), "the clock runs at the chosen speed")
	player.play_pause()
	check(not controller.playing, "pauses")
	check(not player.court.libero_keys.is_empty(), "liberos come from the lineups")
	check_eq(player.court.team_names, {"a": "Alpha", "b": "Bravo"}, "team names")
	player.free()

func _printer_line(index: int) -> String:
	var printer := TimelineTextPrinter.new()
	printer.print_lines(_timeline)
	return printer.describe(_timeline.events[index]).strip_edges()

## Index of each rally's first event, by rally number.
func _rally_starts() -> Dictionary:
	var starts := {}
	for i in range(_timeline.events.size()):
		var rally := _timeline.events[i].rally
		if rally > 0 and not starts.has(rally):
			starts[rally] = i
	return starts
