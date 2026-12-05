extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M7c: the hidden per-save timeout effect (docs/timeouts.md).

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_draw_follows_the_design_distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var total := 0.0
	var count := 2000
	for _i in range(count):
		var value := TimeoutEffectModel.draw(rng).effect_pp
		check(value >= TimeoutEffectModel.DRAW_MIN_PP and value <= TimeoutEffectModel.DRAW_MAX_PP, "clamped")
		total += value
	check(absf(total / count - TimeoutEffectModel.DRAW_MEAN_PP) < 0.15, "mean near +0.5 pp (%.3f)" % (total / count))
	var again := RandomNumberGenerator.new()
	again.seed = 5
	var first := TimeoutEffectModel.draw(again).effect_pp
	again.seed = 5
	check_eq(TimeoutEffectModel.draw(again).effect_pp, first, "same seed, same draw")

func test_drawn_value_is_stored_in_the_save_and_reused() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var world := SimulationWorldState.new()
	SimulationDirector.new().generate_game_world(world, rng)
	if not check_not_null(world.timeout_effect, "drawn at new game"):
		return
	var drawn := world.timeout_effect.effect_pp
	world.ensure_hidden_traits(rng)
	check_eq(world.timeout_effect.effect_pp, drawn, "never redrawn")

	# Binary .res: text .tres rounds floats in the last bits, so a resumed save
	# could differ from the original by a hair.
	var path := "user://m7c_world_save_test.res"
	check_eq(ResourceSaver.save(world.create_save_data(), path), OK, "save")
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as WorldSaveData
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not check_not_null(loaded, "load"):
		return
	var resumed := SimulationWorldState.new()
	resumed.apply_save_data(loaded)
	var other_rng := RandomNumberGenerator.new()
	other_rng.seed = 1
	resumed.ensure_hidden_traits(other_rng)
	check_eq(resumed.timeout_effect.effect_pp, drawn, "the loaded save keeps its draw")

	var sim := MatchSimulation.new(_team("A", 1), _team("B", 2), 3)
	sim.record_detail = false
	sim.timeout_effect = resumed.timeout_effect
	check_eq(sim.create_save_data().timeout_effect.effect_pp, drawn, "the match uses and saves the same value")

func test_effect_fades_with_long_runs_and_blowouts() -> void:
	var model := TimeoutEffectModel.with_effect(2.0)
	check(is_equal_approx(model.rally_effect(3, -2), 0.02), "full strength early in a run, close score")
	check(is_equal_approx(model.rally_effect(7, 0), 0.0), "gone after a long run")
	check(is_equal_approx(model.rally_effect(2, -8), 0.0), "gone in a blowout")
	check(model.rally_effect(5, 0) > 0.0 and model.rally_effect(5, 0) < 0.02, "fading in between")
	check(is_equal_approx(TimeoutEffectModel.with_effect(2.0, 2.5).rally_effect(1, 1), 0.05), "level factor")

func test_effect_applies_to_the_next_rally_only() -> void:
	for sign in [1.0, -1.0]:
		var sim := MatchSimulation.new(_team("A", 11), _team("B", 12), 13)
		sim.record_detail = false
		sim.timeout_effect = TimeoutEffectModel.with_effect(1000.0 * sign)
		var trials := 0
		while trials < 4 and not sim.match_over:
			sim.play_point()
			var caller := MatchSimulation.other_slot(sim.last_point_winner_slot)
			if sim.command_queue.at_set_break or sim.command_queue.ledger(caller).timeouts_left() == 0:
				continue
			check_eq(sim.submit_command(MatchCommand.timeout(caller)), "", "timeout accepted")
			sim.play_point()
			var expected := caller if sign > 0.0 else MatchSimulation.other_slot(caller)
			check_eq(sim.last_point_winner_slot, expected, "a huge %s effect decides the next rally" % ("positive" if sign > 0.0 else "negative"))
			trials += 1
		check_eq(trials, 4, "four timeouts tried")

func test_zero_effect_changes_nothing() -> void:
	var plain := MatchSimulation.new(_team("A", 21), _team("B", 22), 23)
	plain.record_detail = false
	var with_timeout := MatchSimulation.new(_team("A", 21), _team("B", 22), 23)
	with_timeout.record_detail = false
	for i in range(30):
		if i == 5:
			with_timeout.submit_command(MatchCommand.timeout("a"))
		plain.play_point()
		with_timeout.play_point()
	check_eq(with_timeout.score.serialise(), plain.score.serialise(), "same score with and without the timeout")

func test_box_score_tracks_side_out_around_timeouts() -> void:
	var recorder := MatchStatsRecorder.new()
	# A receives three times and loses them all, then calls a timeout and sides out.
	for _i in range(3):
		recorder.record_rally({"serving_team": "b", "point_winner": "b", "set_number": 1, "events": []})
	recorder.record_command_event({"type": "timeout", "team": "a", "applied": true})
	recorder.record_rally({"serving_team": "b", "point_winner": "a", "set_number": 1, "events": []})
	# Later B receives against a run of three with no timeout.
	for _i in range(3):
		recorder.record_rally({"serving_team": "a", "point_winner": "a", "set_number": 1, "events": []})
	var a := recorder.result.team_a
	var b := recorder.result.team_b
	check_eq([a.timeout_pre_receive_rallies, a.timeout_pre_side_outs], [3, 0], "three lost receives before")
	check_eq([a.timeout_next_receive_rallies, a.timeout_next_side_outs], [1, 1], "sided out straight after")
	check_eq([b.run_no_timeout_receive_rallies, b.run_no_timeout_side_outs], [1, 0], "comparable run, no timeout")
	check_eq(b.timeout_next_receive_rallies, 0, "b called none")

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
