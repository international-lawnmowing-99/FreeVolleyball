extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R2c.1: a kept match carries its recipe (seed, rules, squads at the start, commands, the
## assistant's handover), and playing it again gives back the match log's notes that a save
## leaves out, or says why not when the match comes out differently.

const SLOW_TESTS := ["test_a_kept_career_match_gets_its_notes_back_after_a_save"]
const MatchFixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const SAVE_PATH := "user://match_recipe_test.res"
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _teams(seed_value: int) -> Array[TeamData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var teams: Array[TeamData] = []
	for name in ["Alpha", "Bravo"]:
		var team := TeamData.new()
		team.team_name = name
		team.populate_squad(rng, NAMES, NAMES)
		teams.append(team)
	return teams

## A short match in the background (no notes), with a timeout and a tactic change from a
## human manager who hands over to the assistant at rally 9.
func _kept_match() -> MatchSimulation:
	var teams := _teams(41)
	teams[0].is_human = true
	var sim := MatchSimulation.new(teams[0], teams[1], 42, null, MatchFixtures.short_rules())
	sim.record_detail = false
	while not sim.match_over:
		if sim.rally_number == 3:
			check_eq(sim.submit_command(MatchCommand.timeout("a", "manager")), "", "a timeout")
		if sim.rally_number == 5:
			check_eq(sim.submit_command(MatchCommand.tactic_change("a", "prefer_middle_sets", 1.6, "manager")), "", "a tactic change")
		if sim.rally_number == 8:
			sim.assisted_slots.append("a")
		sim.play_point()
	sim.timeline.recipe = MatchRecipe.of(sim)
	return sim

func _saved(timeline: MatchTimeline) -> MatchTimeline:
	return MatchTimeline.from_dict(bytes_to_var(var_to_bytes(timeline.to_dict())))

func test_a_kept_match_gets_its_notes_back() -> void:
	var sim := _kept_match()
	check_eq(int(sim.assisted_from.get("a", -1)), 9, "the handover is recorded at its rally")
	var kept := _saved(sim.timeline)
	check_false(kept.recipe.is_empty(), "the recipe survives a save")
	check(MatchRecipe.can_add_notes(kept), "a background match has no notes, and can get them")
	var result := MatchRecipe.rebuild(kept)
	check_eq(str(result.get("problem", "")), "", "played again, it is the same match")
	if not result.has("timeline"):
		return
	MatchRecipe.copy_notes(result["timeline"], kept)
	check_false(MatchRecipe.can_add_notes(kept), "and now has its notes")
	var types := {}
	var match_log := MatchLog.new(kept)
	for i in range(kept.events.size()):
		for message in match_log.messages_for(i):
			types[message["type"]] = true
	check(types.has("intention") and types.has("movement"), "the log has its intentions and movement again")

func test_a_different_match_is_refused() -> void:
	var kept := _saved(_kept_match().timeline)
	kept.recipe["seed"] = int(kept.recipe["seed"]) + 1
	var result := MatchRecipe.rebuild(kept)
	check_false(result.has("timeline"), "another seed is another match")
	check(str(result.get("problem", "")).contains("differently"), "and it says so")
	check(MatchRecipe.can_add_notes(kept), "the kept match is left as it was")

func test_squads_come_back_as_they_were() -> void:
	var teams := _teams(43)
	var roots := PlainGraph.decode(bytes_to_var(var_to_bytes(PlainGraph.encode([teams[0], teams[1]]))))
	check_eq(roots.size(), 2, "both teams")
	var copy: TeamData = roots[0]
	check_eq(copy.team_name, "Alpha")
	check_eq(copy.match_players.size(), teams[0].match_players.size(), "the whole squad")
	check(copy.court_players.all(func(athlete: AthleteData) -> bool: return copy.match_players.has(athlete)),
		"a starter is the same player in the squad, not a copy")
	check_eq(copy.match_players[0].spike, teams[0].match_players[0].spike, "with the same ratings")
	check(copy.match_players[0] != teams[0].match_players[0], "but new objects")

func test_answered_decisions_have_no_recipe() -> void:
	var teams := _teams(44)
	var sim := MatchSimulation.new(teams[0], teams[1], 45, null, MatchFixtures.short_rules())
	sim.set_decision_provider("a", ScriptedDecisionProvider.new(["serve_plan"] as Array[String]))
	check(MatchRecipe.of(sim).is_empty(), "answers from outside can't be played again")

func test_a_kept_career_match_gets_its_notes_back_after_a_save() -> void:
	var world := NewCareerScreen.make_world(43, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.start(world, [club.id], 2026, 43)
	var guard := 0
	while not loop.has_match_day() and guard < 50:
		loop.continue_to_next_stop()
		guard += 1
	var key := str(loop.match_day()["key"])
	var sim := loop.begin_match_day()
	if sim == null:
		check(false, "a match day to play")
		return
	var slot := loop.human_slot(sim)
	for i in range(12):
		if i == 4:
			check_eq(loop.submit_match_command(sim, MatchCommand.timeout(slot, "manager").to_dict()), "", "a timeout")
		sim.play_point()
	loop.finish_match_day(sim)
	check_eq(loop.save_to(SAVE_PATH), OK, "saved")
	var loaded := CareerLoop.load_from(SAVE_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	loop.stop_presimulation()
	var kept := loaded.replay(key)
	check_not_null(kept, "the match is kept")
	if kept == null:
		return
	check(MatchRecipe.can_add_notes(kept), "without its notes, with a recipe")
	var result := MatchRecipe.rebuild(kept)
	check_eq(str(result.get("problem", "")), "", "played again from the save, it is the same match")
	loaded.stop_presimulation()

func test_the_log_panel_gets_the_notes_back() -> void:
	var kept := _saved(_kept_match().timeline)
	var panel := MatchLogPanel.new()
	panel.set_timeline(kept)
	check(panel.notes_status.contains("playing the match again"), "it says it is getting the notes")
	panel.finish_rebuild()
	check_eq(panel.notes_status, "", "and has them")
	panel.show_up_to(kept.events.size() - 1)
	panel._redraw_now()
	check(panel.shown_text().contains("intention"), "the choices are in the log")
	var other := _saved(_kept_match().timeline)
	other.recipe["seed"] = 1
	panel.set_timeline(other)
	panel.finish_rebuild()
	check(panel.notes_status.begins_with("no choices or rolls"), "a match that comes out differently says why")
	panel.free()
