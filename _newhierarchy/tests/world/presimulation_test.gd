extends "res://_newhierarchy/tests/framework/TestCase.gd"

## P2 (decision 63): playing ahead on a background thread gives the same career as playing
## each day when it comes, and a command throws away what was played ahead.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_playing_ahead_changes_nothing", "test_a_command_throws_away_what_was_played_ahead"]

const PARALLEL_TESTS := true

func _career(seed_value: int) -> CareerLoop:
	var world := NewCareerScreen.make_world(seed_value, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	# The human's league (Vatican City's two clubs) in detail, so the human's own match is
	# played ahead too; Italy's leagues with the quick model.
	loop.detailed_human_leagues = true
	loop.start(world, [club.id], 2026, seed_value)
	return loop

func _wait(loop: CareerLoop) -> void:
	while loop.is_presimulating():
		OS.delay_msec(5)

func test_playing_ahead_changes_nothing() -> void:
	var plain := _career(41)
	var ahead := _career(41)
	var used := 0
	var own_used := 0
	for _stop in range(8):
		plain.continue_to_next_stop()
		ahead.presimulate()
		_wait(ahead)
		own_used += 1 if ahead._presim_own.has("sim") else 0
		used += ahead._presim_results.size()
		ahead.continue_to_next_stop()
		check_eq(ahead.current_day(), plain.current_day(), "the same stop")
	check(used > 0, "matches were played ahead (%d)" % used)
	check(own_used > 0, "and the human's own match (%d times)" % own_used)
	for id in plain.season.progress:
		check_eq((ahead.season.progress[id] as CompetitionProgress).results, (plain.season.progress[id] as CompetitionProgress).results,
			"%s's results are the same" % id)
	var texts := func(loop: CareerLoop) -> Array: return loop.inbox.map(func(item: Dictionary) -> String: return str(item["text"]))
	check_eq(texts.call(ahead), texts.call(plain), "and so is the news")

func test_a_command_throws_away_what_was_played_ahead() -> void:
	var loop := _career(42)
	for _stop in range(4):
		loop.continue_to_next_stop()
	loop.presimulate()
	_wait(loop)
	if not check(not loop._presim_results.is_empty() or loop._presim_own.has("sim"), "something was played ahead"):
		return
	loop.submit({"type": "ratings_visible", "on": true})
	check(loop._presim_results.is_empty() and loop._presim_own.is_empty() and loop.season.presimulated.is_empty(),
		"a command throws it away")
	# Joined mid-way, a continue keeps what was finished and plays the rest on the day.
	loop.presimulate()
	loop.continue_to_next_stop()
	check_false(loop.is_presimulating(), "the thread is done before the world moves on")
