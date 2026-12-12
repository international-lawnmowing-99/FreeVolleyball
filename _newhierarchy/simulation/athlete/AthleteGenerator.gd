extends RefCounted
class_name AthleteGenerator

## Generates athletes for the simulation. Every random roll goes through the
## RandomNumberGenerator passed in, so the same seed gives the same athletes.
##
## The formulas are the ones TeamData.Populate used before F3. They are
## placeholders until W2 (talent pool model) replaces them.

const DEFAULT_SQUAD_SIZE := 12
## Ages are drawn as of this year; birth dates count back from it (the old Populate code's).
const REFERENCE_YEAR := 2023
const MIN_AGE := 17
const AGE_SPREAD := 28
## The age pyramid for a nation's athletes (W2): normal around the peak, cut at the ends.
const PYRAMID_PEAK_AGE := 25.0
const PYRAMID_SPREAD := 4.5
const PYRAMID_MAX_AGE := 38
## Potential: athletes keep improving until AgeingModel.TECHNICAL_GROWTH_END (A1), with
## between these many overall points of headroom per year left.
const DEVELOPMENT_END_AGE := AgeingModel.TECHNICAL_GROWTH_END
const HEADROOM_PER_YEAR_MIN := 0.5
const HEADROOM_PER_YEAR_MAX := 2.0
## Ages at which athletes start serious training (training age 0).
const TRAINING_START_MIN_AGE := 10
const TRAINING_START_MAX_AGE := 16
## Game read before any training: base skill / this (a typical 25 gives 0.125).
const READ_PER_SKILL := 200.0
## Arm-length factor of the current placeholder model ("new new woman").
## AgeingModel moves the reaches with a teenager's growth by the same factors (A1.1).
const ARM_FACTOR_SPIKE := AgeingModel.SPIKE_REACH_PER_HEIGHT
const ARM_FACTOR_BLOCK := AgeingModel.BLOCK_REACH_PER_HEIGHT

## `make_athlete` builds the empty athlete to fill (it must return an AthleteData). The
## legacy scenes pass their own subclass's constructor; the sim leaves it empty.
static func generate_squad(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String],
		count: int = DEFAULT_SQUAD_SIZE, make_athlete: Callable = Callable()) -> Array[AthleteData]:
	var squad: Array[AthleteData] = []
	for _i in range(count):
		var into: AthleteData = make_athlete.call() if make_athlete.is_valid() else null
		squad.append(generate_athlete(rng, first_names, last_names, -1.0, -1, into))
	return squad

## Athletes for one nation (W2): their base skill drawn from the nation's talent pool
## (normal around `mean_skill`, on the same scale as the default draw, whose mean is 25),
## ages from a pyramid peaking in the mid-twenties, and their nationality.
##
## `mean_skill` describes the athletes at their peak: a younger athlete starts lower by
## the growth AgeingModel is expected to give them (A4), so a world doesn't drift stronger
## as its young players develop.
static func generate_for_nation(rng: RandomNumberGenerator, nation_id: String, count: int, mean_skill: float,
		skill_spread: float, first_names: Array[String], last_names: Array[String]) -> Array[AthleteData]:
	var athletes: Array[AthleteData] = []
	for _i in range(count):
		var skill := clampf(rng.randfn(mean_skill, skill_spread), 0.0, 60.0)
		var age := pyramid_age(rng)
		athletes.append(generate_entrant(rng, nation_id, skill, age, first_names, last_names))
	return athletes

## One athlete of `nation_id` whose base skill at their peak would be `peak_skill`, aged
## `age` at the end of `as_of_year` (youth intake, A4, uses later years).
static func generate_entrant(rng: RandomNumberGenerator, nation_id: String, peak_skill: float, age: int,
		first_names: Array[String], last_names: Array[String], as_of_year: int = REFERENCE_YEAR) -> AthleteData:
	var athlete := generate_athlete(rng, first_names, last_names, peak_skill - expected_growth(age), age, null, as_of_year)
	athlete.nationality_id = nation_id
	return athlete

## An age from the pyramid: a rounded normal around PYRAMID_PEAK_AGE, redrawn outside
## MIN_AGE..PYRAMID_MAX_AGE (not clamped, which would pile the tails onto the end ages and
## break the steady state AthleteLifecycle derives from this shape).
static func pyramid_age(rng: RandomNumberGenerator) -> int:
	while true:
		var age := roundi(rng.randfn(PYRAMID_PEAK_AGE, PYRAMID_SPREAD))
		if age >= MIN_AGE and age <= PYRAMID_MAX_AGE:
			return age
	return MIN_AGE

## The overall rating an athlete of `age` is expected to gain before they stop growing:
## the mean headroom per year times the growing years left.
static func expected_growth(age: int) -> float:
	return maxi(DEVELOPMENT_END_AGE - age, 0) * (HEADROOM_PER_YEAR_MIN + HEADROOM_PER_YEAR_MAX) / 2.0

static func generate_athlete(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String],
		base_skill: float = -1.0, fixed_age: int = -1, into: AthleteData = null,
		as_of_year: int = REFERENCE_YEAR) -> AthleteData:
	var stats := into if into != null else AthleteData.new()
	# A negative base (a young entrant from a weak pool, A4) is allowed; skills stop at 0.
	var skill := _sum_of(rng, 5, 0.0, 10.0) if base_skill == -1.0 else base_skill

	stats.first_name = _pick_name(rng, first_names, "Player")
	stats.last_name = _pick_name(rng, last_names, "Unknown")
	stats.athlete_id = "athlete-%08x%08x" % [rng.randi(), rng.randi()]

	stats.serve = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)
	stats.reception = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)
	stats.block = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)
	stats.set = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)
	stats.spike = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)
	stats.vertical_jump = _sum_of(rng, 10, 0.05, 0.13)
	stats.height = _sum_of(rng, 10, 0.1, 0.25)
	stats.speed = rng.randf_range(5.5, 7.5)
	stats.dump = maxf(skill + _sum_of(rng, 2, 0.0, 25.0), 0.0)

	stats.spike_height = stats.height * ARM_FACTOR_SPIKE + stats.vertical_jump
	stats.block_height = stats.height * ARM_FACTOR_BLOCK + stats.vertical_jump
	stats.dig_height = stats.height / 1.6
	stats.standing_set_height = stats.height * 1.15
	stats.jump_set_height = stats.standing_set_height + stats.vertical_jump

	var age := MIN_AGE + rng.randi() % AGE_SPREAD if fixed_age < 0 else fixed_age
	stats.stamina = rng.randf()
	_add_f4_traits(stats, age, as_of_year)
	# The height drawn is the adult one (A1.1), so adults keep the spread they had; a
	# teenager stands at his age's share of it. Potential, set above, counts the adult reach.
	stats.adult_height = stats.height
	AgeingModel.set_height(stats, stats.adult_height * AgeingModel.adult_height_share(age))
	# Game read: a base from skill, plus what the years of training have taught (A1).
	var base := clampf(skill / READ_PER_SKILL, 0.0, 0.5)
	var closed := minf((0.5 + rng.randf()) * AgeingModel.read_from_training(stats.training_age), 0.95)
	stats.game_read = base + (1.0 - base) * closed
	return stats

## Birth date, potential and hidden traits (F4). They come from an RNG seeded by the
## athlete's ID rather than the shared one, so adding them left every existing seeded
## world, squad and match exactly as it was.
static func _add_f4_traits(athlete: AthleteData, age: int, as_of_year: int) -> void:
	var traits := RandomNumberGenerator.new()
	traits.seed = athlete.athlete_id.hash()
	var born_year := as_of_year - age
	var day_of_year := traits.randi_range(0, 364 if not GameDate.is_leap_year(born_year) else 365)
	athlete.birth_date = GameDate.from_ymd(born_year, 1, 1) + day_of_year
	var years_left := maxi(DEVELOPMENT_END_AGE - age, 0)
	athlete.potential = athlete.overall() \
			+ years_left * traits.randf_range(HEADROOM_PER_YEAR_MIN, HEADROOM_PER_YEAR_MAX)
	athlete.temperament = clampf(traits.randfn(0.5, 0.15), 0.0, 1.0)
	athlete.training_age = maxi(age - traits.randi_range(TRAINING_START_MIN_AGE, TRAINING_START_MAX_AGE), 0)
	# A3: brittleness and its hidden ageing rate, from their own id-seeded stream too.
	InjuryModel.draw(athlete, age)

static func _sum_of(rng: RandomNumberGenerator, rolls: int, low: float, high: float) -> float:
	var total := 0.0
	for _i in range(rolls):
		total += rng.randf_range(low, high)
	return total

static func _pick_name(rng: RandomNumberGenerator, names: Array[String], fallback: String) -> String:
	if names.is_empty():
		return fallback
	return names[rng.randi_range(0, names.size() - 1)]
