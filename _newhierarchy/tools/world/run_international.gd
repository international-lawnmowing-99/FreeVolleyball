extends SceneTree

## Plays international years (C5) on a generated world with the quick model and prints
## each competition's host, champion and podium, the VNL's movements, and the world
## ranking's top ten at the end of each year.
##
##   godot --headless -s res://_newhierarchy/tools/world/run_international.gd -- --years=4
##   godot --headless -s res://_newhierarchy/tools/world/run_international.gd -- --years=8 --first=2025 --seed=3 --scale=0.1

func _initialize() -> void:
	var years := 4
	var first := 2025
	var seed_value := 1
	var settings := WorldGenerationSettings.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--years="):
			years = int(arg.trim_prefix("--years="))
		elif arg.begins_with("--first="):
			first = int(arg.trim_prefix("--first="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	SimulationDirector.new().generate_game_world(world, rng)
	var circuit := InternationalCircuit.new()
	world.international_circuit = circuit
	for year in range(first, first + years):
		var started := Time.get_ticks_msec()
		var before := circuit.vnl_members.duplicate()
		var played := circuit.run_year(world, year, InternationalCircuit.quick_play(world, seed_value * 10000 + year), rng)
		print("\n=== %d (%d competitions, %.1f s) ===" % [year, played.size(), (Time.get_ticks_msec() - started) / 1000.0])
		for entry in played:
			var podium: Array = (entry["ranking"] as Array).slice(0, 3)
			var host := " host %s," % entry["host"] if str(entry["host"]) != "" else ""
			print("  %-22s %2d teams,%s %s" % [entry["id"], (entry["entrants"] as Array).size(), host, ", ".join(podium)])
			for week in entry.get("weeks", []):
				var hosts: Array = (week["pools"] as Array).map(func(pool: Dictionary) -> String: return str(pool["host"]))
				print("    week from %s: pools in %s" % [GameDate.iso(int(week["start_day"])), ", ".join(hosts)])
		if not before.is_empty():
			var out := before.filter(func(t: String) -> bool: return not circuit.vnl_members.has(t))
			var into := circuit.vnl_members.filter(func(t: String) -> bool: return not before.has(t))
			print("  VNL: %s out, %s in" % [", ".join(out), ", ".join(into)])
		var top: Array = []
		for team in circuit.ranking.ranked().slice(0, 10):
			top.append("%s %.0f" % [team, circuit.ranking.points_of(team)])
		print("  ranking: " + ", ".join(top))
	quit(0)
