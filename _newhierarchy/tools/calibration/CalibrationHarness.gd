class_name CalibrationHarness
extends RefCounted

## M10 calibration harness (report only). Plays seeded full matches between
## teams whose strength gap is set exactly, sums each match's MatchResult (M9)
## by gap, and formats a text report: side-out %, serve, attack and reception
## rates, rally length, where points come from, and the upset curve.
##
## There are no targets here and nothing fails: the report exists so each later
## chunk can show how it moved the numbers. M10b adds target bands.
##
## How a gap is made: both squads are generated from the match seed, then every
## rating of each squad is shifted by the same amount so that the stronger
## team's strength is exactly `gap` above the weaker's. Strength is the mean of
## the five skill ratings over the starting six (see team_strength). A uniform
## shift keeps each squad's internal balance, so the lineup choice is unchanged.
##
## Matches use common random numbers: match i plays the same two squads and the
## same simulation seed at every gap, only the shift differs. That keeps
## gap-to-gap differences from being swamped by squad-to-squad noise. The
## stronger team alternates between slot A and slot B with i.
##
## Not part of the simulation: it lives outside simulation/ and is run by
## run_calibration.gd, which prints the report.

const DEFAULT_GAPS: Array[float] = [0.0, 5.0, 10.0, 20.0, 30.0]
const DEFAULT_MATCHES_PER_GAP := 6
const LARGE_MATCHES_PER_GAP := 60
const DEFAULT_BASE_SEED := 10_000

## Ratings shifted to set a gap. `dump` moves with them since it is a skill too.
const SKILL_FIELDS: Array[StringName] = [&"serve", &"reception", &"block", &"set", &"spike"]
const SHIFTED_FIELDS: Array[StringName] = [&"serve", &"reception", &"block", &"set", &"spike", &"dump"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]

const TEAM_FIELDS: Array[StringName] = [
	&"points_won", &"serve_rallies", &"break_points", &"receive_rallies", &"side_outs",
	&"points_from_kills", &"points_from_aces", &"points_from_blocks",
	&"points_from_opponent_errors", &"points_from_penalties", &"points_unattributed", &"timeouts", &"substitutions",
	&"timeout_pre_receive_rallies", &"timeout_pre_side_outs",
	&"timeout_next_receive_rallies", &"timeout_next_side_outs",
	&"run_no_timeout_receive_rallies", &"run_no_timeout_side_outs",
	&"sanction_warnings", &"sanction_penalties", &"expulsions", &"disqualifications",
]
const PLAYER_FIELDS: Array[StringName] = [
	&"serve_attempts", &"aces", &"service_errors",
	&"reception_attempts", &"reception_perfect", &"reception_good", &"reception_poor", &"reception_errors",
	&"attack_attempts", &"kills", &"attack_errors", &"attacks_blocked",
	&"set_assists", &"setting_errors",
	&"block_solos", &"block_assists", &"blocking_errors", &"digs", &"jumps",
]

var gaps: Array[float] = DEFAULT_GAPS.duplicate()
var matches_per_gap: int = DEFAULT_MATCHES_PER_GAP
var base_seed: int = DEFAULT_BASE_SEED
## Hidden timeout effect for every match, in pp (M7c). 0 by default, so the
## report shows the "timeouts work" illusion with no real effect behind it.
var timeout_effect_pp: float = 0.0

## One GapTotals per entry of `gaps`, filled by run().
var totals: Array[GapTotals] = []
var elapsed_msec: int = 0


## Sums for every match played at one strength gap, kept per side (the
## stronger and the weaker team) rather than per slot.
class GapTotals:
	var gap: float = 0.0
	var matches: int = 0
	var strong_match_wins: int = 0
	var sets: int = 0
	var strong_sets: int = 0
	var rallies: int = 0
	var contacts: int = 0
	var rally_time: float = 0.0
	## Field name -> int, for TEAM_FIELDS and PLAYER_FIELDS.
	var strong: Dictionary = {}
	var weak: Dictionary = {}

	func _init(_gap: float = 0.0) -> void:
		gap = _gap
		for side in [strong, weak]:
			for field in TEAM_FIELDS + PLAYER_FIELDS:
				side[field] = 0

	## Adds one finished match. strong_slot is "a" or "b".
	func add(result: MatchResult, strong_slot: String) -> void:
		var weak_slot := "b" if strong_slot == "a" else "a"
		matches += 1
		if result.winner_slot == strong_slot:
			strong_match_wins += 1
		sets += result.set_scores.size()
		strong_sets += result.sets_won(strong_slot)
		rallies += result.total_rallies
		contacts += result.total_contacts
		rally_time += result.total_rally_time
		_add_team(strong, result.team(strong_slot))
		_add_team(weak, result.team(weak_slot))

	static func _add_team(side: Dictionary, stats: TeamMatchStats) -> void:
		for field in TEAM_FIELDS:
			side[field] += int(stats.get(field))
		for field in PLAYER_FIELDS:
			side[field] += stats.player_total(field)

	func both(field: StringName) -> int:
		return int(strong[field]) + int(weak[field])

	func upset_rate() -> float:
		return 1.0 - CalibrationHarness.ratio(strong_match_wins, matches)


## Sets the run up from command-line style arguments:
##   --large                 LARGE_MATCHES_PER_GAP matches per gap
##   --matches=N             N matches per gap
##   --gaps=0,5,10           strength gaps to play
##   --seed=N                base seed (match i uses base + i)
##   --timeout-effect=PP     hidden timeout effect in percentage points (default 0)
## Returns an error message, or "" when every argument was understood.
func configure(args: PackedStringArray) -> String:
	for arg in args:
		if arg == "--large":
			matches_per_gap = LARGE_MATCHES_PER_GAP
		elif arg.begins_with("--matches="):
			matches_per_gap = maxi(1, arg.get_slice("=", 1).to_int())
		elif arg.begins_with("--seed="):
			base_seed = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--timeout-effect="):
			timeout_effect_pp = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--gaps="):
			gaps.clear()
			for part in arg.get_slice("=", 1).split(",", false):
				gaps.append(absf(part.to_float()))
			if gaps.is_empty():
				return "--gaps needs at least one value"
		else:
			return "unknown argument: %s" % arg
	return ""

func match_count() -> int:
	return gaps.size() * matches_per_gap

## Plays every match. `progress` (optional) is called after each match with
## (matches done, matches total), so a caller can show progress.
func run(progress: Callable = Callable()) -> void:
	var started := Time.get_ticks_msec()
	totals.clear()
	var done := 0
	for gap in gaps:
		var gap_totals := GapTotals.new(gap)
		for match_index in range(matches_per_gap):
			var strong_slot := "a" if match_index % 2 == 0 else "b"
			gap_totals.add(play_match(gap, match_index, strong_slot), strong_slot)
			done += 1
			if progress.is_valid():
				progress.call(done, match_count())
		totals.append(gap_totals)
	elapsed_msec = Time.get_ticks_msec() - started

## Plays one seeded match with the given gap and returns its box score.
func play_match(gap: float, match_index: int, strong_slot: String) -> MatchResult:
	var match_seed := base_seed + match_index
	var team_rng := RandomNumberGenerator.new()
	team_rng.seed = match_seed
	var team_a := _make_team("A", team_rng)
	var team_b := _make_team("B", team_rng)
	var strong := team_a if strong_slot == "a" else team_b
	var weak := team_b if strong_slot == "a" else team_a
	set_strength_gap(strong, weak, gap)
	var sim := MatchSimulation.new(team_a, team_b, match_seed * 2 + 1)
	sim.record_detail = false  # the box score is all the report reads
	sim.timeout_effect = TimeoutEffectModel.with_effect(timeout_effect_pp)
	sim.play_match()
	return sim.build_match_result()

## Mean of the five skill ratings over the starting six.
static func team_strength(team: TeamData) -> float:
	var players: Array[AthleteData] = team.court_players if not team.court_players.is_empty() else team.match_players
	if players.is_empty():
		return 0.0
	var total := 0.0
	for athlete in players:
		for field in SKILL_FIELDS:
			total += float(athlete.get(field))
	return total / float(players.size() * SKILL_FIELDS.size())

## Shifts both squads about their common mean so strong is exactly `gap`
## above weak.
static func set_strength_gap(strong: TeamData, weak: TeamData, gap: float) -> void:
	var middle := (team_strength(strong) + team_strength(weak)) / 2.0
	_shift_squad(strong, middle + gap / 2.0 - team_strength(strong))
	_shift_squad(weak, middle - gap / 2.0 - team_strength(weak))

static func _shift_squad(team: TeamData, amount: float) -> void:
	for athlete in team.match_players:
		for field in SHIFTED_FIELDS:
			# AthleteData has a `set` rating that hides Object.set(), so index instead.
			athlete[field] = float(athlete[field]) + amount

static func _make_team(team_name: String, rng: RandomNumberGenerator) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	team.populate_squad(rng, NAMES, NAMES)
	return team

static func ratio(numerator: float, denominator: float) -> float:
	return numerator / denominator if denominator > 0.0 else 0.0


# --- report ---

func format_report() -> String:
	var total_matches := 0
	var total_rallies := 0
	for gap_totals in totals:
		total_matches += gap_totals.matches
		total_rallies += gap_totals.rallies
	var lines: Array[String] = []
	lines.append("FreeVolleyball calibration report (M10; the target bands are in tests/match/calibration_bands_test.gd)")
	lines.append("Matches: %d (%d per gap), rallies: %d, base seed %d, timeout effect %+.1f pp, %.1f s" % [
		total_matches, matches_per_gap, total_rallies, base_seed, timeout_effect_pp, elapsed_msec / 1000.0
	])
	lines.append("Gap = strength of the stronger team minus the weaker (mean skill rating of the starting six).")
	lines.append("S = stronger team, W = weaker team. Rates per serve, per attack or per reception.")

	lines.append("")
	lines.append(_header("Outcome"))
	lines.append(_row("Upset rate (W wins match)", func(t: GapTotals) -> String: return _pct(t.upset_rate())))
	lines.append(_row("  95% interval +/-", func(t: GapTotals) -> String:
		return _pct(1.96 * sqrt(t.upset_rate() * (1.0 - t.upset_rate()) / maxf(1.0, t.matches)))))
	lines.append(_row("W sets won", func(t: GapTotals) -> String: return _pct(ratio(t.sets - t.strong_sets, t.sets))))
	lines.append(_row("W points won", func(t: GapTotals) -> String:
		return _pct(ratio(t.weak[&"points_won"], t.both(&"points_won")))))
	lines.append(_row("Sets per match", func(t: GapTotals) -> String: return "%.2f" % ratio(t.sets, t.matches)))

	lines.append("")
	lines.append(_header("Side-out"))
	lines.append(_row("Side-out % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"side_outs"), t.both(&"receive_rallies")))))
	lines.append(_side_rows("Side-out %", &"side_outs", &"receive_rallies"))
	lines.append(_side_rows("Break-point %", &"break_points", &"serve_rallies"))

	lines.append("")
	lines.append(_header("Serve"))
	lines.append(_row("Ace % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"aces"), t.both(&"serve_attempts")))))
	lines.append(_row("Service error % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"service_errors"), t.both(&"serve_attempts")))))
	lines.append(_side_rows("Ace %", &"aces", &"serve_attempts"))
	lines.append(_side_rows("Service error %", &"service_errors", &"serve_attempts"))

	lines.append("")
	lines.append(_header("Reception"))
	for grade in [[&"reception_perfect", "Perfect"], [&"reception_good", "Good"],
			[&"reception_poor", "Poor"], [&"reception_errors", "Error"]]:
		var field: StringName = grade[0]
		lines.append(_row("%s %% (all)" % grade[1], func(t: GapTotals) -> String:
			return _pct(ratio(t.both(field), t.both(&"reception_attempts")))))

	lines.append("")
	lines.append(_header("Attack"))
	lines.append(_row("Kill % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"kills"), t.both(&"attack_attempts")))))
	lines.append(_row("Attack error % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"attack_errors"), t.both(&"attack_attempts")))))
	lines.append(_row("Blocked % (all)", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"attacks_blocked"), t.both(&"attack_attempts")))))
	lines.append(_side_rows("Kill %", &"kills", &"attack_attempts"))
	lines.append(_row("Attack eff. S / W", func(t: GapTotals) -> String:
		return "%s / %s" % [_three(_efficiency(t.strong)), _three(_efficiency(t.weak))]))
	lines.append(_row("Attacks per rally", func(t: GapTotals) -> String:
		return "%.2f" % ratio(t.both(&"attack_attempts"), t.rallies)))
	lines.append(_row("Digs per rally", func(t: GapTotals) -> String:
		return "%.2f" % ratio(t.both(&"digs"), t.rallies)))

	lines.append("")
	lines.append(_header("Other errors (per set, both teams)"))
	lines.append(_row("Blocking errors", func(t: GapTotals) -> String:
		return "%.2f" % ratio(t.both(&"blocking_errors"), t.sets)))
	lines.append(_row("Setting errors", func(t: GapTotals) -> String:
		return "%.2f" % ratio(t.both(&"setting_errors"), t.sets)))
	lines.append(_row("Max-effort jumps S / W", func(t: GapTotals) -> String:
		return "%.0f / %.0f" % [ratio(t.strong[&"jumps"], t.sets), ratio(t.weak[&"jumps"], t.sets)]))

	lines.append("")
	lines.append(_header("Rally length"))
	lines.append(_row("Rallies per match", func(t: GapTotals) -> String: return "%.1f" % ratio(t.rallies, t.matches)))
	lines.append(_row("Contacts per rally", func(t: GapTotals) -> String: return "%.2f" % ratio(t.contacts, t.rallies)))
	lines.append(_row("Ball time per rally (s)", func(t: GapTotals) -> String: return "%.2f" % ratio(t.rally_time, t.rallies)))

	lines.append("")
	lines.append(_header("Bench (per team per set)"))
	lines.append(_row("Timeouts S / W", func(t: GapTotals) -> String:
		return "%.2f / %.2f" % [ratio(t.strong[&"timeouts"], t.sets), ratio(t.weak[&"timeouts"], t.sets)]))
	lines.append(_row("Substitutions S / W", func(t: GapTotals) -> String:
		return "%.2f / %.2f" % [ratio(t.strong[&"substitutions"], t.sets), ratio(t.weak[&"substitutions"], t.sets)]))
	lines.append(_row("Sanctions per match (P6)", func(t: GapTotals) -> String:
		return "%.2f" % ratio(t.both(&"sanction_warnings") + t.both(&"sanction_penalties")
			+ t.both(&"expulsions") + t.both(&"disqualifications"), t.matches)))

	lines.append("")
	lines.append(_header("Timeouts (side-out of the calling team)"))
	lines.append(_row("Last 4 receives before", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"timeout_pre_side_outs"), t.both(&"timeout_pre_receive_rallies")))))
	lines.append(_row("Next receive after", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"timeout_next_side_outs"), t.both(&"timeout_next_receive_rallies")))))
	lines.append(_row("  (rallies)", func(t: GapTotals) -> String:
		return str(t.both(&"timeout_next_receive_rallies"))))
	lines.append(_row("Run of 3+, no timeout", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"run_no_timeout_side_outs"), t.both(&"run_no_timeout_receive_rallies")))))
	lines.append(_row("All receives", func(t: GapTotals) -> String:
		return _pct(ratio(t.both(&"side_outs"), t.both(&"receive_rallies")))))

	lines.append("")
	lines.append(_header("Point sources (% of points)"))
	for source in [[&"points_from_kills", "Kills"], [&"points_from_aces", "Aces"],
			[&"points_from_blocks", "Blocks"], [&"points_from_opponent_errors", "Opponent errors"],
			[&"points_unattributed", "Unattributed"]]:
		var field: StringName = source[0]
		lines.append(_row(source[1], func(t: GapTotals) -> String:
			return _pct(ratio(t.both(field), t.both(&"points_won")))))

	lines.append("")
	lines.append("Upset curve (weaker team's match wins against gap)")
	for gap_totals in totals:
		var rate := gap_totals.upset_rate()
		lines.append("  gap %5.1f  %-50s %s  (%d/%d)" % [
			gap_totals.gap, "#".repeat(roundi(rate * 50.0)), _pct(rate),
			gap_totals.matches - gap_totals.strong_match_wins, gap_totals.matches
		])
	return "\n".join(lines)

const LABEL_WIDTH := 28
const COLUMN_WIDTH := 15

func _header(title: String) -> String:
	var text := "%-*s" % [LABEL_WIDTH, title]
	for gap_totals in totals:
		text += "%*s" % [COLUMN_WIDTH, "gap %.0f" % gap_totals.gap]
	return text + "\n" + "-".repeat(LABEL_WIDTH + COLUMN_WIDTH * totals.size())

func _row(label: String, value: Callable) -> String:
	var text := "%-*s" % [LABEL_WIDTH, label]
	for gap_totals in totals:
		text += "%*s" % [COLUMN_WIDTH, value.call(gap_totals)]
	return text

## One row with "S / W" values of numerator / denominator.
func _side_rows(label: String, numerator: StringName, denominator: StringName) -> String:
	return _row(label + " S / W", func(t: GapTotals) -> String:
		return "%s / %s" % [
			_pct(ratio(t.strong[numerator], t.strong[denominator]), 0),
			_pct(ratio(t.weak[numerator], t.weak[denominator]), 0),
		])

static func _efficiency(side: Dictionary) -> float:
	return ratio(int(side[&"kills"]) - int(side[&"attack_errors"]) - int(side[&"attacks_blocked"]),
		int(side[&"attack_attempts"]))

static func _pct(rate: float, decimals: int = 1) -> String:
	return ("%.*f%%" % [decimals, rate * 100.0])

static func _three(rate: float) -> String:
	return ("%.3f" % rate).replace("0.", ".")
