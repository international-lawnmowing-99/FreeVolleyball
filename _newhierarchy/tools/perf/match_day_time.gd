extends SceneTree

## P2 (decision 63): how long "continue" takes through each stop of a career on a
## default-size world, as the game plays it (the human's league in detail, everyone else
## with the quick model). Prints each stop's time, the days it covered and whether the
## human's match was played in it, then the mean and worst match-day stop. The budget is
## 1 s per match day. With --ahead, each stop first plays ahead on the background thread
## (as the hub does while the manager reads) and waits for it, then times "continue".
##
##   godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=12
##   godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=12 --club=BRA-C001
##   godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=12 --ahead
##   godot --headless -s res://_newhierarchy/tools/perf/match_day_time.gd -- --stops=12 --reading=500

func _initialize() -> void:
	var stops := 10
	var club_id := ""
	var seed_value := 1
	var ahead := false
	## --reading=MS: how long the manager reads before "continue" (default: until done).
	var reading_ms := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stops="):
			stops = int(arg.trim_prefix("--stops="))
		elif arg.begins_with("--club="):
			club_id = arg.trim_prefix("--club=")
		elif arg.begins_with("--reading="):
			reading_ms = int(arg.trim_prefix("--reading="))
			ahead = true
		elif arg == "--ahead":
			ahead = true
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var started := Time.get_ticks_msec()
	var world := NewCareerScreen.make_world(seed_value, RulesProfile.Gender.MEN, [] as Array[String], WorldGenerationSettings.DEFAULT_SCALE)
	if club_id == "":
		club_id = world.leagues_by_nation["ITA"][0].clubs[0].id
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = true
	loop.start(world, [club_id], 2026, seed_value)
	print("world and career ready in %d ms; club %s" % [Time.get_ticks_msec() - started, club_id])
	var match_times: Array = []
	for _i in range(stops):
		var day := loop.current_day()
		var had_match := loop.has_match_day()
		var reading := ""
		if ahead:
			var started_ahead := Time.get_ticks_msec()
			loop.presimulate()
			while loop.is_presimulating() and (reading_ms < 0 or Time.get_ticks_msec() - started_ahead < reading_ms):
				OS.delay_msec(5)
			reading = "  [read for %d ms%s]" % [Time.get_ticks_msec() - started_ahead, ", still playing ahead" if loop.is_presimulating() else ""]
		var t := Time.get_ticks_msec()
		# The human's own match first, timed apart from the rest of the world's days.
		var own := 0
		while loop.has_match_day():
			loop.play_match_day(false)
		own = Time.get_ticks_msec() - t
		loop.continue_to_next_stop()
		var spent := Time.get_ticks_msec() - t
		if had_match:
			match_times.append(spent)
		print("%s to %s: %d ms%s" % [GameDate.describe(day), GameDate.describe(loop.current_day()), spent,
			"  (match day: own match %d ms, the rest %d ms)" % [own, spent - own] if had_match else ""] + reading)
	if not match_times.is_empty():
		var total := 0
		for spent in match_times:
			total += spent
		print("match days: %d, mean %d ms, worst %d ms (budget 1000 ms)" % [match_times.size(), total / match_times.size(),
			match_times.max()])
	quit()
