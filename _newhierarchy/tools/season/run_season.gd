extends SceneTree

## Plays a domestic season (C3) and reports champions and timing. With --detailed every
## match uses the full MatchSimulation (decision 4): run it on a few nations to measure,
## and it extrapolates the cost of a whole world's season.
##
##   godot --headless -s res://_newhierarchy/tools/season/run_season.gd -- --nations=NZL --scale=0.3 --detailed
##   godot --headless -s res://_newhierarchy/tools/season/run_season.gd -- --scale=0.3

func _initialize() -> void:
	var settings := WorldGenerationSettings.new()
	var detailed := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
		elif arg == "--detailed":
			detailed = true
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	SimulationDirector.new().generate_game_world(world, rng)
	var play := SeasonRunner.detailed_play(world, 1) if detailed else SeasonRunner.rating_play(world, 1)
	var started := Time.get_ticks_msec()
	var outcomes := SeasonRunner.new().run(world, play, [], detailed)
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	var matches := 0
	for nation_id in outcomes:
		var outcome: Dictionary = outcomes[nation_id]
		for league in outcome["leagues"]:
			matches += league["results"].size()
		matches += outcome["cup"]["results"].size()
		print("%s: league %s, cup %s" % [nation_id, outcome["leagues"][0]["champion"], outcome["cup"]["champion"]])
	var per_match := seconds / maxf(1.0, matches)
	print("%d matches in %.1f s (%.3f s a match, %s, %d threads)" % [matches, seconds, per_match,
		"detailed, background mode" if detailed else "rating stand-in", OS.get_processor_count()])
	if detailed:
		var full := SimulationWorldState.new()
		var clubs := 0
		for nation in NationCatalogue.load_default().nations:
			var size := int(TalentPoolModel.new().pool_for(nation)["size"])
			clubs += clampi(size / settings.squad_size, settings.min_teams_per_tier, settings.max_teams_per_tier * settings.max_tiers)
		# A double round robin of about 12 clubs: 22 matches a club, half as many fixtures.
		var full_matches := clubs * 11
		print("a full world (~%d clubs, ~%d league matches) would take about %.1f hours at this speed" % [clubs, full_matches, full_matches * per_match / 3600.0])
	quit(0)
