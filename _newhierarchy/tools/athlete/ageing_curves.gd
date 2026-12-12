extends SceneTree

## Prints how a cohort of generated 17-year-olds develops to 37 under AgeingModel (A1):
## mean height (teenagers grow, A1.1), jump, speed, stamina, technical skill, game read, overall and potential by age
## (game read follows training age, so it keeps rising), and at the end how many bloomed
## late (potential risen, A1.1).
##
## A2: by default the growth comes from a year of weekly training on the default plan
## (TrainingModel, with the expected game time), as in a career; `--yearly` uses A1's
## yearly growth instead, to compare the two.
##
##   godot --headless -s res://_newhierarchy/tools/athlete/ageing_curves.gd
##   godot --headless -s res://_newhierarchy/tools/athlete/ageing_curves.gd -- --cohort=500 --seed=3
##   godot --headless -s res://_newhierarchy/tools/athlete/ageing_curves.gd -- --cohort=500 --yearly

const NAMES: Array[String] = ["Ana"]

func _initialize() -> void:
	var cohort_size := 300
	var seed_value := 1
	var yearly := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--yearly":
			yearly = true
		if arg.begins_with("--cohort="):
			cohort_size = int(arg.trim_prefix("--cohort="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cohort: Array[AthleteData] = []
	for _i in range(cohort_size):
		cohort.append(AthleteGenerator.generate_athlete(rng, NAMES, NAMES, -1.0, 17))
	var first_potential: Array[float] = []
	for athlete in cohort:
		first_potential.append(athlete.potential)
	print("age  height  jump  speed  stamina  skill  read  overall  potential")
	for age in range(17, 38):
		var row := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for athlete in cohort:
			var untyped: Variant = athlete
			var skill := 0.0
			for field in AgeingModel.TECHNICAL_FIELDS:
				skill += float(untyped[field]) / AgeingModel.TECHNICAL_FIELDS.size()
			var values := [athlete.height, athlete.vertical_jump, athlete.speed, athlete.stamina, skill, athlete.game_read,
				athlete.overall(), athlete.potential]
			for i in range(values.size()):
				row[i] += float(values[i]) / cohort_size
		print("%3d  %6.3f  %5.3f  %5.2f  %7.3f  %5.1f  %4.2f  %7.1f  %9.1f" % ([age] + row))
		for athlete in cohort:
			if not yearly:
				Training.train_year(athlete, age, seed_value)
			AgeingModel.age_one_year(athlete, age, rng, yearly)
	var bloomed := 0
	for i in range(cohort.size()):
		if cohort[i].potential > first_potential[i] + 1.0:
			bloomed += 1
	print("growth: %s" % ("A1's yearly model" if yearly else "weekly training on the default plan (A2)"))
	print("late bloomers (potential up by more than 1): %d of %d" % [bloomed, cohort.size()])
	quit(0)

