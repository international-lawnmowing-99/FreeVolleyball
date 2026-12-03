extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## The libero beyond the middle (FIVB 19.1–19.3): any back-row player may be replaced, two
## liberos can share the job (one receiving, one serving, by libero exchange), a team may
## name two from twelve, competitions may let a libero serve, and the pacing and
## front-row rules hold throughout.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_the_libero_can_replace_any_role() -> void:
	var plan := LiberoPlan.standard(RoleTemplates.OUTSIDE_ID)
	var sim := _sim(91, 12, plan)
	var replaced_roles := {}
	_each_rally(sim, 60, func(data: TeamMatchData, _serving: bool) -> void:
		if data.team_slot == "a" and data.libero_on_court != null:
			replaced_roles[_replaced_role(data)] = true)
	check_eq(replaced_roles.keys(), [RoleTemplates.OUTSIDE_ID], "only outsides are replaced")

func test_targets_by_passing_slot_and_any() -> void:
	var sim := _sim(92)
	var data := sim.team_a_match_data
	var back_row: Array[AthleteData] = []
	for i in [0, 4, 5]:
		back_row.append(data.court_players[i])
	data.libero_plan = LiberoPlan.standard(LiberoPlan.WEAKEST_PASSER)
	var target := LiberoReplacement.replacement_target(data, false)
	check(back_row.has(target), "a back-row player")
	for athlete in back_row:
		if not LiberoReplacement._is_setter(data, athlete):
			check(float(target.reception) <= float(athlete.reception), "the weakest passer")
	check(not LiberoReplacement._is_setter(data, target), "never the setter")
	data.libero_plan = LiberoPlan.standard("slot:%d" % RoleResolver.slot_for(data, data.court_players[4]))
	check_eq(LiberoReplacement.replacement_target(data, false), data.court_players[4], "by system slot")
	data.libero_plan = LiberoPlan.standard(LiberoPlan.ANY)
	check(back_row.has(LiberoReplacement.replacement_target(data, false)), "any back-row player")
	check(LiberoReplacement.replacement_target(data, true) != data.court_players[0], "not the next server")

func test_two_liberos_split_reception_and_defence() -> void:
	var sim := _sim(93, 14)
	var data := sim.team_a_match_data
	check_eq(data.liberos.size(), 2, "two liberos with fourteen")
	check(float(data.liberos[0].reception) >= float(data.liberos[1].reception), "the passer first")
	var matched := {"receiving": 0, "serving": 0, "other": 0}
	_each_rally(sim, 120, func(team: TeamMatchData, serving: bool) -> void:
		if team.team_slot != "a" or team.libero_on_court == null:
			return
		var expected: AthleteData = team.liberos[1] if serving else team.liberos[0]
		if team.libero_on_court == expected:
			matched["serving" if serving else "receiving"] += 1
		else:
			matched["other"] += 1)
	check(matched["receiving"] > 10 and matched["serving"] > 10, "each libero plays their situation: %s" % str(matched))
	check(matched["other"] < (matched["receiving"] + matched["serving"]) / 3, "mostly the right one (pacing can delay a swap)")
	var exchanges := 0
	for event in sim.match_events():
		if event.get("type") == LiberoReplacement.EVENT_TYPE and event.get("direction") == "exchange":
			exchanges += 1
	check(exchanges > 0, "libero exchanges happen")

func test_a_completed_rally_between_replacements() -> void:
	var sim := _sim(94, 14)
	var data := sim.team_a_match_data
	while LiberoReplacement.replacement_target(data, false) == null:
		data.rotate_on_sideout()
	check_eq(LiberoReplacement.before_rally(data, false, 20).size(), 1, "the passer comes on")
	check_eq(LiberoReplacement.before_rally(data, true, 20).size(), 0, "no exchange before a rally is played")
	var exchange := LiberoReplacement.before_rally(data, true, 21)
	check_eq(exchange.size(), 1, "after a rally, the defender comes on for serving")
	if not exchange.is_empty():
		check_eq(exchange[0]["direction"], "exchange", "a libero exchange")
		check_eq(data.libero_on_court, data.liberos[1], "the defender is on")

func test_a_libero_may_serve_where_the_rules_allow_it() -> void:
	var rules := RulesProfile.new()
	rules.libero_may_serve = true
	var sim := MatchSimulation.new(_team("Alpha", 95), _team("Bravo", 195), 95, null, rules)
	sim.record_detail = false
	var served := 0
	for _i in range(90):
		if sim.match_over:
			break
		sim._prepare_pending_rally()
		var ctx: RallyState = sim.pending_rally_result["rally_result"]
		if ctx.serving_team_match_data.is_libero(ctx.server):
			served += 1
		sim._commit_pending_rally()
	check(served > 0, "a libero served (%d)" % served)
	var fivb := _sim(95)
	for _i in range(40):
		if fivb.match_over:
			break
		fivb._prepare_pending_rally()
		var ctx: RallyState = fivb.pending_rally_result["rally_result"]
		check(not ctx.serving_team_match_data.is_libero(ctx.server), "never under FIVB rules")
		fivb._commit_pending_rally()

func test_a_team_may_name_two_liberos_from_twelve() -> void:
	var team := _team("Alpha", 96)
	team.team_strategy.libero_count_preference = 2
	var sim := MatchSimulation.new(team, _team("Bravo", 196), 96)
	sim.record_detail = false
	check_eq(sim.team_a_match_data.liberos.size(), 2, "two liberos from twelve when the team wants them")
	check_eq(sim.team_b_match_data.liberos.size(), 1, "one by default")

func test_never_in_the_front_row_whatever_the_plan() -> void:
	for plan in [LiberoPlan.for_weakest_passer(), LiberoPlan.standard(LiberoPlan.ANY), LiberoPlan.dual(RoleTemplates.OPPOSITE_ID)]:
		var sim := _sim(97, 14, plan)
		_each_rally(sim, 50, func(data: TeamMatchData, serving: bool) -> void:
			if data.libero_on_court == null:
				return
			var position: int = data.court_players.find(data.libero_on_court) + 1
			check(not CourtCoordinateSystem.is_front_court(position), "back row only")
			check(not (serving and position == 1), "never serving under FIVB rules"))


## Calls `check` for both teams before every rally, then plays it.
func _each_rally(sim: MatchSimulation, rallies: int, look: Callable) -> void:
	for _i in range(rallies):
		if sim.match_over:
			return
		sim._prepare_pending_rally()
		var ctx: RallyState = sim.pending_rally_result["rally_result"]
		look.call(ctx.serving_team_match_data, true)
		look.call(ctx.receiving_team_match_data, false)
		sim._commit_pending_rally()

func _replaced_role(data: TeamMatchData) -> String:
	return RoleResolver.system_for(data).role_for_slot(data.libero_replaced_slot).id

func _sim(seed_value: int, squad: int = 12, plan: LiberoPlan = null) -> MatchSimulation:
	var a := _team("Alpha", seed_value, squad)
	var b := _team("Bravo", seed_value + 100, squad)
	if plan != null:
		a.team_strategy.libero_plan = plan
	var rules := RulesProfile.fivb_senior_event(RulesProfile.Gender.MEN) if squad > 12 else RulesProfile.new()
	var background_sim := MatchSimulation.new(a, b, seed_value, null, rules)
	background_sim.record_detail = false
	return background_sim

func _team(team_name: String, seed_value: int, count: int = 12) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES, count)
	return team

func test_libero_styles() -> void:
	check_eq(LiberoPlan.for_style(LiberoPlan.STYLE_AUTO, 2).serving_libero, 1, "auto with two: split")
	check_eq(LiberoPlan.for_style(LiberoPlan.STYLE_SINGLE, 2).serving_libero, 0, "single: the first only")
	check_eq(LiberoPlan.for_style(LiberoPlan.STYLE_WEAKEST_PASSER, 1).receiving_replaces, [LiberoPlan.WEAKEST_PASSER] as Array[String], "weakest passer when receiving")
	var team := _team("Alpha", 98)
	team.team_strategy.libero_style = LiberoPlan.STYLE_WEAKEST_PASSER
	var sim := MatchSimulation.new(team, _team("Bravo", 198), 98)
	sim.record_detail = false
	check_eq(sim.team_a_match_data.libero_plan.receiving_replaces, [LiberoPlan.WEAKEST_PASSER] as Array[String], "the team's style picks the plan")
	check_eq(sim.team_b_match_data.libero_plan.receiving_replaces, [RoleTemplates.MIDDLE_ID] as Array[String], "auto: the middle")
