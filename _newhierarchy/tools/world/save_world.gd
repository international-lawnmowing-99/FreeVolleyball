extends SceneTree

## Generates a world, saves it, loads it back and prints the times and the file size (P1).
##
##   godot --headless -s res://_newhierarchy/tools/world/save_world.gd -- --scale=0.1
##   godot --headless -s res://_newhierarchy/tools/world/save_world.gd -- --scale=1 --path=user://full.res

func _initialize() -> void:
	var settings := WorldGenerationSettings.new()
	var path := "user://world_save_bench.res"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
		elif arg.begins_with("--path="):
			path = arg.trim_prefix("--path=")
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var started := Time.get_ticks_msec()
	SimulationDirector.new().generate_game_world(world, rng)
	var generated := Time.get_ticks_msec()
	var error := WorldSave.save_to(world, path)
	var saved := Time.get_ticks_msec()
	var loaded := WorldSave.load_from(path)
	var done := Time.get_ticks_msec()
	var file := FileAccess.open(path, FileAccess.READ)
	print("athletes %d, clubs %d: generated %.1f s, saved %.1f s (%s, %.1f MB), loaded %.1f s (%d athletes)" % [
		world.players.size(), world.clubs.size(), (generated - started) / 1000.0, (saved - generated) / 1000.0,
		error_string(error), file.get_length() / 1048576.0 if file != null else 0.0, (done - saved) / 1000.0,
		loaded.players.size() if loaded != null else -1])
	quit(0)
