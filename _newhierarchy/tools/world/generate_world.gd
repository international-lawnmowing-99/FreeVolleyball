extends SceneTree

## Generates a world and reports its size and how long it took (W2–W5).
##
##   godot --headless -s res://_newhierarchy/tools/world/generate_world.gd                 # the full world
##   godot --headless -s res://_newhierarchy/tools/world/generate_world.gd -- --scale=0.3 --seed=4
##   godot --headless -s res://_newhierarchy/tools/world/generate_world.gd -- --nations=BRA,ITA,USA

func _initialize() -> void:
	var settings := WorldGenerationSettings.new()
	var seed_value := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var started := Time.get_ticks_msec()
	SimulationDirector.new().generate_game_world(world, rng)
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	var tiers := 0
	for nation_id in world.leagues_by_nation:
		tiers = maxi(tiers, world.leagues_by_nation[nation_id].size())
	print("%d nations, %d athletes (%d free agents), %d clubs in %d leagues (deepest pyramid %d tiers), %d national teams, in %.1f s" % [
		world.leagues_by_nation.size(), world.players.size(), world.free_agent_players.size(), world.clubs.size(),
		world.leagues.size(), tiers, world.national_teams.size(), seconds])
	quit(0)
