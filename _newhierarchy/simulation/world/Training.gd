class_name Training
extends RefCounted

## Training in a world, week by week (A2, decision 84; the model is TrainingModel's).
## Every Monday each club's squad trains the week just gone on its plan: the club's
## (`ClubData.training_plan`, the assistant's default until the manager sets one with
## TrainingPlanCommand), or a player's own override (`ClubData.training_overrides`). It runs
## by itself: there is no training scene. The week's sessions are the club session days
## (Injuries.is_session_day: Monday to Friday outside the June–July break), and the matches
## he played that week count as game time. Injured players don't train that week (nor does
## their neglect count). National teams don't train long-term: only clubs have plans. Free
## agents keep themselves going on the default plan (a first guess).
##
## Each athlete's week has its own stream, seeded by (career seed, athlete, day) through
## InjuryModel.roll_seed with TRAINING_STREAM mixed in, so no match's, session's or the
## career's rolls move with it.

const TRAINING_STREAM := 0x7A2A1B

static func is_training_day(day: int) -> bool:
	return GameDate.weekday(day) == 0

## Club session days in the week before `day`.
static func sessions_before(day: int) -> int:
	var sessions := 0
	for offset in range(1, 8):
		if Injuries.is_session_day(day - offset):
			sessions += 1
	return sessions

## The plan `athlete` trains on at `club` (complete: every area).
static func plan_for(club: ClubData, athlete: AthleteData) -> Dictionary:
	if club != null:
		if club.training_overrides.has(athlete.athlete_id):
			return TrainingModel.complete(club.training_overrides[athlete.athlete_id])
		return TrainingModel.complete(club.training_plan)
	return TrainingModel.DEFAULT_PLAN

## On a Monday, trains every club player and free agent for the week before. Returns
## whether it did (the ratings changed, so matches played ahead are stale).
static func week_start(world: SimulationWorldState, day: int, world_seed: int) -> bool:
	if not is_training_day(day):
		return false
	var sessions := sessions_before(day)
	var rng := RandomNumberGenerator.new()
	for club in world.clubs:
		if club.team == null:
			continue
		for athlete in club.team.match_players:
			_train(athlete, plan_for(club, athlete), sessions, day, world_seed, rng)
	for athlete in world.free_agent_players:
		_train(athlete, TrainingModel.DEFAULT_PLAN, sessions, day, world_seed, rng)
	return true

static func _train(athlete: AthleteData, plan: Dictionary, sessions: int, day: int, world_seed: int,
		rng: RandomNumberGenerator) -> void:
	var games := athlete.games_this_week
	athlete.games_this_week = 0
	if Injuries.is_injured(athlete):
		return
	rng.seed = InjuryModel.roll_seed(world_seed ^ TRAINING_STREAM, athlete.athlete_id.hash(), day)
	TrainingModel.train_week(athlete, plan, sessions, float(games), day, rng)

## A year of weekly training from the athlete's `age`th birthday on the default plan, with
## the expected game time in weeks with sessions, outside any world (each week seeded as
## week_start seeds it). For tools and tests that compare cohorts (tools/athlete/ageing_curves.gd).
static func train_year(athlete: AthleteData, age: int, world_seed: int, plan: Dictionary = TrainingModel.DEFAULT_PLAN) -> void:
	var start := athlete.birth_date + roundi(age * 365.25)
	var rng := RandomNumberGenerator.new()
	for week in range(1, 53):
		var day := start + 7 * week
		var sessions := sessions_before(day)
		var games := TrainingModel.EXPECTED_MATCHES_PER_WEEK if sessions > 0 else 0.0
		rng.seed = InjuryModel.roll_seed(world_seed ^ TRAINING_STREAM, athlete.athlete_id.hash(), day)
		TrainingModel.train_week(athlete, plan, sessions, games, day, rng)

## The squad tab's read-only line (the training UI is deferred, decision 84).
static func describe(club: ClubData) -> String:
	var plan := TrainingModel.complete(club.training_plan)
	var skills := 0.0
	for area in ["serve", "reception", "set", "spike", "block"]:
		skills += float(plan[area])
	var who := "the assistant's plan" if club.training_plan.is_empty() else "your plan"
	var text := "Training (%s): athletic %d %%, skills %d %%, team %d %%" % [who, roundi(float(plan["athletic"]) * 100.0),
		roundi(skills * 100.0), roundi(float(plan["team"]) * 100.0)]
	if not club.training_overrides.is_empty():
		text += "; %d with their own plan" % club.training_overrides.size()
	return text + "."
