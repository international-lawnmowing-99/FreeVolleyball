extends SceneTree

## Plays domestic seasons and the next year's club competitions (C4) on a generated world
## with the quick model, and prints each continental club competition's and the Club
## World Championship's size, host and podium (club and nation).
##
##   godot --headless -s res://_newhierarchy/tools/world/run_club_competitions.gd -- --years=2
##   godot --headless -s res://_newhierarchy/tools/world/run_club_competitions.gd -- --years=3 --first=2026 --seed=4 --scale=0.1

func _initialize() -> void:
	var years := 2
	var first := 2026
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
	var clubs := {}
	for club in world.clubs:
		clubs[club.id] = club
	world.club_circuit = ClubCircuit.new()
	for year in range(first, first + years):
		var started := Time.get_ticks_msec()
		var domestic := SeasonRunner.new().run(world, SeasonRunner.quick_play(world, seed_value * 10000 + year)).duplicate(true)
		var played := world.club_circuit.run_year(world, year, domestic,
			SeasonRunner.quick_play(world, seed_value * 10000 + year + 5000), rng)
		print("\n=== from season %d/%02d: club competitions of %d/%02d (%.1f s) ===" % [year - 1, year % 100, year, (year + 1) % 100,
			(Time.get_ticks_msec() - started) / 1000.0])
		for entry in played:
			var podium: Array = []
			for club_id in (entry["ranking"] as Array).slice(0, 3):
				var club: ClubData = clubs.get(club_id)
				podium.append("%s (%s)" % [club.name if club != null else club_id, club.nation_id if club != null else "?"])
			var host := " host %s," % entry["host"] if str(entry["host"]) != "" else ""
			print("  %-38s %2d clubs,%s %s" % [entry["name"], (entry["entrants"] as Array).size(), host, ", ".join(podium)])
	quit(0)
