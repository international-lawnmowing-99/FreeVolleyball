extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M11b: the quick model's box scores (QuickMatchStats). They must reconcile with the score
## the quick model decides, look like the detailed engine by role (M10b's bands), follow
## the players' ratings, and reach the scouts from quick-model matches.

const MATCHES := 40

var _even: Array = []

func test_the_box_score_is_the_same_match() -> void:
	var pair := _pair(3, 0.0)
	for seed_value in range(8):
		var result := QuickMatchModel.play_result(pair[0], pair[1], RulesProfile.new(), seed_value)
		check_eq(Array(result.set_scores), QuickMatchModel.play(pair[0], pair[1], RulesProfile.new(), seed_value),
			"the same set scores as play() for seed %d" % seed_value)
		check_eq(QuickMatchModel.play_result(pair[0], pair[1], RulesProfile.new(), seed_value).team_a.player_total(&"kills"),
			result.team_a.player_total(&"kills"), "deterministic")
		var points := 0
		for set_score in result.set_scores:
			points += set_score.x + set_score.y
		check_eq(result.total_rallies, points, "a rally per point")
		check_eq(result.team_a.player_total(&"serve_attempts") + result.team_b.player_total(&"serve_attempts"), points, "a serve per rally")
		check(result.winner_slot in ["a", "b"], "a winner")
		for slot in ["a", "b"]:
			var team := result.team(slot)
			var other := result.opponent(slot)
			var won := 0
			for set_score in result.set_scores:
				won += set_score.x if slot == "a" else set_score.y
			check_eq(team.points_won, won, "points match the score")
			check_eq(team.points_from_kills + team.points_from_aces + team.points_from_blocks
				+ team.points_from_opponent_errors + team.points_unattributed, team.points_won, "every point has a cause")
			check_eq(team.points_from_aces, team.player_total(&"aces"), "aces")
			check_eq(team.points_from_kills, team.player_total(&"kills"), "kills")
			check_eq(team.points_from_opponent_errors, other.player_total(&"service_errors") + other.player_total(&"attack_errors")
				+ other.player_total(&"blocking_errors") + other.player_total(&"setting_errors"), "the opponents' errors")
			check_eq(team.side_outs + other.break_points, other.serve_rallies, "side-outs and break points")

func test_even_teams_fall_in_the_detailed_engines_bands() -> void:
	var totals := _totals(_even_results())
	var rates := {
		"kill": _r(totals, &"kills", &"attack_attempts"),
		"attack_error": _r(totals, &"attack_errors", &"attack_attempts"),
		"blocked": _r(totals, &"attacks_blocked", &"attack_attempts"),
		"ace": _r(totals, &"aces", &"serve_attempts"),
		"service_error": _r(totals, &"service_errors", &"serve_attempts"),
		"reception_error": _r(totals, &"reception_errors", &"reception_attempts"),
	}
	for key in rates:
		var band: Array = load("res://_newhierarchy/tests/match/calibration_bands_test.gd").EVEN_BANDS[key]
		check(rates[key] >= band[0] and rates[key] <= band[1], "%s %.1f %% is outside %.0f-%.0f %%" % [key, rates[key] * 100.0,
			band[0] * 100.0, band[1] * 100.0])
	var good := float(totals[&"reception_perfect"] + totals[&"reception_good"]) / float(totals[&"reception_attempts"])
	check(good > 0.72 and good < 0.92, "most receptions are perfect or good (%.2f)" % good)

func test_roles_play_their_part() -> void:
	var by_role := {}
	for entry in _even_results():
		var result: MatchResult = entry[0]
		var roles: Dictionary = entry[1]
		for slot in ["a", "b"]:
			for line in result.team(slot).players:
				var role: String = roles.get(line.athlete_id, "bench")
				if not by_role.has(role):
					by_role[role] = PlayerMatchStats.new()
				(by_role[role] as PlayerMatchStats).add(line)
	var setter: PlayerMatchStats = by_role["setter"]
	var libero: PlayerMatchStats = by_role["libero"]
	var outside: PlayerMatchStats = by_role["outside"]
	var middle: PlayerMatchStats = by_role["middle"]
	var assists := 0
	var receptions := 0
	var attacks := 0
	for role in by_role:
		assists += (by_role[role] as PlayerMatchStats).set_assists
		receptions += (by_role[role] as PlayerMatchStats).reception_attempts
		attacks += (by_role[role] as PlayerMatchStats).attack_attempts
	check(setter.set_assists > 0.8 * assists, "the setter makes most assists")
	check_eq(libero.attack_attempts, 0, "the libero never attacks")
	check_eq(libero.serve_attempts, 0, "nor serves")
	check(libero.reception_attempts + outside.reception_attempts > 0.75 * receptions, "the libero and outsides pass")
	check_eq(middle.reception_attempts, 0, "middles don't pass")
	check(outside.attack_attempts > 0.45 * attacks, "outsides attack most")
	check(middle.kill_rate() > outside.kill_rate(), "middles kill more often (quicks)")
	check(middle.total_blocks() > outside.total_blocks() / 2.0, "middles block more each")

func test_ratings_show_in_the_box_score() -> void:
	var strong := PlayerMatchStats.new()
	var weak := PlayerMatchStats.new()
	for i in range(MATCHES / 2):
		var strong_slot := "a" if i % 2 == 0 else "b"
		var pair := _pair(500 + i, 20.0, strong_slot)
		var result := QuickMatchModel.play_result(pair[0], pair[1], RulesProfile.new(), i)
		for line in result.team(strong_slot).players:
			strong.add(line)
		for line in result.opponent(strong_slot).players:
			weak.add(line)
	check(strong.kill_rate() > weak.kill_rate() + 0.05, "the stronger team kills more (%.2f against %.2f)" % [strong.kill_rate(), weak.kill_rate()])
	check(float(strong.service_errors) / strong.serve_attempts < float(weak.service_errors) / weak.serve_attempts, "and misses fewer serves")
	check(strong.reception_rating() > weak.reception_rating(), "and passes better")
	check(weak.kill_rate() > 0.3, "the weaker team still kills (%.2f)" % weak.kill_rate())
	check(weak.setting_errors > strong.setting_errors, "and the weaker team's sets go wrong more often (%d against %d)"
		% [weak.setting_errors, strong.setting_errors])

func test_scouted_clubs_play_quick_and_still_count() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT", "ANT"])
	world.generation_settings.scale = 0.3
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	SimulationDirector.new().generate_game_world(world, rng)
	world.leagues_by_nation["VAT"][0].clubs[0].team.is_human = true
	var ant: Array = world.leagues_by_nation["ANT"][0].clubs
	var counted := []
	var on_quick := func(home: String, away: String, key: String, result: MatchResult) -> void:
		counted.append([home, away, key, result])
	var policy := SeasonRunner.policy_play(world, 4, {ant[0].id: true}, Callable(), on_quick)
	var quick := SeasonRunner.quick_play(world, 4)
	check_eq(policy.call(ant[0].id, ant[1].id, "k1"), quick.call(ant[0].id, ant[1].id, "k1"), "a scouted club's league stays quick")
	check_eq(counted.size(), 1, "and its match has a box score")
	var lines := Scouting.lines_from(counted[0][3])
	check(ant[0].team.court_players.all(func(a: AthleteData) -> bool: return lines.has(a.athlete_id)), "for every starter")
	policy.call(world.leagues_by_nation["VAT"][0].clubs[1].id, ant[1].id, "k2")
	check_eq(counted.size(), 1, "unscouted matches count nothing")

# --- helpers ---

## [MatchResult, athlete id -> role] for MATCHES even matches, played once per file.
func _even_results() -> Array:
	if _even.is_empty():
		for i in range(MATCHES):
			var pair := _pair(100 + i, 0.0)
			var roles := {}
			for team in pair:
				var six: Array = team.court_players.duplicate()
				var six_roles := QuickMatchStats.roles_of(team, six)
				for j in range(6):
					roles[six[j].athlete_id] = six_roles[j]
				var libero := QuickMatchStats.libero_of(team, RulesProfile.new())
				if libero != null:
					roles[libero.athlete_id] = "libero"
			_even.append([QuickMatchModel.play_result(pair[0], pair[1], RulesProfile.new(), i), roles])
	return _even

## The M10 harness's two squads, `gap` apart, with athlete ids.
static func _pair(seed_value: int, gap: float, strong_slot: String = "a") -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pair: Array = []
	for side in ["A", "B"]:
		var team := TeamData.new()
		team.team_name = side
		team.populate_squad(rng, CalibrationHarness.NAMES, CalibrationHarness.NAMES)
		for i in range(team.match_players.size()):
			team.match_players[i].athlete_id = "%s%02d" % [side, i]
		pair.append(team)
	CalibrationHarness.set_strength_gap(pair[0] if strong_slot == "a" else pair[1], pair[1] if strong_slot == "a" else pair[0], gap)
	for team in pair:
		team.select_starting_lineup()
	return pair

static func _totals(entries: Array) -> Dictionary:
	var sum := PlayerMatchStats.new()
	for entry in entries:
		for slot in ["a", "b"]:
			for line in (entry[0] as MatchResult).team(slot).players:
				sum.add(line)
	var totals := {}
	for field in [&"kills", &"attack_attempts", &"attack_errors", &"attacks_blocked", &"aces", &"serve_attempts",
			&"service_errors", &"reception_errors", &"reception_attempts", &"reception_perfect", &"reception_good"]:
		totals[field] = int(sum.get(field))
	return totals

static func _r(totals: Dictionary, numerator: StringName, denominator: StringName) -> float:
	return float(totals[numerator]) / maxf(float(totals[denominator]), 1.0)
