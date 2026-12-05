extends SceneTree

## E5 (decision 59): whether managers' preferences show in their squads. Generates a world,
## makes every club's manager fully youth-minded or fully star-minded (alternately down the
## reputation order, so both groups start as strong), then plays the year ends a career
## plays (accounts and contracts, AI transfers, the athletes' year, contracts for the new
## and emergency signings; no matches, so no prize money) and prints each group's squads
## each year: mean age, the starting six's and the best seven's mean overall, the mean growth room
## (potential − overall) and the share of starters aged 23 or under.
##
##   godot --headless -s res://_newhierarchy/tools/world/manager_preferences.gd -- --years=5
##   godot --headless -s res://_newhierarchy/tools/world/manager_preferences.gd -- --years=5 --scale=0.3 --nations=ITA,BRA,POL,TUR,JPN

func _initialize() -> void:
	var years := 4
	var seed_value := 3
	var settings := WorldGenerationSettings.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--years="):
			years = int(arg.trim_prefix("--years="))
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
	var groups := split_by_preference(world)
	print("%d clubs youth-minded, %d star-minded" % [(groups["youth"] as Array).size(), (groups["stars"] as Array).size()])
	print(report(world, groups, 2026))
	var youth_ids := {}
	for club in groups["youth"]:
		youth_ids[club.id] = true
	for year in range(2026, 2026 + years):
		var bought := play_year_end(world, year, rng)
		var by_youth := bought.filter(func(t: Dictionary) -> bool: return youth_ids.has((t["to"] as ClubData).id)).size()
		print("  %d transfers: %d by youth-minded clubs, %d by star-minded" % [bought.size(), by_youth, bought.size() - by_youth])
		print(report(world, groups, year + 1))
	quit(0)

## Makes every club's manager fully youth-minded or star-minded, alternately by reputation,
## and applies them; returns {"youth": [ClubData], "stars": [ClubData]}.
static func split_by_preference(world: SimulationWorldState) -> Dictionary:
	var managers := Economy.manager_index(world)
	var groups := {"youth": [], "stars": []}
	var clubs := world.clubs.duplicate()
	# Alternately down the reputation order, so both groups start as strong.
	clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	for index in range(clubs.size()):
		var club: ClubData = clubs[index]
		var manager: ManagerData = managers.get(club.id)
		if manager == null:
			continue
		var youth := index % 2 == 0
		manager.youth_vs_stars = 0.0 if youth else 1.0
		manager.apply_to(club.team)
		club.team.select_starting_lineup()
		groups["youth" if youth else "stars"].append(club)
	return groups

## The career's year end without its matches (CareerLoop._on_season_end's order).
static func play_year_end(world: SimulationWorldState, year: int, rng: RandomNumberGenerator) -> Array:
	Economy.season_end(world, year, {}, [], rng)
	var bought := Economy.ai_transfers(world, year + 1, [], rng)
	AthleteLifecycle.run_year(world, year + 1, rng, [])
	Economy.ensure_contracts(world, year + 1, rng)
	Economy.emergency_signings(world, [], year + 1, rng)
	return bought

## Each group's squads on 1 July of `year`: {"age", "best_seven", "growth", "young_starters"}.
static func measure(clubs: Array, year: int) -> Dictionary:
	var day := GameDate.from_ymd(year, 7, 1)
	var ages := 0.0
	var players := 0
	var best := 0.0
	var growth := 0.0
	var starters := 0
	var young := 0
	var six := 0.0
	for club: ClubData in clubs:
		var squad: Array = club.team.match_players.duplicate()
		squad.sort_custom(func(a: AthleteData, b: AthleteData) -> bool: return a.overall() > b.overall())
		var top := squad.slice(0, 7)
		for athlete: AthleteData in top:
			best += athlete.overall() / float(maxi(top.size(), 1)) / float(clubs.size())
		for athlete: AthleteData in squad:
			ages += athlete.age_on(day)
			growth += maxf(athlete.potential - athlete.overall(), 0.0)
			players += 1
		for athlete: AthleteData in club.team.court_players:
			six += athlete.overall()
			starters += 1
			if athlete.age_on(day) <= Economy.YOUTH_AGE:
				young += 1
	return {"age": ages / maxf(players, 1.0), "best_seven": best, "growth": growth / maxf(players, 1.0),
		"young_starters": float(young) / maxf(starters, 1.0), "six": six / maxf(starters, 1.0)}

static func report(world: SimulationWorldState, groups: Dictionary, year: int) -> String:
	var lines: PackedStringArray = []
	for name in ["youth", "stars"]:
		var m := measure(groups[name], year)
		lines.append("%d %-6s age %.1f  starting six %.1f  best seven %.1f  growth room %.1f  starters 23 or under %.0f %%" % [year, name,
			m["age"], m["six"], m["best_seven"], m["growth"], 100.0 * float(m["young_starters"])])
	return "\n".join(lines)
