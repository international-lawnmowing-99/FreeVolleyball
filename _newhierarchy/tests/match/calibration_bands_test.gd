extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M10b: the match engine stays inside real-world bands. Evenly matched teams should look
## like elite men's volleyball (side-out about 65-70 %, kills about half of attacks, blocks
## and aces about a tenth of points or less), and as the gap grows the weaker team's
## side-out falls but stays high, since receiving is an advantage. The bands are wide
## enough for a short seeded run; tools/calibration/run_calibration.gd prints the full
## report. When a change moves a number outside its band, tune the engine back rather than
## widening the band, unless the real-world figure was wrong.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_even_teams_play_like_elite_volleyball", "test_a_big_gap_favours_the_stronger_team"]

const PARALLEL_TESTS := true
const MATCHES := 6

## Rate -> [low, high], for evenly matched teams.
const EVEN_BANDS := {
	"side_out": [0.60, 0.71],
	"kill": [0.40, 0.55],
	"attack_error": [0.06, 0.14],
	"blocked": [0.07, 0.15],
	"ace": [0.03, 0.10],
	"service_error": [0.09, 0.19],
	"reception_error": [0.02, 0.09],
	"block_points": [0.08, 0.17],
}

func test_even_teams_play_like_elite_volleyball() -> void:
	var totals := _play(0.0)
	var rates := {
		"side_out": CalibrationHarness.ratio(totals.both(&"side_outs"), totals.both(&"receive_rallies")),
		"kill": CalibrationHarness.ratio(totals.both(&"kills"), totals.both(&"attack_attempts")),
		"attack_error": CalibrationHarness.ratio(totals.both(&"attack_errors"), totals.both(&"attack_attempts")),
		"blocked": CalibrationHarness.ratio(totals.both(&"attacks_blocked"), totals.both(&"attack_attempts")),
		"ace": CalibrationHarness.ratio(totals.both(&"aces"), totals.both(&"serve_attempts")),
		"service_error": CalibrationHarness.ratio(totals.both(&"service_errors"), totals.both(&"serve_attempts")),
		"reception_error": CalibrationHarness.ratio(totals.both(&"reception_errors"), totals.both(&"reception_attempts")),
		"block_points": CalibrationHarness.ratio(totals.both(&"points_from_blocks"), totals.both(&"points_won")),
	}
	for key in EVEN_BANDS:
		var band: Array = EVEN_BANDS[key]
		var rate: float = rates[key]
		check(rate >= band[0] and rate <= band[1], "%s %.1f %% is outside %.0f-%.0f %%" % [key, rate * 100.0,
			band[0] * 100.0, band[1] * 100.0])

func test_a_big_gap_favours_the_stronger_team() -> void:
	var totals := _play(20.0)
	var strong_side_out := CalibrationHarness.ratio(totals.strong[&"side_outs"], totals.strong[&"receive_rallies"])
	var weak_side_out := CalibrationHarness.ratio(totals.weak[&"side_outs"], totals.weak[&"receive_rallies"])
	var weak_points := CalibrationHarness.ratio(totals.weak[&"points_won"], totals.both(&"points_won"))
	check(strong_side_out > weak_side_out + 0.05, "the stronger team sides out more (%.2f against %.2f)" % [strong_side_out, weak_side_out])
	check(weak_side_out >= 0.48, "the weaker team still sides out about half the time (%.2f)" % weak_side_out)
	check(weak_points >= 0.38 and weak_points <= 0.48, "the weaker team wins 38-48 %% of points (%.2f)" % weak_points)
	check(totals.upset_rate() <= 0.34, "upsets are rare at a 20-point gap (%.2f)" % totals.upset_rate())

func _play(gap: float) -> CalibrationHarness.GapTotals:
	var harness := CalibrationHarness.new()
	harness.configure(PackedStringArray(["--matches=%d" % MATCHES, "--gaps=%s" % str(gap)]))
	harness.run()
	return harness.totals[0]
