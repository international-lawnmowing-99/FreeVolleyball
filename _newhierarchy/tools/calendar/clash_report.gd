extends SceneTree

## Clash report (C3.1): generates a world, plays a domestic season with the quick model, the
## club competitions it qualifies for and the next year's international competitions, then
## prints the clashes CalendarClashes finds between them, by kind, with examples. The same
## season stands in for both the qualifying season and the one the clubs then play in. The
## nations with clubs in the club competitions pause for them (decisions 53 and 57).
##
##   godot --headless -s res://_newhierarchy/tools/calendar/clash_report.gd
##   godot --headless -s res://_newhierarchy/tools/calendar/clash_report.gd -- --year=2027 --scale=0.1 --examples=5

func _initialize() -> void:
	var year := 2026
	var seed_value := 1
	var examples := 3
	var settings := WorldGenerationSettings.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--year="):
			year = int(arg.trim_prefix("--year="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--scale="):
			settings.scale = float(arg.trim_prefix("--scale="))
		elif arg.begins_with("--nations="):
			settings.nation_ids.assign(arg.trim_prefix("--nations=").split(","))
		elif arg.begins_with("--examples="):
			examples = int(arg.trim_prefix("--examples="))
	var world := SimulationWorldState.new()
	world.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	SimulationDirector.new().generate_game_world(world, rng)
	var domestic := SeasonRunner.new().run(world, SeasonRunner.quick_play(world, seed_value * 10000 + year)).duplicate(true)
	world.club_circuit = ClubCircuit.new()
	world.club_circuit.run_year(world, year, domestic, SeasonRunner.quick_play(world, seed_value * 10000 + year + 5000), rng)
	world.international_circuit = InternationalCircuit.new()
	world.international_circuit.run_year(world, year + 1, InternationalCircuit.quick_play(world, seed_value), rng)

	# Decisions 53 and 57: a nation with a club in a club competition pauses its league during
	# it, and its cup too for the Club World Championship.
	var nation_of := {}
	for club in world.clubs:
		nation_of[club.id] = club.nation_id
	var drawn: Array = []
	for competition in ClubCircuit.competitions_in(year):
		var on_year := int(GameDate.to_ymd(int(competition["start_day"]))["year"])
		var played: Dictionary = world.club_circuit.history.get("%d|%s" % [on_year, competition["id"]], {})
		if played.is_empty():
			continue
		var nations: Array = []
		for club_id in played["entrants"]:
			if not nations.has(nation_of.get(club_id, "")):
				nations.append(nation_of.get(club_id, ""))
		drawn.append({"id": competition["id"], "span": CalendarClashes.span_of(competition), "nations": nations})
	var pauses := LiveSeason.new()
	pauses.pause_for(drawn)
	var matches := CalendarClashes.domestic_matches(domestic, year, pauses.paused, pauses.cup_paused)
	var clashes := CalendarClashes.find(matches, CalendarClashes.club_entries(world.club_circuit, year),
		CalendarClashes.international_entries(world.international_circuit, year + 1), CalendarClashes.squad_clubs(world))
	var last_day := 0
	for match in matches:
		last_day = maxi(last_day, int(match["day"]))
	print("Season %d/%02d: %d domestic matches, the last on %s" % [year, (year + 1) % 100, matches.size(),
		GameDate.iso(last_day)])
	for competition in ClubCircuit.competitions_in(year) + InternationalCircuit.competitions_in(year + 1):
		var span := CalendarClashes.span_of(competition)
		print("  %-26s %s – %s" % [competition["id"], _date(span.x), _date(span.y)])
	var counts := CalendarClashes.count_by_kind(clashes)
	print("\n%d clashes: %s" % [clashes.size(), counts])
	for kind in ["same_day", "club_competition", "national_team", "international_overlap"]:
		var shown := 0
		for clash in clashes:
			if clash["kind"] == kind and shown < examples:
				print("  %-22s %s %-10s %s vs %s" % [kind, _date(int(clash["day"])), clash["team"], clash["competition"], clash["other"]])
				shown += 1
	quit(0)

func _date(day: int) -> String:
	return GameDate.iso(day)
