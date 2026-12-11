extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E5 (decisions 65 and 76): season goals set from several criteria that clubs weigh
## differently, maybe conditional, and judging the manager.

var _world: SimulationWorldState
var _league: LeagueData

func before_each() -> void:
	if _world == null:
		_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
		_league = _world.leagues_by_nation["ITA"][0]

## Reputation in the same order as squad strength, so with no last season and neutral
## managers every criterion agrees and the goal is E6's old target.
func _agreeing_league() -> Array:
	var ranked: Array = _league.clubs.duplicate()
	ranked.sort_custom(func(a: ClubData, b: ClubData) -> bool: return Board.strength(a.team) > Board.strength(b.team))
	for index in range(ranked.size()):
		(ranked[index] as ClubData).reputation = 1.0 - float(index) * 0.01
	return ranked

## A club in the league whose weights satisfy `wanted`, for seed `seed_value`.
func _club_where(seed_value: int, wanted: Callable) -> ClubData:
	for club in _league.clubs:
		if wanted.call(SeasonGoals.weights_for(club.id, seed_value)):
			return club
	return null

func test_when_every_criterion_agrees_the_strongest_must_win_and_the_weakest_stay_up() -> void:
	var ranked := _agreeing_league()
	var goals := SeasonGoals.goals_for(_league, 2, {}, {}, 5)
	var best: Dictionary = goals[(ranked[0] as ClubData).id]
	var worst: Dictionary = goals[(ranked.back() as ClubData).id]
	check_eq(int(best["target"]), 1, "the strongest squad is expected to win")
	check_eq(best["text"], "Win the league", "and told so")
	check_eq(int(worst["target"]), _league.clubs.size() - 2, "the weakest is asked only to stay up")
	check_eq(worst["text"], "Avoid relegation", "and told so")
	check_false((best["criteria"] as Dictionary).has("last_season"), "no last season in a career's first")
	check_eq(int(goals[(ranked[4] as ClubData).id]["target"]), 6, "one place of slack below the top two")

func test_clubs_weigh_the_criteria_differently_and_repeatably() -> void:
	var first := SeasonGoals.weights_for(_league.clubs[0].id, 5)
	var second := SeasonGoals.weights_for(_league.clubs[1].id, 5)
	check(first != second, "two clubs weigh the criteria differently")
	check_eq(SeasonGoals.weights_for(_league.clubs[0].id, 5), first, "the same club and seed weigh them the same")
	check(SeasonGoals.weights_for(_league.clubs[0].id, 6) != first, "another career weighs them anew")
	for club in _league.clubs:
		var weights := SeasonGoals.weights_for(club.id, 5)
		check(float(weights["squad"]) >= SeasonGoals.SQUAD_WEIGHT.x, "every club looks at its squad")

func test_an_ambitious_manager_is_asked_for_more() -> void:
	_agreeing_league()
	var club := _club_where(5, func(w: Dictionary) -> bool: return float(w["ambition"]) > 0.6)
	check(club != null, "a club that listens to its manager")
	var neutral := SeasonGoals.goals_for(_league, 2, {}, {}, 5)
	var keen := SeasonGoals.goals_for(_league, 2, {}, {club.id: 1.0}, 5)
	var humble := SeasonGoals.goals_for(_league, 2, {}, {club.id: 0.0}, 5)
	check(float(keen[club.id]["expected"]) < float(neutral[club.id]["expected"]) - 1.0, "ambition promises a better finish")
	check(float(humble[club.id]["expected"]) > float(neutral[club.id]["expected"]) + 1.0, "modesty a worse one")
	check(int(keen[club.id]["target"]) <= int(humble[club.id]["target"]), "and the targets follow")

func test_last_season_moves_the_goal() -> void:
	_agreeing_league()
	var club := _club_where(5, func(w: Dictionary) -> bool: return float(w["last_season"]) > 0.4)
	var size := _league.clubs.size()
	var won := SeasonGoals.goals_for(_league, 2, {club.id: [_league.tier, 1, size]}, {}, 5)
	var last := SeasonGoals.goals_for(_league, 2, {club.id: [_league.tier, size, size]}, {}, 5)
	check(float(won[club.id]["expected"]) < float(last[club.id]["expected"]), "last season's champions are expected higher")
	check_eq(int(won[club.id]["criteria"]["last_season"]), 1, "the criterion is last season's place")
	var promoted := SeasonGoals.goals_for(_league, 2, {club.id: [_league.tier + 1, 1, size]}, {}, 5)
	check_eq(int(promoted[club.id]["criteria"]["last_season"]), size - 2, "a promoted club's form says stay up")
	var relegated := SeasonGoals.goals_for(_league, 2, {club.id: [_league.tier - 1, size, size]}, {}, 5, 2)
	check_eq(int(relegated[club.id]["criteria"]["last_season"]), 2, "a relegated club's says go back up")

func test_a_club_that_weighs_last_season_most_may_ask_for_progress_instead() -> void:
	var ranked := _agreeing_league()
	# Several seeds, so some club weighs last season most.
	var found := false
	var size := _league.clubs.size()
	for seed_value in range(1, 40):
		var club := _club_where(seed_value, func(w: Dictionary) -> bool:
			return float(w["last_season"]) > float(w["squad"]) and float(w["last_season"]) > float(w["reputation"]))
		if club == null or ranked.find(club) > 3:
			continue
		# A strong squad that finished poorly last season.
		var goals := SeasonGoals.goals_for(_league, 2, {club.id: [_league.tier, size - 2, size]}, {}, seed_value)
		var goal: Dictionary = goals[club.id]
		if (goal["alternatives"] as Array).size() < 2:
			continue
		found = true
		check(str(goal["text"]).contains("or improve on last season's %s" % Board.ordinal(size - 2)), "the goal says so")
		check_eq(int(goal["target"]), size - 3, "the looser alternative is the target")
		check(SeasonGoals.met(goal, size - 3), "improving by a place meets it")
		check_false(SeasonGoals.met(goal, size - 2), "finishing where they did doesn't")
		check(bool(Board.judge(0.6, goal, [_league.tier, size - 3, size], "", 1.0)["met"]), "the board judges it met")
		check_false(bool(Board.judge(0.6, goal, [_league.tier, size - 1, size], "", 1.0)["met"]), "or missed")
		break
	check(found, "some club states a conditional goal")

func test_old_goals_without_alternatives_are_judged_by_their_target() -> void:
	var old := {"target": 4, "size": 12, "text": "Finish in the top 4"}
	check(SeasonGoals.met(old, 4), "4th meets a top-4 target")
	check_false(SeasonGoals.met(old, 5), "5th doesn't")
	check(bool(Board.judge(0.6, old, [1, 3, 12], "", 1.0)["met"]), "judged as met")

func test_the_career_sets_goals_and_ambition_is_hidden_and_saved() -> void:
	var club: ClubData = _league.clubs[1]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(_world, [club.id], 2026, 77)
	check_eq(loop.expectations.size(), _world.clubs.size(), "every club has a goal")
	var goal: Dictionary = loop.expectations[club.id]
	check((goal["criteria"] as Dictionary).has("squad") and (goal["criteria"] as Dictionary).has("reputation"), "set from its criteria")
	check(loop.inbox.any(func(n: Dictionary) -> bool: return n["kind"] == "board" and str(n["text"]).contains("goal")),
		"the goal is in the news")
	var manager := loop._manager_for(_league.clubs[2].id)
	check(ManagerData.HIDDEN_FIELDS.has("ambition"), "ambition is marked hidden")
	manager.ambition = 0.83
	check(is_equal_approx(ManagerData.from_dict(manager.to_dict()).ambition, 0.83), "ambition saves")
	var old := manager.to_dict()
	old.erase("ambition")
	check_eq(ManagerData.from_dict(old).ambition, 0.5, "an old save's manager is neutral")
	var copy := CareerLoop.from_dict(_world, loop.to_dict())
	check_eq(copy.expectations[club.id]["text"], goal["text"], "the goal saves")
