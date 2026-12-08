extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E6, first version: the board's target, its verdict, sacking and the job market.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_sacked_manager_must_take_a_new_job"]

var _world: SimulationWorldState
var _loop: CareerLoop
var _club: ClubData

func before_each() -> void:
	_world = NewCareerScreen.make_world(77, RulesProfile.Gender.MEN, ["ITA", "VAT"] as Array[String], 0.3)
	_club = _world.leagues_by_nation["ITA"][0].clubs[1]
	_loop = CareerLoop.new()
	_loop.detailed_human_leagues = false
	_loop.start(_world, [_club.id], 2026, 77)

func test_the_strongest_squad_must_win_and_the_weakest_stay_up() -> void:
	var league: LeagueData = _world.leagues_by_nation["ITA"][0]
	var targets := Board.expectations_for(league, 2)
	var ranked: Array = league.clubs.duplicate()
	ranked.sort_custom(func(a: ClubData, b: ClubData) -> bool: return Board.strength(a.team) > Board.strength(b.team))
	var best: Dictionary = targets[(ranked[0] as ClubData).id]
	var worst: Dictionary = targets[(ranked.back() as ClubData).id]
	check_eq(int(best["target"]), 1, "the strongest squad is expected to win")
	check_eq(best["text"], "Win the league", "and told so")
	check_eq(int(worst["target"]), league.clubs.size() - 2, "the weakest is asked only to stay up")
	check_eq(worst["text"], "Avoid relegation", "and told so")
	check(_loop.inbox.any(func(n: Dictionary) -> bool: return n["kind"] == "board"), "the target is in the news")

func test_the_board_judges_against_the_target() -> void:
	var target := {"target": 4, "size": 12}
	var beat := Board.judge(0.6, target, [1, 2, 12], "", 1000.0)
	var missed := Board.judge(0.6, target, [1, 10, 12], "", 1000.0)
	check(float(beat["confidence"]) > 0.6, "beating the target raises confidence")
	check(float(missed["confidence"]) < 0.6 and not bool(missed["sacked"]), "missing it lowers confidence, once is not fatal")
	check(bool(Board.judge(0.6, target, [1, 12, 12], "relegated", -1.0)["sacked"]), "relegated, last and in debt: sacked")
	check(float(Board.judge(0.6, target, [2, 1, 12], "promoted", 1.0)["confidence"]) > 0.8, "promotion pleases the board")
	check_eq(Board.ordinal(1), "1st")
	check_eq(Board.ordinal(12), "12th")
	check_eq(Board.ordinal(23), "23rd")

func test_a_sacked_manager_must_take_a_new_job() -> void:
	var manager := _loop.human_manager()
	check(manager != null and manager.current_team() == _club.id, "the human manages the club")
	_loop.board_confidence[_club.id] = 0.0
	var year := _loop.season_year
	while _loop.season_year == year:
		_loop.continue_to_next_stop()
	check(_loop.human_clubs.is_empty(), "sacked")
	check(_loop.inbox.any(func(n: Dictionary) -> bool: return n["kind"] == "sacked"), "and told so")
	check(_loop.job_offers_required and not _loop.job_offers.is_empty(), "with offers to choose from")
	check_false(_loop.job_offers.has(_club.id), "not from the club that sacked them")
	var old_manager := _loop._manager_for(_club.id)
	check(old_manager != null and not old_manager.is_human, "the old club has a new AI manager")
	check_false(_club.team.is_human, "the old club is no longer human")
	var today := _loop.calendar.today
	_loop.continue_to_next_stop()
	check_eq(_loop.calendar.today, today, "the world waits for the choice")
	check(_loop.submit({"type": "take_job", "club": _club.id}) != "", "can't take a job not offered")
	var offer := str(_loop.job_offers[0])
	check_eq(_loop.submit({"type": "take_job", "club": offer}), "", "takes an offer")
	check_eq(_loop.human_clubs, [offer], "the new club is the manager's")
	check_eq(str(_world.manager_of[offer]), manager.id, "the world knows it")
	check_eq(manager.current_team(), offer, "and so does the manager's history")
	check(_loop._club(offer).team.is_human, "the new club is human")
	check_eq(_loop.season.human_clubs, [offer], "the season holds the new club's matches")
	check_false(_loop.job_offers_required, "nothing left to choose")
	for i in range(8):
		_loop.continue_to_next_stop()
		if _loop.has_match_day():
			break
	var waiting := _loop.match_day()
	check(not waiting.is_empty() and (waiting["home"] == offer or waiting["away"] == offer), "the new club's match day comes")

## An AI manager out of work is hired again by a club that fits, before anyone new is made.
func test_out_of_work_managers_are_rehired() -> void:
	var clubs: Array = _world.leagues_by_nation["ITA"][0].clubs
	var first: ClubData = clubs[2]
	var second: ClubData = clubs[3]
	var day := _loop.current_day()
	var sacked := _loop._manager_for(first.id)
	var count := _world.managers.size()
	var replacement := CareerBoard.hire_ai_manager(_loop, first, _loop.season_year, day)
	check(replacement != sacked and sacked.current_team() == "", "the sacked manager is out of work")
	check_eq(_world.managers.size(), count + 1, "nobody fit on the day of the sacking, so a new manager")
	# The next day another club looks for a manager of about the same standing.
	second.reputation = (sacked.reputation - 0.1) / 0.8
	var hired := CareerBoard.hire_ai_manager(_loop, second, _loop.season_year, day + 1)
	check(hired == sacked, "the out-of-work manager is hired again")
	check_eq(sacked.current_team(), second.id, "at the new club")
	check_eq(str(_world.manager_of[second.id]), sacked.id, "the world knows it")
	check_eq(_world.managers.size(), count + 1, "no new manager made")
	# Never back at the club that let them go.
	var again := CareerBoard.hire_ai_manager(_loop, second, _loop.season_year, day + 2)
	check(again != sacked, "a club doesn't rehire the manager it just let go")
	second.reputation = -1.0
	var count_before := _world.managers.size()
	CareerBoard.hire_ai_manager(_loop, second, _loop.season_year + 1, day + 3)
	check_eq(_world.managers.size(), count_before + 1, "a club far from anyone's standing makes a new one")

func test_the_board_state_is_saved() -> void:
	_loop.board_confidence[_club.id] = 0.42
	_loop.job_offers = ["x"]
	var copy := CareerLoop.from_dict(_world, _loop.to_dict())
	check(is_equal_approx(float(copy.board_confidence[_club.id]), 0.42), "confidence")
	check_eq(copy.job_offers, ["x"], "offers")
	check_eq(copy.human_manager_id, _loop.human_manager_id, "who the human is")
	check_eq(copy.expectations.size(), _loop.expectations.size(), "targets")
