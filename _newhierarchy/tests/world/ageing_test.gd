extends "res://_newhierarchy/tests/framework/TestCase.gd"

## A1: development curves. A cohort of 17-year-olds is aged year by year to 36; physical
## attributes must peak before technical ones and decline by the mid-thirties, game read
## must rise every year of a career (with training age, more slowly as it grows), and
## growth reaches but never passes potential. A1.1: teenagers grow to an adult height
## fixed at birth (reaches with them), adults keep today's spread, and a few bloom late.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const COHORT := 150
const FIRST_AGE := 17
const LAST_AGE := 36

func test_groups_peak_in_order_and_decline() -> void:
	var curves := _cohort_curves(3)
	var jump_peak := _peak_age(curves["jump"])
	var skill_peak := _peak_age(curves["skill"])
	check(jump_peak >= 23 and jump_peak <= 28, "jump peaks at 23–28 (got %d)" % jump_peak)
	check(skill_peak >= 26 and skill_peak <= 31, "skills peak at 26–31 (got %d)" % skill_peak)
	check(jump_peak < skill_peak, "physical, then technical")
	for key in ["jump", "skill", "speed"]:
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

func test_game_read_always_grows_with_training_age() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for start_age in [17, 30]:
		var first_gains := 0.0
		var last_gains := 0.0
		for _i in range(40):
			var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, start_age)
			check(athlete.game_read >= 0.0 and athlete.game_read < 1.0, "generated game read in 0–1")
			for age in range(start_age, 39):
				var before := athlete.game_read
				var training_before := athlete.training_age
				AgeingModel.age_one_year(athlete, age, rng)
				check(athlete.game_read > before and athlete.game_read < 1.0, "game read grows at %d and stays below 1" % age)
				check_eq(athlete.training_age, training_before + 1, "a year more training")
				if age == start_age:
					first_gains += athlete.game_read - before
				elif age == 38:
					last_gains += athlete.game_read - before
		check(last_gains < first_gains, "growth slows as training age rises (from %d)" % start_age)
	# Training age, not chronological age, sets the pace: a late starter learns faster.
	var early := AthleteData.new()
	early.training_age = 12
	var late := AthleteData.new()
	late.training_age = 2
	check(AgeingModel.read_from_training(late.training_age + 1) - AgeingModel.read_from_training(late.training_age)
		> AgeingModel.read_from_training(early.training_age + 1) - AgeingModel.read_from_training(early.training_age),
		"two years in learns more than twelve years in")

func test_generated_training_age_fits_the_age() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for age in [17, 25, 35]:
		for _i in range(20):
			var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, age)
			check(athlete.training_age >= age - AthleteGenerator.TRAINING_START_MAX_AGE
				and athlete.training_age <= age - AthleteGenerator.TRAINING_START_MIN_AGE,
				"training age %d at %d" % [athlete.training_age, age])

func test_reach_heights_follow_the_jump() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 33)
	var spike_over_jump := athlete.spike_height - athlete.vertical_jump
	var block_over_jump := athlete.block_height - athlete.vertical_jump
	AgeingModel.age_one_year(athlete, 33, rng)
	check(is_equal_approx(athlete.spike_height - athlete.vertical_jump, spike_over_jump), "spike reach moves with the jump")
	check(is_equal_approx(athlete.block_height - athlete.vertical_jump, block_over_jump), "block reach moves with the jump")

func test_no_decline_in_the_prime() -> void:
	check_eq(AgeingModel.physical_decline(27), 0.0, "no physical decline at 27")
	check_eq(AgeingModel.technical_decline(29), 0.0, "no technical decline at 29")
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
	var old_jump_before := world.players[1].vertical_jump
	AgeingModel.age_world(world, GameDate.from_ymd(AthleteGenerator.REFERENCE_YEAR, 12, 31), rng)
	check(world.players[0].overall() > young_before, "the 18-year-old improves")
	check(world.players[1].vertical_jump < old_jump_before, "the 34-year-old loses jump")

func test_teenagers_grow_and_adults_do_not() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for age in [17, 18, 19, 25]:
		for _i in range(20):
			var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, age)
			check(athlete.adult_height > 0.0, "an adult height is fixed at birth")
			check(athlete.height <= athlete.adult_height, "never taller than the adult height")
			check(athlete.height >= athlete.adult_height * 0.98, "a %d-year-old is nearly grown" % age)
			var before := athlete.height
			AgeingModel.age_one_year(athlete, age, rng)
			if age < AgeingModel.FULLY_GROWN_AGE:
				check(athlete.height > before, "a %d-year-old grows" % age)
			else:
				check_eq(athlete.height, before, "a %d-year-old doesn't" % age)
			for later in range(age + 1, 22):
				AgeingModel.age_one_year(athlete, later, rng)
			check_eq(athlete.height, athlete.adult_height, "grown by 22, to the adult height")

func test_reach_follows_height() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 17)
	# The young athlete's reaches are those of his current height, as an adult's are.
	check(is_equal_approx(athlete.spike_height,
		athlete.height * AthleteGenerator.ARM_FACTOR_SPIKE + athlete.vertical_jump), "spike reach from the height now")
	var height_before := athlete.height
	var jump_before := athlete.vertical_jump
	var reaches_before := [athlete.spike_height, athlete.block_height, athlete.dig_height,
		athlete.standing_set_height, athlete.jump_set_height]
	AgeingModel.age_one_year(athlete, 17, rng)
	var grown := athlete.height - height_before
	var jumped := athlete.vertical_jump - jump_before
	check(grown > 0.005, "grew %.3f m" % grown)
	check(is_equal_approx(athlete.spike_height - reaches_before[0], grown * 1.25 + jumped), "spike reach")
	check(is_equal_approx(athlete.block_height - reaches_before[1], grown * 1.2 + jumped), "block reach")
	check(is_equal_approx(athlete.dig_height - reaches_before[2], grown / 1.6), "dig height")
	check(is_equal_approx(athlete.standing_set_height - reaches_before[3], grown * 1.15), "standing set reach")
	check(is_equal_approx(athlete.jump_set_height - reaches_before[4], grown * 1.15 + jumped), "jump set reach")

func test_adult_heights_keep_their_spread() -> void:
	# A cohort generated at 17 and grown to 22 against one generated as adults: the same
	# distribution (the generator's draw), so the world's adults are as tall as before A1.1.
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	var grown: Array[float] = []
	var adults: Array[float] = []
	for _i in range(400):
		var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 17)
		for age in range(17, 22):
			AgeingModel.age_one_year(athlete, age, rng)
		grown.append(athlete.height)
		adults.append(AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 25).height)
	var grown_stats := _mean_and_spread(grown)
	var adult_stats := _mean_and_spread(adults)
	# The draw is 10 rolls of 0.10–0.25 m: mean 1.75 m, spread about 0.137 m.
	for stats in [grown_stats, adult_stats]:
		check(absf(stats[0] - 1.75) < 0.02, "mean adult height %.3f near 1.75" % stats[0])
		check(absf(stats[1] - 0.137) < 0.015, "spread %.3f near 0.137" % stats[1])
	check(absf(grown_stats[0] - adult_stats[0]) < 0.025, "grown teenagers as tall as generated adults")

func test_late_bloomers_are_rare_and_seeded() -> void:
	var first := _bloomers(17)
	check_eq(_bloomers(17), first, "same seed, same late bloomers")
	check(first != _bloomers(18), "another seed, others bloom")
	var share := float(first.size()) / 400.0
	check(share > 0.02 and share < 0.12, "a small share bloom late (%.1f %%)" % (share * 100.0))

func test_old_save_athlete_counts_as_grown() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 17)
	athlete.adult_height = 0.0  # as loaded from a save from before A1.1
	var before := athlete.height
	AgeingModel.age_one_year(athlete, 17, rng)
	check_eq(athlete.height, before, "no growth without a known adult height")
	check_eq(athlete.adult_height, before, "his height now is his adult height")

## Indices (in generation order) of a seeded 400-strong cohort of 17-year-olds whose potential
## rose between 17 and 27.
func _bloomers(seed_value: int) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var bloomed: Array[int] = []
	for i in range(400):
		var athlete := AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 17)
		var first_potential := athlete.potential
		for age in range(17, AgeingModel.TECHNICAL_GROWTH_END):
			AgeingModel.age_one_year(athlete, age, rng)
		if athlete.potential >= first_potential + AgeingModel.LATE_BLOOM_RISE_MIN:
			bloomed.append(i)
	return bloomed

func _mean_and_spread(values: Array[float]) -> Array[float]:
	var mean := 0.0
	for value in values:
		mean += value / values.size()
	var variance := 0.0
	for value in values:
		variance += (value - mean) * (value - mean) / values.size()
	return [mean, sqrt(variance)]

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
			sums["jump"] += athlete.vertical_jump
			sums["read"] += athlete.game_read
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
