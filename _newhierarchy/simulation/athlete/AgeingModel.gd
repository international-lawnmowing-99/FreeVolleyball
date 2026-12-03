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

const TECHNICAL_FIELDS: Array[StringName] = [&"serve", &"reception", &"set", &"dump", &"spike", &"block"]

## Ages `athlete` by one year, from `age` (whole years at the start of the year).
static func age_one_year(athlete: AthleteData, age: int, rng: RandomNumberGenerator) -> void:
	_grow(athlete, age, rng)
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

## The share of the gap to perfect game read (1) that `years` of training close, before noise.
static func read_from_training(years: float) -> float:
	return 1.0 - exp(-maxf(years, 0.0) / READ_LEARNING_YEARS)

static func _grow(athlete: AthleteData, age: int, rng: RandomNumberGenerator) -> void:
	# A year's experience always adds something, however long the athlete has trained.
	var share := read_from_training(1.0) * rng.randf_range(NOISE_LOW, NOISE_HIGH)
	athlete.game_read += (1.0 - athlete.game_read) * share
	athlete.training_age += 1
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
static func _add_jump(athlete: AthleteData, metres: float) -> void:
	athlete.vertical_jump += metres
	athlete.spike_height += metres
	athlete.block_height += metres
	athlete.jump_set_height += metres
