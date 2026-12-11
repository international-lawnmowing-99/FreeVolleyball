extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P1: a career saved in the middle of a live match day keeps the match where it was, as
## its seed and the manager's commands (N0), and a loaded save plays on to the same result.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_half_played_match_is_saved_and_resumed", "test_the_hub_saves_and_resumes_the_live_match"]

const SAVE_PATH := "user://mid_match_save_test.res"

func test_a_half_played_match_is_saved_and_resumed() -> void:
	var loop := _career()
	var sim := loop.begin_match_day()
	check_not_null(sim, "a match day to play")
	if sim == null:
		return
	var slot := loop.human_slot(sim)
	for i in range(30):
		if i == 8:
			check_eq(loop.submit_match_command(sim, MatchCommand.timeout(slot, "manager").to_dict()), "", "a timeout")
		if i == 14:
			check_eq(loop.submit_match_command(sim, MatchCommand.tactic_change(slot, "prefer_middle_sets", 1.6, "manager").to_dict()),
				"", "a tactic change")
		sim.play_point()
	# A command waiting for the next rally is saved too.
	check_eq(loop.submit_match_command(sim, MatchCommand.timeout(slot, "manager").to_dict()), "", "a timeout for the next rally")
	var snapshot := loop.match_snapshot(sim)
	check_eq(int(snapshot.get("rally_number", -1)), sim.rally_number, "the snapshot knows how far the match went")
	check_eq(loop.save_to(SAVE_PATH), OK, "saved mid-match")
	var loaded := CareerLoop.load_from(SAVE_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	check(loaded.has_saved_match(), "the save holds the match")
	var resumed := loaded.resume_match_day()
	check_not_null(resumed, "and it resumes")
	if resumed == null:
		return
	check_false(loaded.has_saved_match(), "once")
	check_eq(resumed.rally_number, sim.rally_number, "at the same rally")
	check_eq(resumed.score.serialise(), sim.score.serialise(), "with the same score")
	check_eq(resumed.command_journal, sim.command_journal, "and the same commands, the waiting one included")
	check_eq(resumed.timeline.content_hash(), sim.timeline.content_hash(), "the same match so far, touch for touch")
	# Both play on to the same result.
	while not sim.match_over:
		sim.play_point()
	while not resumed.match_over:
		resumed.play_point()
	check_eq(resumed.score.serialise(), sim.score.serialise(), "and finish the same")
	loaded.finish_match_day(resumed)
	check_false(loaded.has_match_day(), "the result goes into the season")
	check(loaded.match_snapshot(resumed).is_empty(), "a finished match leaves nothing to save")
	check(loaded.to_dict()["live_match"].is_empty(), "nor does the career")

func test_the_hub_saves_and_resumes_the_live_match() -> void:
	var loop := _career()
	var game := GameMain.new()
	game.open_career(loop, str(loop.human_clubs[0]))
	var hub := game.hub
	hub.watch_live()
	check(hub._live_in_progress(), "watching live")
	for _i in range(12):
		hub.live.next_rally()
	var rally := hub.live.sim.rally_number
	var name := "mid_match_save_test"
	check_eq(CareerSaves.save(hub.loop, hub.club_id, name), OK, "saved during the match")
	check_eq(hub.save_career(), OK, "the hub's own save doesn't finish the match")
	check(hub._live_in_progress() and hub.live.sim.rally_number == rally, "which goes on where it was")
	check(game.open_save(name), "loaded")
	CareerSaves.delete(name)
	CareerSaves.delete(CareerSaves.name_for(_club_name(loop)))
	check(game.hub.live != null and game.hub.live.sim != null, "the Live tab is open again")
	if game.hub.live != null and game.hub.live.sim != null:
		check_eq(game.hub.live.sim.rally_number, rally, "at the rally it had reached")
		check(game.hub._live_in_progress(), "and playable")
	# Out of the tree the hubs never stop playing ahead themselves (_exit_tree), and a thread
	# still playing would run into the next test's save loading.
	loop.stop_presimulation()
	if game.hub != null and game.hub.loop != null:
		game.hub.loop.stop_presimulation()
	game.free()

func _career() -> CareerLoop:
	var world := NewCareerScreen.make_world(43, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.start(world, [club.id], 2026, 43)
	var guard := 0
	while not loop.has_match_day() and guard < 50:
		loop.continue_to_next_stop()
		guard += 1
	return loop

static func _club_name(loop: CareerLoop) -> String:
	for club in loop.world.clubs:
		if club.id == str(loop.human_clubs[0]):
			return club.name
	return ""
