extends RefCounted
class_name AthleteGenerator

## Generates athletes for the simulation. Every random roll goes through the
## RandomNumberGenerator passed in, so the same seed gives the same athletes.
##
## The formulas are the ones TeamData.Populate used before F3. They are
## placeholders until W2 (talent pool model) replaces them.

const DEFAULT_SQUAD_SIZE := 12
## Reference year for date-of-birth generation (matches the old Populate code).
const REFERENCE_YEAR := 2023
const MIN_AGE := 17
const AGE_SPREAD := 28
## Arm-length factor of the current placeholder model ("new new woman").
const ARM_FACTOR_SPIKE := 1.25
const ARM_FACTOR_BLOCK := 1.2

static func generate_squad(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String],
		count: int = DEFAULT_SQUAD_SIZE) -> Array[AthleteStats]:
	var squad: Array[AthleteStats] = []
	for _i in range(count):
		squad.append(generate_athlete(rng, first_names, last_names))
	return squad

static func generate_athlete(rng: RandomNumberGenerator, first_names: Array[String], last_names: Array[String]) -> AthleteStats:
	var stats := AthleteStats.new()
	var skill := _sum_of(rng, 5, 0.0, 10.0)

	stats.firstName = _pick_name(rng, first_names, "Player")
	stats.lastName = _pick_name(rng, last_names, "Unknown")
	stats.athlete_id = "athlete-%08x%08x" % [rng.randi(), rng.randi()]

	stats.serve = skill + _sum_of(rng, 2, 0.0, 25.0)
	stats.reception = skill + _sum_of(rng, 2, 0.0, 25.0)
	stats.block = skill + _sum_of(rng, 2, 0.0, 25.0)
	stats.set = skill + _sum_of(rng, 2, 0.0, 25.0)
	stats.spike = skill + _sum_of(rng, 2, 0.0, 25.0)
	stats.verticalJump = _sum_of(rng, 10, 0.05, 0.13)
	stats.height = _sum_of(rng, 10, 0.1, 0.25)
	stats.speed = rng.randf_range(5.5, 7.5)
	stats.dump = skill + _sum_of(rng, 2, 0.0, 25.0)

	stats.spikeHeight = stats.height * ARM_FACTOR_SPIKE + stats.verticalJump
	stats.blockHeight = stats.height * ARM_FACTOR_BLOCK + stats.verticalJump
	stats.digHeight = stats.height / 1.6
	stats.standingSetHeight = stats.height * 1.15
	stats.jumpSetHeight = stats.standingSetHeight + stats.verticalJump

	var age := MIN_AGE + rng.randi() % AGE_SPREAD
	stats.stamina = rng.randf()
	stats.dob["year"] = REFERENCE_YEAR - age
	stats.gameRead = skill / 50.0 + rng.randf() / 2.0 * age / float(MIN_AGE + AGE_SPREAD)
	return stats

static func _sum_of(rng: RandomNumberGenerator, rolls: int, low: float, high: float) -> float:
	var total := 0.0
	for _i in range(rolls):
		total += rng.randf_range(low, high)
	return total

static func _pick_name(rng: RandomNumberGenerator, names: Array[String], fallback: String) -> String:
	if names.is_empty():
		return fallback
	return names[rng.randi_range(0, names.size() - 1)]
