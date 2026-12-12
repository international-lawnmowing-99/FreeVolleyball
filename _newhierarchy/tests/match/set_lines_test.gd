extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false) on a short format: the tests
# read only the box score.

## M9.1: per-set box-score lines. Each set's line holds that set's counts, the match totals
## are their sum, both match models fill them, and they survive a save.

const Fixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const QuickStatsTest := preload("res://_newhierarchy/tests/match/quick_stats_test.gd")

var _detailed: MatchResult

func test_every_count_field_is_listed() -> void:
	for pair in [[PlayerMatchStats.new(), PlayerMatchStats.COUNT_FIELDS], [TeamMatchStats.new(), TeamMatchStats.COUNT_FIELDS]]:
		for property in (pair[0] as Object).get_property_list():
			if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or property["type"] != TYPE_INT:
				continue
			var field := StringName(property["name"])
			check((pair[1] as Array).has(field) or MatchResult.MATCH_ONLY_FIELDS.has(field),
				"%s is a count the set lines leave out" % field)

func test_detailed_match_totals_are_the_sum_of_its_sets() -> void:
	var result := _detailed_result()
	check_eq(result.schema_version, MatchResult.SCHEMA_VERSION, "a version 2 result")
	check_eq(result.set_lines.size(), result.set_scores.size(), "a line per set")
	_check_sums(result)
	for line in result.set_lines:
		var score: Vector2i = result.set_scores[line.set_number - 1]
		check_eq(line.set_scores, [score] as Array[Vector2i], "set %d's line carries its score" % line.set_number)
		check_eq([line.team_a.points_won, line.team_b.points_won], [score.x, score.y], "set %d's points" % line.set_number)
		check_eq(line.team_a.team_name, result.team_a.team_name, "team names on the line")

func test_quick_match_totals_are_the_sum_of_its_sets() -> void:
	var pair := QuickStatsTest._pair(5, 10.0)
	for seed_value in range(4):
		var result := QuickMatchModel.play_result(pair[0], pair[1], RulesProfile.new(), seed_value)
		check_eq(result.set_lines.size(), result.set_scores.size(), "a line per set (seed %d)" % seed_value)
		_check_sums(result)
		for line in result.set_lines:
			var score: Vector2i = result.set_scores[line.set_number - 1]
			check_eq([line.team_a.points_won, line.team_b.points_won], [score.x, score.y], "set %d's points" % line.set_number)
		check_eq(Array(result.set_scores), QuickMatchModel.play(pair[0], pair[1], RulesProfile.new(), seed_value),
			"the same match as without statistics")

## Rallies, commands and penalties go to the set they carry; a timeout called before a
## set's first rally is that set's.
func test_hand_built_records_go_to_their_set() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally(1, "a", "a", [_ev("serve", "a1", "a"), _ev("receive", "b1", "b", {"reception_grade": "error"})]))
	recorder.record_command_event({"type": "timeout", "team": "b", "applied": true, "set": 1})
	recorder.record_rally(_rally(1, "a", "b", [_ev("serve", "a1", "a", {"terminal": true})]))
	recorder.record_command_event({"type": "timeout", "team": "a", "applied": true, "set": 2})
	recorder.record_rally(_rally(2, "b", "b", [_ev("serve", "b2", "b"), _ev("receive", "a2", "a", {"reception_grade": "error"})]))
	recorder.record_penalty_point("a", 2)
	var result := recorder.finish({"previous_set_scores": [{"a": 1, "b": 1}], "sets_won": {"a": 0, "b": 1}})
	check_eq(result.set_lines.size(), 2, "two sets")
	var first := result.set_line(1)
	var second := result.set_line(2)
	check_eq([first.team_a.points_won, first.team_b.points_won], [1, 1], "set 1's points")
	check_eq([second.team_a.points_won, second.team_b.points_won], [1, 1], "set 2's points, the penalty included")
	check_eq([first.team_b.timeouts, second.team_a.timeouts, second.team_b.timeouts], [1, 1, 0], "timeouts by set")
	check_eq(first.team_a.player_for("a1").aces, 1, "set 1's ace")
	check_eq(first.team_a.player_for("a1").service_errors, 1, "set 1's service error")
	check_eq(second.team_a.player_for("a1"), null, "a player with nothing in a set has no line there")
	check_eq(second.team_b.player_for("b2").aces, 1, "set 2's ace")
	check_eq(second.team_a.points_from_penalties, 1, "set 2's penalty point")
	check_eq(first.set_scores, [Vector2i(1, 1)] as Array[Vector2i], "a finished set's score")
	check(second.set_scores.is_empty(), "no score yet for the set being played")
	_check_sums(result)

## Building the result again during a match (the live Stats view) brings the open set up
## to date without adding lines.
func test_the_open_set_refreshes() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally(1, "a", "a", [_ev("serve", "a1", "a"), _ev("receive", "b1", "b", {"reception_grade": "error"})]))
	recorder.finish({})
	recorder.record_rally(_rally(1, "a", "a", [_ev("serve", "a1", "a"), _ev("receive", "b1", "b", {"reception_grade": "error"})]))
	var result := recorder.finish({})
	check_eq(result.set_lines.size(), 1, "one line")
	check_eq(result.set_line(1).team_a.player_for("a1").aces, 2, "both aces in it")

func test_set_lines_survive_a_save_and_old_results_still_load() -> void:
	var path := "user://m9_1_set_lines_test.tres"
	check_eq(ResourceSaver.save(_detailed_result(), path), OK, "save")
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MatchResult
	if check_not_null(loaded, "load"):
		check_eq(loaded.schema_version, MatchResult.SCHEMA_VERSION, "version survives")
		check_eq(loaded.set_lines.size(), _detailed_result().set_lines.size(), "set lines survive")
		_check_sums(loaded)
	# A version 1 result (match totals only, no version field saved) loads as version 1.
	var old := MatchStatsRecorder.new()
	old.result.team_a.points_won = 3
	old.result.schema_version = 1
	check_eq(ResourceSaver.save(old.result, path), OK, "save an old-style result")
	var text := FileAccess.get_file_as_string(path)
	check(not text.contains("schema_version"), "a default version isn't written, as before M9.1")
	var reloaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MatchResult
	if check_not_null(reloaded, "load the old-style result"):
		check_eq([reloaded.schema_version, reloaded.set_lines.size(), reloaded.team_a.points_won], [1, 0, 3], "loads as version 1")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_the_box_score_filters_by_set() -> void:
	var view := BoxScoreView.new()
	var result := _detailed_result()
	view.show_result(result)
	check(view.filter.visible, "the filter shows")
	check_eq(view.filter.get_child_count(), result.set_lines.size() + 1, "All and a button per set")
	check_eq(view.table.get_root().get_child(0).get_text(0), "%s: %d points" % [result.team_a.team_name, result.team_a.points_won], "All")
	view.select_set(2)
	check_eq(view.table.get_root().get_child(0).get_text(0), "%s: %d points" % [result.team_a.team_name, result.set_scores[1].x], "set 2")
	check((view.filter.get_child(2) as Button).button_pressed and not (view.filter.get_child(0) as Button).button_pressed, "set 2 is the button down")
	view.show_result(result)
	check_eq(view.selected_set, 2, "the choice stays on a refresh")
	(view.filter.get_child(0) as Button).emit_signal("pressed")
	check_eq(view.selected_set, 0, "All")
	view.show_result(MatchResult.new())
	check(not view.filter.visible, "no filter for a result without set lines")
	view.free()

# --- helpers ---

## Every count of the totals equals the sum of the set lines, team and player.
func _check_sums(result: MatchResult) -> void:
	var rallies := 0
	var contacts := 0
	var time := 0.0
	for line in result.set_lines:
		rallies += line.total_rallies
		contacts += line.total_contacts
		time += line.total_rally_time
	check_eq([rallies, contacts], [result.total_rallies, result.total_contacts], "rallies and contacts add up")
	check(absf(time - result.total_rally_time) < 0.001, "rally time adds up")
	for slot in ["a", "b"]:
		var total := result.team(slot)
		for field in TeamMatchStats.COUNT_FIELDS:
			var sum := 0
			for line in result.set_lines:
				sum += int(line.team(slot).get(field))
			check_eq(sum, int(total.get(field)), "team %s %s adds up" % [slot, field])
		for total_line in total.players:
			for field in PlayerMatchStats.COUNT_FIELDS:
				var sum := 0
				for line in result.set_lines:
					var set_line: PlayerMatchStats = line.team(slot).player_for(total_line.athlete_id)
					sum += int(set_line.get(field)) if set_line != null else 0
				check_eq(sum, int(total_line.get(field)), "%s %s adds up" % [total_line.athlete_id, field])
		for line in result.set_lines:
			for set_line in line.team(slot).players:
				check_not_null(total.player_for(set_line.athlete_id), "a set's player is in the totals")

func _detailed_result() -> MatchResult:
	if _detailed == null:
		var pair := QuickStatsTest._pair(9, 0.0)
		var sim := MatchSimulation.new(pair[0], pair[1], 77, null, Fixtures.short_rules(3, 9, 7))
		sim.record_detail = false
		_detailed = sim.play_match()["match_result"]
	return _detailed

func _rally(set_number: int, serving: String, winner: String, events: Array) -> Dictionary:
	return {"serving_team": serving, "point_winner": winner, "set_number": set_number, "events": events}

func _ev(action: String, actor_id: String, team: String, extra: Dictionary = {}) -> Dictionary:
	var event := {"action": action, "actor_id": actor_id, "actor_name": actor_id, "team": team,
		"success": true, "terminal": false}
	event.merge(extra, true)
	return event
