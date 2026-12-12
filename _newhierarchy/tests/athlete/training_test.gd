extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A2 (decision 84): training. Plans and the command that sets them, weekly growth towards
## potential that replaces A1's yearly growth (the default plan stays near A1's curve),
## different plans giving different players, game time, atrophy after a year of neglect and
## its quick recovery, the physical peak drawn from the id, save and load, determinism.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo"]
## A cohort on the default plan stays this close to A1's yearly model, age by age.
const CURVE_OVERALL_TOLERANCE := 1.0
const CURVE_JUMP_TOLERANCE := 0.025

const SERVE_PLAN := {"athletic": 0.1, "serve": 0.4, "reception": 0.1, "set": 0.1, "spike": 0.1, "block": 0.1, "team": 0.1}
const ATHLETIC_PLAN := {"athletic": 0.6, "serve": 0.05, "reception": 0.075, "set": 0.075, "spike": 0.075, "block": 0.075,
	"team": 0.05}
const NO_SERVE_PLAN := {"athletic": 0.3, "serve": 0.0, "reception": 0.125, "set": 0.125, "spike": 0.125, "block": 0.125,
	"team": 0.2}

const SAVE_PATH := "user://training_test_world.res"

var _world: SimulationWorldState
var _loop: CareerLoop

func _career() -> CareerLoop:
	if _loop == null:
		_world = NewCareerScreen.make_world(5, RulesProfile.Gender.MEN, ["VAT"] as Array[String], 0.3)
		_loop = CareerLoop.new()
		_loop.detailed_human_leagues = false
		_loop.hold_match_days = false
		_loop.start(_world, [_human().id], 2026, 5)
	return _loop

func _human() -> ClubData:
	return _world.leagues_by_nation["VAT"][0].clubs[0]

func _ai() -> ClubData:
	return _world.leagues_by_nation["VAT"][0].clubs[1]

func _squad(count: int, age: int, seed_value: int) -> Array[AthleteData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var squad: Array[AthleteData] = []
	for _i in range(count):
		squad.append(AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, age))
	return squad

func _copy(squad: Array[AthleteData]) -> Array[AthleteData]:
	var copies: Array[AthleteData] = []
	for athlete in squad:
		copies.append(athlete.duplicate(true) as AthleteData)
	return copies

func _mean(squad: Array[AthleteData], field: String) -> float:
	var total := 0.0
	for athlete in squad:
		total += float(athlete.get(field)) if field != "overall" else athlete.overall()
	return total / squad.size()

func test_plans_are_checked() -> void:
	check_eq(TrainingModel.validate(TrainingModel.DEFAULT_PLAN), "")
	check_eq(TrainingModel.validate(SERVE_PLAN), "")
	check(TrainingModel.validate({"athletic": 0.5, "serve": 0.4}).contains("add up to 90 %"), "shares must add up to 1")
	check(TrainingModel.validate({"athletic": 1.2, "serve": -0.2}).contains("between 0 and 1"), "no negative share")
	check(TrainingModel.validate({"dancing": 1.0}).contains("no training area"), "unknown area")
	check_eq(TrainingModel.complete({}), TrainingModel.DEFAULT_PLAN)
	check_eq(float(TrainingModel.complete({"athletic": 1.0})["serve"]), 0.0)

func test_command_round_trips_and_refuses() -> void:
	var loop := _career()
	var human := _human()
	var command := TrainingPlanCommand.make(human.id, SERVE_PLAN)
	var data := command.to_dict()
	check_eq(TrainingPlanCommand.from_dict(data).to_dict(), data)
	check_eq(TrainingPlanCommand.from_dict(JSON.parse_string(JSON.stringify(data))).to_dict(), data)
	check_eq(loop.submit(data), "")
	check_eq(human.training_plan, SERVE_PLAN)
	check_eq(str(loop.command_journal.back()["command"]["type"]), "training_plan")
	var player: AthleteData = human.team.match_players[0]
	check_eq(loop.submit(TrainingPlanCommand.make(human.id, ATHLETIC_PLAN, player.athlete_id).to_dict()), "")
	check_eq(Training.plan_for(human, player), TrainingModel.complete(ATHLETIC_PLAN))
	check_eq(Training.plan_for(human, human.team.match_players[1]), TrainingModel.complete(SERVE_PLAN))
	# Refusals, with reasons, change nothing.
	check_eq(loop.submit(TrainingPlanCommand.make(_ai().id, SERVE_PLAN).to_dict()), "you don't manage that club")
	check(loop.submit(TrainingPlanCommand.make(human.id, {"athletic": 0.5}).to_dict()).contains("add up to 50 %"), "bad sum")
	check(loop.submit(TrainingPlanCommand.make(human.id, SERVE_PLAN, _ai().team.match_players[0].athlete_id).to_dict()) \
		.contains("not in the squad"), "not his player")
	check_eq(human.training_plan, SERVE_PLAN)
	# An empty plan goes back to the default (the club's for a player).
	check_eq(loop.submit(TrainingPlanCommand.make(human.id, {}, player.athlete_id).to_dict()), "")
	check(not human.training_overrides.has(player.athlete_id), "override cleared")
	check_eq(loop.submit(TrainingPlanCommand.make(human.id, {}).to_dict()), "")
	check(human.training_plan.is_empty(), "back to the assistant's plan")
	check(Training.describe(human).begins_with("Training (the assistant's plan): athletic 30 %, skills 50 %, team 20 %"),
		Training.describe(human))

func test_different_plans_make_different_players() -> void:
	var first := _squad(14, 19, 3)
	var second := _copy(first)
	for i in range(first.size()):
		Training.train_year(first[i], 19, 11, SERVE_PLAN)
		Training.train_year(second[i], 19, 11, ATHLETIC_PLAN)
	var serve_gap := _mean(first, "serve") - _mean(second, "serve")
	var jump_gap := _mean(second, "vertical_jump") - _mean(first, "vertical_jump")
	check(serve_gap > 0.7, "serving squad serves better after a season: %.2f" % serve_gap)
	check(jump_gap > 0.01, "athletic squad jumps higher after a season: %.3f m" % jump_gap)

func test_default_plan_follows_the_yearly_curve() -> void:
	var yearly := _squad(200, 17, 5)
	var trained := _copy(yearly)
	var yearly_rng := RandomNumberGenerator.new()
	yearly_rng.seed = 9
	var trained_rng := RandomNumberGenerator.new()
	trained_rng.seed = 9
	var worst_overall := 0.0
	var worst_jump := 0.0
	for age in range(17, 33):
		worst_overall = maxf(worst_overall, absf(_mean(trained, "overall") - _mean(yearly, "overall")))
		worst_jump = maxf(worst_jump, absf(_mean(trained, "vertical_jump") - _mean(yearly, "vertical_jump")))
		for i in range(yearly.size()):
			AgeingModel.age_one_year(yearly[i], age, yearly_rng)
			Training.train_year(trained[i], age, 5)
			AgeingModel.age_one_year(trained[i], age, trained_rng, false)
	check(worst_overall < CURVE_OVERALL_TOLERANCE, "overall within %.1f of A1's at every age: %.2f" % [
		CURVE_OVERALL_TOLERANCE, worst_overall])
	check(worst_jump < CURVE_JUMP_TOLERANCE, "jump within %.3f m: %.3f" % [CURVE_JUMP_TOLERANCE, worst_jump])

func test_game_time_counts() -> void:
	var benched := _squad(1, 20, 4)[0]
	var starter := benched.duplicate(true) as AthleteData
	var day := benched.birth_date + roundi(20.3 * 365.25)
	while not Training.is_training_day(day) or Training.sessions_before(day) < 5:
		day += 1
	var rng := RandomNumberGenerator.new()
	for week in range(10):
		rng.seed = week
		TrainingModel.train_week(benched, TrainingModel.DEFAULT_PLAN, 5, 0.0, day + 7 * week, rng)
		rng.seed = week
		TrainingModel.train_week(starter, TrainingModel.DEFAULT_PLAN, 5, 2.0, day + 7 * week, rng)
	check(starter.overall() > benched.overall(), "matches add growth: %.2f > %.2f" % [starter.overall(), benched.overall()])
	check(starter.overall() <= starter.potential + 0.01, "never past potential")

func test_neglect_atrophies_and_training_recovers() -> void:
	var athlete := _squad(1, 28, 6)[0]
	var start := athlete.birth_date + roundi(28.0 * 365.25)
	var serve := athlete.serve
	var reception := athlete.reception
	Training.train_year(athlete, 28, 1, NO_SERVE_PLAN)
	check(athlete.serve > serve * 0.98, "a year of neglect costs nothing yet: %.1f of %.1f" % [athlete.serve, serve])
	Training.train_year(athlete, 29, 1, NO_SERVE_PLAN)
	check(athlete.serve < serve * 0.6 and athlete.serve >= serve * 0.5 - 0.01,
		"a second year decays towards half: %.1f of %.1f" % [athlete.serve, serve])
	check(is_equal_approx(athlete.reception, reception), "trained areas don't atrophy (growth over at 28)")
	var lost := serve - athlete.serve
	# Half a year of training brings most of it back (the decay in reverse).
	var rng := RandomNumberGenerator.new()
	var day := start + roundi(2.0 * 365.25)
	for week in range(26):
		day += 7
		TrainingModel.train_week(athlete, TrainingModel.DEFAULT_PLAN, 5, 0.0, day, rng)
	check(serve - athlete.serve < lost * 0.25, "recovered %.1f of %.1f lost in 26 weeks" % [lost - (serve - athlete.serve), lost])
	check(not athlete.neglected_since.has("serve"), "no longer neglected")

func test_physical_peak_is_drawn_from_the_id() -> void:
	var squad := _squad(40, 20, 8)
	var peaks := {}
	for athlete in squad:
		check_eq(athlete.physical_peak_age, 0.0)
		TrainingModel.ensure(athlete)
		var drawn := athlete.physical_peak_age
		athlete.physical_peak_age = 0.0
		TrainingModel.ensure(athlete)
		check_eq(athlete.physical_peak_age, drawn)
		check(absf(drawn - AgeingModel.PHYSICAL_GROWTH_END) <= TrainingModel.PEAK_MAX_OFFSET, "peak in range")
		peaks[snappedf(drawn, 0.001)] = true
	check(peaks.size() > 30, "peaks differ between athletes")

func test_weeks_are_seeded_and_saved() -> void:
	_career()
	var human := _human()
	human.training_plan = SERVE_PLAN.duplicate()
	human.training_overrides[human.team.match_players[0].athlete_id] = ATHLETIC_PLAN.duplicate()
	var monday := GameDate.from_ymd(2026, 10, 5)
	check(Training.is_training_day(monday), "5 October 2026 is a Monday")
	check(not Training.week_start(_world, monday + 1, 3), "only on Mondays")
	# A few young players with room to grow (VAT's squads are mostly grown).
	for i in range(3):
		var young: AthleteData = human.team.match_players[i]
		young.birth_date = monday - 20 * 365
		young.potential = young.overall() + 10.0
	# Saved to a file and loaded, three independent worlds (restore alone shares the athletes).
	check_eq(WorldSave.save_to(_world, SAVE_PATH), OK)
	var copy := WorldSave.load_from(SAVE_PATH)
	var again := WorldSave.load_from(SAVE_PATH)
	var other := WorldSave.load_from(SAVE_PATH)
	for weeks in range(3):
		Training.week_start(copy, monday + 7 * weeks, 3)
		Training.week_start(again, monday + 7 * weeks, 3)
		Training.week_start(other, monday + 7 * weeks, 4)
	var same := true
	var differs := false
	for i in range(copy.players.size()):
		same = same and copy.players[i].serve == again.players[i].serve and copy.players[i].vertical_jump == again.players[i].vertical_jump
		differs = differs or copy.players[i].serve != other.players[i].serve
	check(same, "the same seed trains the same")
	check(differs, "another seed trains differently")
	# Plans, overrides and each athlete's training state survive a save.
	check_eq(WorldSave.save_to(copy, SAVE_PATH), OK)
	var loaded := WorldSave.load_from(SAVE_PATH)
	DirAccess.remove_absolute(SAVE_PATH)
	var loaded_club: ClubData = loaded.leagues_by_nation["VAT"][0].clubs[0]
	check_eq(loaded_club.training_plan, SERVE_PLAN)
	check_eq(loaded_club.training_overrides.size(), 1)
	var before: AthleteData = copy.players[0]
	var after: AthleteData = loaded.players[0]
	check(before.physical_peak_age > 0.0, "peak drawn")
	check_eq(after.physical_peak_age, before.physical_peak_age)
	check_eq(after.growth_ceilings, before.growth_ceilings)
	check_eq(after.serve, before.serve)
	# And go on the same after the load.
	Training.week_start(copy, monday + 21, 3)
	Training.week_start(loaded, monday + 21, 3)
	check_eq(loaded.players[0].serve, copy.players[0].serve)
