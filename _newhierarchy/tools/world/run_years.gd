extends SceneTree

## Generates a world and plays N athlete year ends (A4: ageing, retirement, intake, squad
## refill, national teams), printing the population, its age pyramid and mean strength
## each year. No matches are played.
##
##   godot --headless -s res://_newhierarchy/tools/world/run_years.gd -- --years=20 --scale=0.3 --nations=BRA,ITA,USA
##   godot --headless -s res://_newhierarchy/tools/world/run_years.gd -- --years=20       # the full world (slow)

const BANDS: Array[int] = [17, 21, 25, 29, 33]

func _initialize() -> void:
	var settings := WorldGenerationSettings.new()
	var seed_value := 1
	var years := 20
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--years="):
			years = int(arg.trim_prefix("--years="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
	var world := SimulationWorldState.new()
	world.nations = NationCatalogue.load_default()
	world.generation_settings = settings
	var started := Time.get_ticks_msec()
	WorldGenerator.new().generate(world, settings, seed_value)
	print("generated %d athletes in %d ms" % [world.players.size(), Time.get_ticks_msec() - started])
	print("year  players  retired  entered  free   mean age  17-20  21-24  25-28  29-32  33+   overall  top14")
	_report(world, AthleteGenerator.REFERENCE_YEAR, {})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	started = Time.get_ticks_msec()
	for year in range(AthleteGenerator.REFERENCE_YEAR + 1, AthleteGenerator.REFERENCE_YEAR + 1 + years):
		_report(world, year, AthleteLifecycle.run_year(world, year, rng))
	print("%d years in %d ms" % [years, Time.get_ticks_msec() - started])
	quit(0)

func _report(world: SimulationWorldState, year: int, summary: Dictionary) -> void:
	var day := GameDate.from_ymd(year, 12, 31)
	var counts := [0, 0, 0, 0, 0]
	var age_total := 0
	var overall_total := 0.0
	for athlete in world.players:
		var age := athlete.age_on(day)
		age_total += age
		overall_total += athlete.overall()
		var band := 0
		for i in range(BANDS.size()):
			if age >= BANDS[i]:
				band = i
		counts[band] += 1
	var n := maxf(world.players.size(), 1)
	var top := 0.0
	for team in world.national_teams:
		var squad_total := 0.0
		for athlete in team.match_players:
			squad_total += athlete.overall()
		top += squad_total / maxf(team.match_players.size(), 1)
	top /= maxf(world.national_teams.size(), 1)
	print("%4d  %7d  %7d  %7d  %5d  %8.1f  %4.0f%%  %4.0f%%  %4.0f%%  %4.0f%%  %4.0f%%  %7.1f  %5.1f" % [
		year, world.players.size(), int(summary.get("retired", 0)), int(summary.get("entered", 0)),
		world.free_agent_players.size(), age_total / n,
		100.0 * counts[0] / n, 100.0 * counts[1] / n, 100.0 * counts[2] / n, 100.0 * counts[3] / n, 100.0 * counts[4] / n,
		overall_total / n, top])
