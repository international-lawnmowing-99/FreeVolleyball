extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A1: development curves. A cohort of 17-year-olds is aged year by year to 36; physical
## attributes must peak before technical ones, game read last, everything declines by
## the mid-thirties, and growth reaches but never passes potential.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const COHORT := 150
const FIRST_AGE := 17
const LAST_AGE := 36

func test_groups_peak_in_order_and_decline() -> void:
	var curves := _cohort_curves(3)
	var jump_peak := _peak_age(curves["jump"])
	var skill_peak := _peak_age(curves["skill"])
	var read_peak := _peak_age(curves["read"])
	check(jump_peak >= 23 and jump_peak <= 28, "jump peaks at 23–28 (got %d)" % jump_peak)
	check(skill_peak >= 26 and skill_peak <= 31, "skills peak at 26–31 (got %d)" % skill_peak)
	check(read_peak >= 30 and read_peak <= 34, "game read peaks at 30–34 (got %d)" % read_peak)
	check(jump_peak < skill_peak and skill_peak < read_peak, "physical, then technical, then game read")
	for key in ["jump", "skill", "read", "speed"]:
		var curve: Dictionary = curves[key]
		check(float(curve[LAST_AGE]) < float(curve[_peak_age(curve)]), "%s declines by %d" % [key, LAST_AGE])
	# Decline speeds up: a 34-year-old loses more jump in a year than a 29-year-old.
	var jump: Dictionary = curves["jump"]
	check(float(jump[34]) - float(jump[35]) > float(jump[29]) - float(jump[30]), "physical decline accelerates")

func test_growth_reaches_but_never_passes_potential() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var shortfall := 0.0
	var headroom := 0.0
	for _i in range(COHORT):
		var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, FIRST_AGE)
		headroom += athlete.potential - athlete.overall()
		for age in range(FIRST_AGE, AgeingModel.TECHNICAL_GROWTH_END):
			AgeingModel.age_one_year(athlete, age, rng)
			check(athlete.overall() <= athlete.potential + 0.0001, "never past potential")
		shortfall += athlete.potential - athlete.overall()
	check(shortfall < 0.15 * headroom, "most of the headroom is used by %d (%.1f of %.1f left)" % [
		AgeingModel.TECHNICAL_GROWTH_END, shortfall, headroom])

func test_reach_heights_follow_the_jump() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 33)
	var spike_over_jump := athlete.spikeHeight - athlete.verticalJump
	var block_over_jump := athlete.blockHeight - athlete.verticalJump
	AgeingModel.age_one_year(athlete, 33, rng)
	check(is_equal_approx(athlete.spikeHeight - athlete.verticalJump, spike_over_jump), "spike reach moves with the jump")
	check(is_equal_approx(athlete.blockHeight - athlete.verticalJump, block_over_jump), "block reach moves with the jump")

func test_no_decline_in_the_prime() -> void:
	check_eq(AgeingModel.physical_decline(27), 0.0, "no physical decline at 27")
	check_eq(AgeingModel.technical_decline(29), 0.0, "no technical decline at 29")
	check_eq(AgeingModel.read_decline(32), 0.0, "no game-read decline at 32")
	check(AgeingModel.physical_decline(28) > 0.0, "physical decline from 28")

func test_ageing_is_repeatable() -> void:
	var first := _cohort_curves(11)
	var second := _cohort_curves(11)
	check_eq(second, first, "same seed, same curves")

func test_age_world_ages_every_player() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var world := SimulationWorldState.new()
	for age in [18, 34]:
		world.players.append(AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, age))
	var young_before := world.players[0].overall()
	var old_jump_before := world.players[1].verticalJump
	AgeingModel.age_world(world, GameDate.from_ymd(AthleteGenerator.REFERENCE_YEAR, 12, 31), rng)
	check(world.players[0].overall() > young_before, "the 18-year-old improves")
	check(world.players[1].verticalJump < old_jump_before, "the 34-year-old loses jump")

## Mean jump, technical skill (mean of the six), game read and speed of a cohort at
## each age, measured at the start of that year.
func _cohort_curves(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var curves := {"jump": {}, "skill": {}, "read": {}, "speed": {}}
	var cohort: Array[AthleteData] = []
	for _i in range(COHORT):
		cohort.append(AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, FIRST_AGE))
	for age in range(FIRST_AGE, LAST_AGE + 1):
		var sums := {"jump": 0.0, "skill": 0.0, "read": 0.0, "speed": 0.0}
		for athlete in cohort:
			sums["jump"] += athlete.verticalJump
			sums["read"] += athlete.gameRead
			sums["speed"] += athlete.speed
			var untyped: Variant = athlete
			for field in AgeingModel.TECHNICAL_FIELDS:
				sums["skill"] += float(untyped[field]) / AgeingModel.TECHNICAL_FIELDS.size()
		for key in sums:
			curves[key][age] = float(sums[key]) / COHORT
		for athlete in cohort:
			AgeingModel.age_one_year(athlete, age, rng)
	return curves

func _peak_age(curve: Dictionary) -> int:
	var best := FIRST_AGE
	for age in curve:
		if float(curve[age]) > float(curve[best]):
			best = age
	return best
