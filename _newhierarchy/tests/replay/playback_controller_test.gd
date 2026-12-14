extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R3: the playback clock. Playing emits every event once and in order, seeking and
## playing give the same picture, the ball follows its trajectory, stepping and reverse
## work, and a timeline that grows while it plays is followed.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _timeline: MatchTimeline

func before_each() -> void:
	if _timeline == null:
		var a := _team("Alpha", 101)
		var b := _team("Bravo", 201)
		var sim := MatchSimulation.new(a, b, 101)
		for _i in range(30):
			sim.play_point()
		_timeline = sim.timeline

func test_playing_emits_every_event_once_in_order() -> void:
	var controller := MatchPlaybackController.new(_timeline)
	var seen: Array = []
	controller.event_reached.connect(func(event: TimelineEvent) -> void: seen.append(event))
	controller.play()
	var guard := 0
	while controller.playing and guard < 100000:
		controller.advance(0.25)
		guard += 1
	check_eq(seen.size(), _timeline.size(), "every event")
	var in_order := true
	for i in range(seen.size()):
		in_order = in_order and seen[i] == _timeline.events[i]
	check(in_order, "in timeline order")
	check(absf(controller.time - controller.end_time()) < 0.0001, "stops at the end")

func test_seeking_and_playing_agree() -> void:
	var played := MatchPlaybackController.new(_timeline)
	played.play()
	var samples := {}
	var guard := 0
	while played.playing and guard < 100000:
		played.advance(0.37)
		guard += 1
		if guard % 5 == 0:
			samples[played.time] = var_to_str(played.state_at(played.time))
	check(samples.size() > 5, "sampled while playing")
	var sought := MatchPlaybackController.new(_timeline)
	var times := samples.keys()
	times.reverse()
	for t in times:
		sought.seek(t)
		check_eq(var_to_str(sought.state_at(sought.time)), samples[t], "same picture at %.2f" % t)

func test_the_ball_follows_its_flight() -> void:
	var controller := MatchPlaybackController.new(_timeline)
	var serve: TimelineEvent = _timeline.of_type("serve")[0]
	var half := float(serve.ball["duration"]) * 0.5
	var state := controller.state_at(serve.time + half)
	check(state["ball"] != null, "in flight")
	if state["ball"] != null:
		check((state["ball"] as Vector3).is_equal_approx(serve.ball_position_after(half)), "on the serve's trajectory")
	check_eq(state["players"].size(), 12, "and everyone on court")
	var point: TimelineEvent = _timeline.of_type("point")[0]
	check(controller.state_at(point.time)["ball"] == null, "no ball once the point is over")

func test_step_and_reverse() -> void:
	var controller := MatchPlaybackController.new(_timeline)
	var reached: Array = []
	controller.event_reached.connect(func(event: TimelineEvent) -> void: reached.append(event))
	controller.step()
	controller.step()
	check_eq(reached.size(), 2, "two steps, two events")
	check(controller.current_event() == _timeline.events[1], "on the second event")
	controller.step(-1)
	check(controller.current_event() == _timeline.events[0], "one step back")
	controller.seek(controller.end_time() * 0.5)
	var middle := controller.time
	controller.speed = -2.0
	controller.play()
	controller.advance(1.0)
	check(absf(controller.time - (middle - 2.0)) < 0.0001, "backwards at double speed")
	check_eq(reached.size(), 2, "no events emitted going backwards")

func test_a_growing_timeline() -> void:
	var growing := MatchTimeline.new()
	var controller := MatchPlaybackController.new(growing)
	var seen: Array = []
	controller.event_reached.connect(func(event: TimelineEvent) -> void: seen.append(event))
	controller.play()
	for i in range(_timeline.size()):
		growing.append(_timeline.events[i])
		controller.playing = true
		controller.advance(1000.0)
	check_eq(seen.size(), _timeline.size(), "events appended while playing are all reached")

## The 15 s between rallies is dead ball: playing shows its start and the lead-in to the
## next serve, not the whole gap.
func test_dead_ball_is_cut_short() -> void:
	var controller := MatchPlaybackController.new(_timeline)
	var point: TimelineEvent = _timeline.of_type("point")[0]
	var index := _timeline.events.find(point)
	var next: TimelineEvent = _timeline.events[index + 1]
	check(next.time - point.time > 10.0, "the clock keeps the real gap")
	controller.seek_to_event(index)
	controller.play()
	var played := 0.0
	while controller.current_index() <= index and played < 60.0:
		controller.advance(0.1)
		played += 0.1
	var shown := controller.dead_ball_hold + MatchPlaybackController.DEAD_BALL_LEAD
	check(played <= shown + 0.2, "the gap plays in about %.1f s, not %.1f s (took %.1f s)" % [shown, next.time - point.time, played])
	var whole := MatchPlaybackController.new(_timeline)
	whole.dead_ball_hold = -1.0
	whole.seek_to_event(index)
	whole.play()
	played = 0.0
	while whole.current_index() <= index and played < 60.0:
		whole.advance(0.1)
		played += 0.1
	check(played >= next.time - point.time - 0.2, "with no hold the whole gap plays")

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
