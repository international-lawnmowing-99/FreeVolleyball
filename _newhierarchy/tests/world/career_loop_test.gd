extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G2 (headless core): "continue" advances the career to the next stop, news arrives in the
## inbox, and a season's end plays the athletes' year and schedules the next season.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := [
	"test_the_match_day_waits_to_be_played",
	"test_a_match_day_can_be_played_a_rally_at_a_time",
	"test_an_unwatched_match_is_coached_by_the_assistant",
]

func test_continue_stops_on_match_days_and_the_season_end() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["ITA"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [human], 2026, 9)
	check_eq(str(loop.inbox[0]["kind"]), "season_start", "the season is announced")
	var news := loop.continue_to_next_stop()
	check(news.any(func(item: Dictionary) -> bool: return item["kind"] == "transfer_window"), "the first stop is the transfer window's closing")
	# Italy's windows (Data/transfer_windows.json) stop the career a few times in the summer.
	while not news.any(func(item: Dictionary) -> bool: return item["kind"] == "result") and loop.current_day() < GameDate.from_ymd(2027, 1, 1):
		news = loop.continue_to_next_stop()
	check(GameDate.to_ymd(loop.calendar.today - 1)["month"] >= 10, "the first match stop is in the season")
	check(news.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "with the human club's result in the news")
	var stops := 1
	while not loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "year_end") and stops < 200:
		loop.continue_to_next_stop()
		stops += 1
	check(stops > 3, "a stop for each of the club's match days (%d)" % stops)
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "champions"), "the champions are announced")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "club_competition"), "the club competitions are played in the winter")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "international"), "and the VNL in May")
	check(not loop.world.international_circuit.history.is_empty(), "into the world's history")
	check_eq(loop.season_year, 2027, "the next season is scheduled")
	check_eq(GameDate.to_ymd(loop.calendar.today - 1), {"year": 2027, "month": 6, "day": 30}, "on 30 June")
	var next := loop.continue_to_next_stop()
	check(next.any(func(item: Dictionary) -> bool: return item["kind"] == "transfer_window"), "the summer window comes first")
	while not next.any(func(item: Dictionary) -> bool: return item["kind"] == "result") and loop.season_year == 2027 and loop.current_day() < GameDate.from_ymd(2028, 1, 1):
		next = loop.continue_to_next_stop()
	check(next.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "and the next season plays on")

func test_a_saved_career_plays_on_the_same() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 62
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["ITA"][0].clubs[1].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [human], 2026, 4)
	for _i in range(3):
		loop.continue_to_next_stop()
	var path := "user://career_loop_test.res"
	check_eq(loop.save_to(path), OK, "saved")
	var loaded := CareerLoop.load_from(path)
	check(loaded != null, "loaded")
	if loaded == null:
		return
	check_eq(loaded.calendar.today, loop.calendar.today, "on the same day")
	check_eq(loaded.calendar.pending_count(), loop.calendar.pending_count(), "with the same events to come")
	var original_news: Array = []
	var loaded_news: Array = []
	for _i in range(25):
		original_news.append_array(loop.continue_to_next_stop().map(func(item: Dictionary) -> String: return item["text"]))
		loaded_news.append_array(loaded.continue_to_next_stop().map(func(item: Dictionary) -> String: return item["text"]))
	check(original_news.size() > 10, "plenty happened (%d)" % original_news.size())
	check_eq(loaded_news, original_news, "the same news, season end and next season included")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_the_match_day_waits_to_be_played() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 63
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["VAT"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.start(world, [human], 2026, 5)
	loop.advance_to_match_day()
	check(loop.has_match_day(), "the calendar stops on the match day with the match waiting")
	var waiting := loop.match_day()
	check(waiting["home"] == human or waiting["away"] == human, "the human club's match")
	check_false(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "not played yet")
	var sim := loop.play_match_day()
	check(sim != null and sim.match_over, "played in full detail, ready to watch")
	check(sim.timeline.size() > 50, "with its timeline")
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "result"), "and the result is in the news")
	check_false(loop.has_match_day(), "nothing waits any more")
	var table := loop.season.table(world.leagues_by_nation["VAT"][0].id)
	check(table.any(func(row: Dictionary) -> bool: return str(row["team"]) == human and int(row["played"]) == 1), "the table counts it")
	# P1.1, decision 56: the human club's match keeps its timeline, in the save too.
	var kept := loop.replay(str(waiting["key"]))
	check(kept != null and kept.content_hash() == sim.timeline.content_hash(), "its replay is kept")
	check_eq(loop.replays.size(), 1, "and only the human club's")
	var loaded := CareerLoop.from_dict(world, loop.to_dict())
	check(loaded.replay(str(waiting["key"])) != null, "saved with the career")

func test_a_match_day_can_be_played_a_rally_at_a_time() -> void:
	# R6's core: the screen plays points, the manager calls a timeout between them, and the
	# finished match goes into the season.
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 64
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["VAT"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.start(world, [human], 2026, 8)
	loop.advance_to_match_day()
	check(loop.has_match_day(), "a match day")
	var sim := loop.begin_match_day()
	var slot := loop.human_slot(sim)
	check(slot in ["a", "b"], "the human club is in it")
	check(sim.assisted_slots.is_empty(), "watching: nobody coaches for the manager")
	for _i in range(3):
		sim.play_point()
	var before := sim.timeline.events.size()
	check_eq(loop.submit_match_command(sim, MatchCommand.timeout(slot).to_dict()), "", "the manager calls a timeout")
	check(loop.submit_match_command(sim, MatchCommand.timeout(MatchSimulation.other_slot(slot)).to_dict()) != "",
		"but not for the opponents")
	sim.play_point()
	check(sim.timeline.events.size() > before, "the timeline grows a rally at a time")
	check(sim.match_events().any(func(e: Dictionary) -> bool: return e.get("type") == "timeout" and e.get("team") == slot),
		"the timeout was taken")
	loop.finish_match_day(sim)
	check(sim.match_over, "finishing plays the rest")
	check_false(loop.has_match_day(), "and the result is in the season")

func test_an_unwatched_match_is_coached_by_the_assistant() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 65
	SimulationDirector.new().generate_game_world(world, rng)
	var human: String = world.leagues_by_nation["VAT"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.start(world, [human], 2026, 8)
	# G4.4: the AI club keeps the 6-2 against the human club's block, and in this world that
	# makes every match too one-sided for a call; its usual 5-1 gives the close match this
	# test needs.
	for manager in world.managers:
		if not manager.is_human:
			manager.standing_orders.erase(ManagerData.OPPONENT_SYSTEMS)
	loop.advance_to_match_day()
	# Over a few match days (any one match may need no calls).
	var calls := 0
	for _day in range(4):
		if not loop.has_match_day():
			loop.continue_to_next_stop()
		var sim := loop.play_match_day()
		if sim == null:
			continue
		var slot := loop.human_slot(sim)
		check(sim.assisted_slots.has(slot), "the assistant coached")
		calls += sim.match_events().filter(func(e: Dictionary) -> bool:
			return e.get("team") == slot and e.get("type") in ["timeout", "substitution"]).size()
		if calls > 0:
			break
	check(calls > 0, "and made calls for the human club")
