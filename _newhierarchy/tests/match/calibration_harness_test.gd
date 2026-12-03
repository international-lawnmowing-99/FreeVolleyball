extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M10: smoke test of the calibration harness. The real report is run by
## tools/calibration/run_calibration.gd; this plays one match only.

## Each test builds its own world or matches, so the runner may run them in parallel.
const PARALLEL_TESTS := true

func test_strength_gap_is_set_exactly() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var strong := CalibrationHarness._make_team("S", rng)
	var weak := CalibrationHarness._make_team("W", rng)
	var lineup_before := strong.court_players.duplicate()
	CalibrationHarness.set_strength_gap(strong, weak, 12.0)
	check(is_equal_approx(CalibrationHarness.team_strength(strong) - CalibrationHarness.team_strength(weak), 12.0),
		"gap is exact")
	check_eq(strong.court_players, lineup_before, "shift leaves the lineup alone")

func test_configure_parses_flags() -> void:
	var harness := CalibrationHarness.new()
	check_eq(harness.configure(PackedStringArray(["--matches=3", "--gaps=0,7.5", "--seed=9"])), "", "valid args")
	check_eq(harness.match_count(), 6, "3 matches x 2 gaps")
	check_eq(harness.base_seed, 9, "seed")
	check(harness.configure(PackedStringArray(["--bogus"])) != "", "unknown flag rejected")
	var large := CalibrationHarness.new()
	large.configure(PackedStringArray(["--large"]))
	check_eq(large.matches_per_gap, CalibrationHarness.LARGE_MATCHES_PER_GAP, "--large")

func test_one_match_report() -> void:
	var harness := CalibrationHarness.new()
	harness.configure(PackedStringArray(["--matches=1", "--gaps=10"]))
	harness.run()
	if not check_eq(harness.totals.size(), 1, "one gap"):
		return
	var totals: CalibrationHarness.GapTotals = harness.totals[0]
	check_eq(totals.matches, 1, "one match")
	check(totals.rallies > 0 and totals.contacts >= totals.rallies, "every rally has a contact")
	check_eq(totals.both(&"side_outs") + totals.both(&"break_points"), totals.rallies, "phases cover rallies")
	var report := harness.format_report()
	check(report.contains("Matches: 1 (1 per gap)"), "report says how many matches")
	check(report.contains("Upset curve"), "upset curve")

## Every integer box-score field must be summed by the harness, so a new stat
## (like M2b's blocking_errors) can't be silently left out of the report.
func test_harness_sums_every_box_score_field() -> void:
	for pair in [[TeamMatchStats.new(), CalibrationHarness.TEAM_FIELDS],
			[PlayerMatchStats.new(), CalibrationHarness.PLAYER_FIELDS]]:
		var stats: Object = pair[0]
		var listed: Array[StringName] = pair[1]
		for property in stats.get_property_list():
			if property["type"] == TYPE_INT and property["usage"] & PROPERTY_USAGE_STORAGE:
				check(listed.has(StringName(property["name"])),
					"%s.%s is not in the calibration harness" % [stats.get_script().get_global_name(), property["name"]])
