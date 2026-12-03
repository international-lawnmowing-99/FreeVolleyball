extends SceneTree

## Fits QuickMatchModel's side-out curve (M11) to the detailed engine: plays background
## matches between squads of varied strength, records each rally's strength gap (the
## receiving six against the serving six, as QuickMatchModel measures them) and whether
## the receivers sided out, and fits logit(P) = bias + slope × gap by Newton's method.
## Then compares set and match outcomes of both models on fresh pairings.
##
##   godot --headless -s res://_newhierarchy/tools/calibration/fit_quick_model.gd -- --matches=24

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _initialize() -> void:
	var matches := 24
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
	var samples := collect(matches, 1000)
	var fit := fit_logistic(samples)
	print("%d rallies: bias %.4f, slope %.4f, side-out at an even gap %.1f %%" % [samples.size(), fit[0], fit[1],
		100.0 / (1.0 + exp(-fit[0]))])
	QuickMatchModel.SIDE_OUT_BIAS = fit[0]
	QuickMatchModel.SIDE_OUT_SLOPE = fit[1]
	compare(maxi(matches / 2, 6), 5000)
	quit(0)

## [gap, sided_out] per rally from `count` detailed background matches.
static func collect(count: int, base_seed: int) -> Array:
	var samples: Array = []
	for i in range(count):
		var pair := teams(base_seed + i)
		var sim := MatchSimulation.new(pair[0], pair[1], base_seed + i)
		sim.record_detail = false
		while not sim.match_over:
			var serving := sim.match_data_for_slot(sim.slot_for_team(sim.serving_team))
			var receiving := sim.match_data_for_slot(MatchSimulation.other_slot(sim.slot_for_team(sim.serving_team)))
			var gap := QuickMatchModel.receive_strength(receiving.court_players, 0) - QuickMatchModel.serve_strength(serving.court_players, 0)
			var point := sim.play_point()
			if point.get("point_winner") == null:
				continue
			samples.append([gap, 1.0 if point["point_winner"] == receiving.team else 0.0])
	return samples

## Two squads whose base skill differs by a varying amount, so gaps cover a range.
static func teams(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pair: Array = []
	for side in range(2):
		var team := TeamData.new()
		team.team_name = "Team %d" % side
		var mean := rng.randf_range(15.0, 35.0)
		team.match_players.assign(AthleteGenerator.generate_for_nation(rng, "", 12, mean, 5.0, NAMES, NAMES))
		team.select_starting_lineup()
		pair.append(team)
	return pair

static func fit_logistic(samples: Array) -> Array:
	var bias := 0.0
	var slope := 0.0
	for _iteration in range(30):
		var g0 := 0.0
		var g1 := 0.0
		var h00 := 0.0
		var h01 := 0.0
		var h11 := 0.0
		for sample in samples:
			var x := float(sample[0])
			var p := 1.0 / (1.0 + exp(-(bias + slope * x)))
			var w := p * (1.0 - p)
			g0 += float(sample[1]) - p
			g1 += (float(sample[1]) - p) * x
			h00 += w
			h01 += w * x
			h11 += w * x * x
		var det := h00 * h11 - h01 * h01
		if absf(det) < 1e-12:
			break
		bias += (h11 * g0 - h01 * g1) / det
		slope += (h00 * g1 - h01 * g0) / det
	return [bias, slope]

## Detailed against quick on fresh pairings: who wins, and how many sets.
static func compare(count: int, base_seed: int) -> void:
	var agree := 0
	var detailed_sets := 0
	var quick_sets := 0
	for i in range(count):
		var pair := teams(base_seed + i)
		var sim := MatchSimulation.new(pair[0], pair[1], base_seed + i)
		sim.record_detail = false
		sim.play_match()
		var quick := QuickMatchModel.play(pair[0], pair[1], RulesProfile.new(), base_seed + i)
		var quick_a := quick.filter(func(s: Vector2i) -> bool: return s.x > s.y).size()
		var detailed_a := int(sim.score.sets_won[pair[0]])
		if (quick_a == 3) == (detailed_a == 3):
			agree += 1
		detailed_sets += sim.score.previous_set_scores.size()
		quick_sets += quick.size()
	print("same winner in %d of %d; sets per match: detailed %.2f, quick %.2f" % [agree, count,
		float(detailed_sets) / count, float(quick_sets) / count])
