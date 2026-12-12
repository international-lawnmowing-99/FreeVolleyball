class_name AgeingModel
extends RefCounted

## How athletes develop and decline with age (A1). One step is one year of an athlete's
## life (`age_one_year`); A2's training will later shape the growth part day by day,
## and A4 drives the yearly step from the calendar.
##
## Three groups of attributes follow their own curve:
## - **physical** (`vertical_jump`, `speed`, `stamina`): grows until about 24, holds,
##   then declines from 28 at a rate that rises every year;
## - **technical** (the skills): grows towards the athlete's `potential` until 27, holds,
##   then declines slowly from 30;
## - **game read** (`game_read`): the only attribute that never declines. It is
##   experience, so it follows the athlete's *training age* (`training_age`, years of
##   serious training and play) rather than their chronological age. It is a level from
##   0 to 1: each year of training closes a share of the gap to 1, so it grows fastest
##   early on and keeps growing, ever more slowly, for a whole career without reaching 1.
##
## Growth is driven by `potential` (an `overall()` ceiling from F4): each year until 27
## the athlete closes a share of the gap between `overall()` and `potential`, with
## noise, and never passes it. Decline is a fraction of the attribute lost per year.
## Every random roll uses the injected RNG.
##
## A2 (decision 84): in a career, training and game time replace that yearly growth
## (TrainingModel, week by week, Training in the world), and the year end passes
## `grow = false`: only height, late blooming, game read and decline stay yearly. Tools and
## tests that step whole years without a calendar keep this yearly growth as a stand-in.
##
## A1.1 adds two things. **Height:** teenagers grow towards an adult height fixed at birth
## (`adult_height`), along `ADULT_HEIGHT_SHARE`, and every reach height moves with them;
## from 19 the height is the adult one. Height growth uses no roll. **Late bloomers:**
## each year from 18 to 23 a small share of athletes find more in themselves than their
## potential said, and it rises by a seeded amount (the growth years left let them use it).

## Ages (whole years, at the start of the step) where each group stops growing and
## starts to decline.
const PHYSICAL_GROWTH_END := 24
const PHYSICAL_DECLINE_START := 28
const TECHNICAL_GROWTH_END := 27
const TECHNICAL_DECLINE_START := 30

## Fraction lost in the first year of decline, and how much that fraction grows each
## later year (so a 34-year-old loses physical attributes faster than a 29-year-old).
const PHYSICAL_DECLINE_FIRST := 0.005
const PHYSICAL_DECLINE_STEP := 0.003
const TECHNICAL_DECLINE_FIRST := 0.004
const TECHNICAL_DECLINE_STEP := 0.003

## Of each year's growth in `overall()` while physical growth lasts, the share that comes
## from a higher jump (each centimetre of reach is worth 0.1 overall). The rest is skill.
const JUMP_SHARE_OF_GROWTH := 0.25
## Yearly gains while the groups grow that `potential` doesn't cover.
const SPEED_GROWTH_PER_YEAR := 0.05
const STAMINA_GROWTH_PER_YEAR := 0.01
## Each year of training closes 1 − e^(−1 / READ_LEARNING_YEARS) of the gap between game
## read and 1 (about 3.3 %), so after `t` years the share closed is
## `read_from_training(t)` = 1 − e^(−t / READ_LEARNING_YEARS): a third by 12 years, half
## by 21, about 57 % by 25. Noise never takes a year past 1.
const READ_LEARNING_YEARS := 30.0
## Year-to-year noise on growth and decline (multiplier range).
const NOISE_LOW := 0.6
const NOISE_HIGH := 1.4

## Share of the adult height reached at the start of each age (a boy's typical curve,
## first guesses). Ages below the table use its first entry; from 19 the share is 1.
const ADULT_HEIGHT_SHARE := {14: 0.93, 15: 0.96, 16: 0.98, 17: 0.99, 18: 0.996}
const FULLY_GROWN_AGE := 19
## Reach heights per metre of standing height (the generator's arm-length factors).
const SPIKE_REACH_PER_HEIGHT := 1.25
const BLOCK_REACH_PER_HEIGHT := 1.2
const DIG_HEIGHT_PER_HEIGHT := 1.0 / 1.6
const SET_REACH_PER_HEIGHT := 1.15

## Late bloomers: the yearly chance, at ages LATE_BLOOM_FIRST_AGE..LATE_BLOOM_LAST_AGE, that
## an athlete's potential rises, and by how many overall points (first guesses: about 6 %
## of a cohort bloom once, a few twice).
const LATE_BLOOM_FIRST_AGE := 18
const LATE_BLOOM_LAST_AGE := 23
const LATE_BLOOM_CHANCE := 0.01
const LATE_BLOOM_RISE_MIN := 4.0
const LATE_BLOOM_RISE_MAX := 10.0

const TECHNICAL_FIELDS: Array[StringName] = [&"serve", &"reception", &"set", &"dump", &"spike", &"block"]

## Ages `athlete` by one year, from `age` (whole years at the start of the year).
## `grow`: the yearly growth towards potential (A1); false when weekly training (A2) did it.
static func age_one_year(athlete: AthleteData, age: int, rng: RandomNumberGenerator, grow: bool = true) -> void:
	_grow_taller(athlete, age)
	_bloom_late(athlete, age, rng)
	_grow(athlete, age, rng, grow)
	_decline(athlete, age, rng)

## Ages every athlete in the world by one year, as of `on_day` (a GameDate day number).
static func age_world(world: SimulationWorldState, on_day: int, rng: RandomNumberGenerator) -> void:
	for athlete in world.players:
		age_one_year(athlete, athlete.age_on(on_day), rng)

## Fraction of a group's attributes lost in a year at `age` (0 before the decline starts).
static func decline_rate(first: float, step: float, start_age: int, age: int) -> float:
	if age < start_age:
		return 0.0
	return first + step * float(age - start_age)

static func physical_decline(age: int) -> float:
	return decline_rate(PHYSICAL_DECLINE_FIRST, PHYSICAL_DECLINE_STEP, PHYSICAL_DECLINE_START, age)

static func technical_decline(age: int) -> float:
	return decline_rate(TECHNICAL_DECLINE_FIRST, TECHNICAL_DECLINE_STEP, TECHNICAL_DECLINE_START, age)

## Share of the adult height an athlete has at the start of `age` (A1.1).
static func adult_height_share(age: int) -> float:
	if age >= FULLY_GROWN_AGE:
		return 1.0
	var first: int = ADULT_HEIGHT_SHARE.keys().min()
	return float(ADULT_HEIGHT_SHARE[maxi(age, first)])

## Sets the athlete's standing height, moving every reach height with it.
static func set_height(athlete: AthleteData, metres: float) -> void:
	var change := metres - athlete.height
	athlete.height = metres
	athlete.spike_height += change * SPIKE_REACH_PER_HEIGHT
	athlete.block_height += change * BLOCK_REACH_PER_HEIGHT
	athlete.dig_height += change * DIG_HEIGHT_PER_HEIGHT
	athlete.standing_set_height += change * SET_REACH_PER_HEIGHT
	athlete.jump_set_height += change * SET_REACH_PER_HEIGHT

## The share of the gap to perfect game read (1) that `years` of training close, before noise.
static func read_from_training(years: float) -> float:
	return 1.0 - exp(-maxf(years, 0.0) / READ_LEARNING_YEARS)

## A year of growth in height, to the share of the adult height for `age + 1`. An athlete
## without an adult height (a save from before A1.1) is taken as already grown.
static func _grow_taller(athlete: AthleteData, age: int) -> void:
	if athlete.adult_height <= 0.0:
		athlete.adult_height = athlete.height
		return
	var target := athlete.adult_height * adult_height_share(age + 1)
	if target <= athlete.height:
		return
	set_height(athlete, target)
	# Height is physical fact: if it lifts the overall past potential, the potential follows.
	athlete.potential = maxf(athlete.potential, athlete.overall())

## A late bloomer's potential rises (one roll a year in the window, two when it blooms).
static func _bloom_late(athlete: AthleteData, age: int, rng: RandomNumberGenerator) -> void:
	if age < LATE_BLOOM_FIRST_AGE or age > LATE_BLOOM_LAST_AGE:
		return
	if rng.randf() < LATE_BLOOM_CHANCE:
		athlete.potential += rng.randf_range(LATE_BLOOM_RISE_MIN, LATE_BLOOM_RISE_MAX)

static func _grow(athlete: AthleteData, age: int, rng: RandomNumberGenerator, towards_potential: bool = true) -> void:
	# A year's experience always adds something, however long the athlete has trained.
	var share := read_from_training(1.0) * rng.randf_range(NOISE_LOW, NOISE_HIGH)
	athlete.game_read += (1.0 - athlete.game_read) * share
	athlete.training_age += 1
	if not towards_potential:
		return
	if age < PHYSICAL_GROWTH_END:
		athlete.speed += SPEED_GROWTH_PER_YEAR * rng.randf_range(NOISE_LOW, NOISE_HIGH)
		athlete.stamina = minf(athlete.stamina + STAMINA_GROWTH_PER_YEAR * rng.randf_range(NOISE_LOW, NOISE_HIGH), 1.0)
	if age >= TECHNICAL_GROWTH_END:
		return
	var gap := athlete.potential - athlete.overall()
	if gap <= 0.0:
		return
	# Close an even share of the gap over the growing years left, never passing it.
	var years_left := TECHNICAL_GROWTH_END - age
	var gain := minf(gap / float(years_left) * rng.randf_range(NOISE_LOW, NOISE_HIGH), gap)
	if age < PHYSICAL_GROWTH_END:
		_add_jump(athlete, gain * JUMP_SHARE_OF_GROWTH / 10.0)
		gain *= 1.0 - JUMP_SHARE_OF_GROWTH
	# Each skill gains around `gain`, so the five in overall() rise by about that on average;
	# rescale so they rise by exactly `gain` and the potential is never passed.
	var raw: Dictionary = {}
	var overall_raw := 0.0
	for field in TECHNICAL_FIELDS:
		raw[field] = gain * rng.randf_range(NOISE_LOW, NOISE_HIGH)
		if field != &"dump":
			overall_raw += float(raw[field]) / 5.0
	var scale := gain / overall_raw if overall_raw > 0.0 else 0.0
	for field in TECHNICAL_FIELDS:
		athlete[field] = float(athlete[field]) + float(raw[field]) * scale

static func _decline(athlete: AthleteData, age: int, rng: RandomNumberGenerator) -> void:
	var physical := physical_decline(age)
	if physical > 0.0:
		_add_jump(athlete, -athlete.vertical_jump * physical * rng.randf_range(NOISE_LOW, NOISE_HIGH))
		athlete.speed *= 1.0 - physical * rng.randf_range(NOISE_LOW, NOISE_HIGH)
		athlete.stamina *= 1.0 - physical * rng.randf_range(NOISE_LOW, NOISE_HIGH)
	var technical := technical_decline(age)
	if technical > 0.0:
		for field in TECHNICAL_FIELDS:
			athlete[field] = float(athlete[field]) * (1.0 - technical * rng.randf_range(NOISE_LOW, NOISE_HIGH))

## Changes the jump and every reach height that includes it.
static func add_jump(athlete: AthleteData, metres: float) -> void:
	_add_jump(athlete, metres)

static func _add_jump(athlete: AthleteData, metres: float) -> void:
	athlete.vertical_jump += metres
	athlete.spike_height += metres
	athlete.block_height += metres
	athlete.jump_set_height += metres
