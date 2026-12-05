extends SceneTree

## M11b: compares the quick model's box scores (QuickMatchStats) with the detailed engine's,
## by role and strength gap. Plays the M10 harness's pairings both ways and prints per-role
## rates side by side: kill %, attack errors and blocked, attacks per set, aces and service
## errors, reception grades, blocks, digs, assists and setting errors per set.
##
##   godot --headless -s res://_newhierarchy/tools/calibration/quick_stats.gd -- --matches=8 --gaps=0,20
##   godot --headless -s res://_newhierarchy/tools/calibration/quick_stats.gd -- --quick-only --matches=200

const ROLES: Array[String] = ["setter", "opposite", "middle", "outside", "libero", "bench"]

func _initialize() -> void:
	var matches := 8
	var gaps: Array[float] = [0.0, 20.0]
	var quick_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.get_slice("=", 1))
		elif arg.begins_with("--gaps="):
			gaps.clear()
			for part in arg.get_slice("=", 1).split(",", false):
				gaps.append(part.to_float())
		elif arg == "--quick-only":
			quick_only = true
	for gap in gaps:
		var report := compare(matches, gap, 20000, quick_only)
		print(format(report, gap, matches))
	quit(0)

## {"detailed": {side: {role: totals}}, "quick": ...}, sides "strong" and "weak".
static func compare(matches: int, gap: float, base_seed: int, quick_only: bool = false) -> Dictionary:
	var report := {"detailed": _empty(), "quick": _empty()}
	for i in range(matches):
		var strong_slot := "a" if i % 2 == 0 else "b"
		var pair := teams(base_seed + i, gap, strong_slot)
		var roles := _roles(pair)
		var rules := RulesProfile.new()
		if not quick_only:
			var sim := MatchSimulation.new(pair[0], pair[1], (base_seed + i) * 2 + 1, null, rules)
			sim.record_detail = false
			sim.play_match()
			_add(report["detailed"], sim.build_match_result(), roles, strong_slot)
		_add(report["quick"], QuickMatchModel.play_result(pair[0], pair[1], rules, (base_seed + i) * 2 + 1), roles, strong_slot)
	return report

## The harness's two squads, `gap` apart, with ids so their lines don't merge.
static func teams(seed_value: int, gap: float, strong_slot: String) -> Array:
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
	var strong: TeamData = pair[0] if strong_slot == "a" else pair[1]
	var weak: TeamData = pair[1] if strong_slot == "a" else pair[0]
	CalibrationHarness.set_strength_gap(strong, weak, gap)
	for team in pair:
		team.select_starting_lineup()
	return pair

## Athlete id -> role, from the starting sixes as QuickMatchStats reads them.
static func _roles(pair: Array) -> Dictionary:
	var roles := {}
	for team in pair:
		var six: Array = team.court_players.duplicate()
		var six_roles := QuickMatchStats.roles_of(team, six)
		for i in range(6):
			roles[six[i].athlete_id] = six_roles[i]
		var libero := QuickMatchStats.libero_of(team, RulesProfile.new())
		if libero != null:
			roles[libero.athlete_id] = "libero"
	return roles

static func _empty() -> Dictionary:
	var sides := {}
	for side in ["strong", "weak"]:
		sides[side] = {"sets": 0, "points": 0, "receive": 0, "side_outs": 0, "wins": 0}
		for role in ROLES:
			sides[side][role] = PlayerMatchStats.new()
	return sides

static func _add(totals: Dictionary, result: MatchResult, roles: Dictionary, strong_slot: String) -> void:
	for slot in ["a", "b"]:
		var side: Dictionary = totals["strong" if slot == strong_slot else "weak"]
		side["sets"] = int(side["sets"]) + result.set_scores.size()
		side["points"] = int(side["points"]) + result.team(slot).points_won
		side["receive"] = int(side["receive"]) + result.team(slot).receive_rallies
		side["side_outs"] = int(side["side_outs"]) + result.team(slot).side_outs
		side["wins"] = int(side["wins"]) + (1 if result.winner_slot == slot else 0)
		for line in result.team(slot).players:
			(side[roles.get(line.athlete_id, "bench")] as PlayerMatchStats).add(line)

static func format(report: Dictionary, gap: float, matches: int) -> String:
	var out: Array[String] = ["", "=== gap %.0f, %d matches: detailed | quick ===" % [gap, matches]]
	for side in ["strong", "weak"]:
		var d: Dictionary = report["detailed"][side]
		var q: Dictionary = report["quick"][side]
		var dp := maxi(int(d["points"]) + int(report["detailed"]["strong" if side == "weak" else "weak"]["points"]), 1)
		var qp := maxi(int(q["points"]) + int(report["quick"]["strong" if side == "weak" else "weak"]["points"]), 1)
		out.append("%-6s side-out %s  point share %s  matches won %d|%d" % [side,
			_pair(_r(d["side_outs"], d["receive"]), _r(q["side_outs"], q["receive"]), true),
			_pair(float(d["points"]) / dp, float(q["points"]) / qp, true), d["wins"], q["wins"]])
	out.append("%-6s %-8s %13s %13s %13s %13s %13s %13s %13s %13s %13s %13s" % ["side", "role", "att/set", "kill%",
		"err%", "blk'd%", "ace%", "serr%", "rec/set", "perf+good%", "recerr%", "blk/set"])
	for side in ["strong", "weak"]:
		for role in ROLES:
			var d: PlayerMatchStats = report["detailed"][side][role]
			var q: PlayerMatchStats = report["quick"][side][role]
			var ds := maxi(int(report["detailed"][side]["sets"]), 1)
			var qs := maxi(int(report["quick"][side]["sets"]), 1)
			out.append("%-6s %-8s %13s %13s %13s %13s %13s %13s %13s %13s %13s %13s" % [side, role,
				_pair(d.attack_attempts / float(ds), q.attack_attempts / float(qs)),
				_pair(_r(d.kills, d.attack_attempts), _r(q.kills, q.attack_attempts), true),
				_pair(_r(d.attack_errors, d.attack_attempts), _r(q.attack_errors, q.attack_attempts), true),
				_pair(_r(d.attacks_blocked, d.attack_attempts), _r(q.attacks_blocked, q.attack_attempts), true),
				_pair(_r(d.aces, d.serve_attempts), _r(q.aces, q.serve_attempts), true),
				_pair(_r(d.service_errors, d.serve_attempts), _r(q.service_errors, q.serve_attempts), true),
				_pair(d.reception_attempts / float(ds), q.reception_attempts / float(qs)),
				_pair(_r(d.reception_perfect + d.reception_good, d.reception_attempts), _r(q.reception_perfect + q.reception_good, q.reception_attempts), true),
				_pair(_r(d.reception_errors, d.reception_attempts), _r(q.reception_errors, q.reception_attempts), true),
				_pair(d.total_blocks() / ds, q.total_blocks() / qs)])
	out.append("%-6s %-8s %13s %13s %13s %13s" % ["side", "role", "digs/set", "assists/set", "perfect%", "set err/set"])
	for side in ["strong", "weak"]:
		for role in ROLES:
			var d: PlayerMatchStats = report["detailed"][side][role]
			var q: PlayerMatchStats = report["quick"][side][role]
			var ds := maxi(int(report["detailed"][side]["sets"]), 1)
			var qs := maxi(int(report["quick"][side]["sets"]), 1)
			out.append("%-6s %-8s %13s %13s %13s %13s" % [side, role, _pair(d.digs / float(ds), q.digs / float(qs)),
				_pair(d.set_assists / float(ds), q.set_assists / float(qs)),
				_pair(_r(d.reception_perfect, d.reception_attempts), _r(q.reception_perfect, q.reception_attempts), true),
				_pair(d.setting_errors / float(ds), q.setting_errors / float(qs))])
	return "\n".join(out)

static func _r(numerator: int, denominator: int) -> float:
	return float(numerator) / denominator if denominator > 0 else 0.0

static func _pair(detailed: float, quick: float, percent: bool = false) -> String:
	if percent:
		return "%5.1f|%5.1f" % [detailed * 100.0, quick * 100.0]
	return "%5.2f|%5.2f" % [detailed, quick]
