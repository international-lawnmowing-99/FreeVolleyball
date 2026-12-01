extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M2: rallies cycle dig → set → attack → block → (dig | cover) until someone scores,
## with the touch rules enforced and a cap so no rally runs forever.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 150
const SEED := 7

## The seeded rallies are shared by the tests that read them; a match is the slow part.
var _played: Dictionary = {}

# --- seeded rallies ---

func test_rallies_continue_through_digs_and_stay_bounded() -> void:
	var played := _seeded_rallies()
	var histogram: Dictionary = played.histogram
	var rallies: int = played.rallies
	var multi_attack: int = 0
	var longest: int = 0
	for attacks in histogram:
		if attacks >= 2:
			multi_attack += histogram[attacks]
		longest = maxi(longest, attacks)
	check(multi_attack > 0, "some rallies should have more than one attack: %s" % str(histogram))
	# Plausible shape: most rallies are decided early, but not all of them.
	check(multi_attack < rallies / 2, "most rallies should end within one attack: %s" % str(histogram))
	check(longest <= RallyEngine.MAX_ATTACKS_PER_RALLY, "rally cap exceeded: %s" % str(histogram))
	check(played.digs_up > 0, "some digs should keep the ball up")
	check(played.digs_missed > 0, "some digs should miss")

func test_dig_records_reach_the_box_score() -> void:
	var played := _seeded_rallies()
	var result: MatchResult = played.sim.stats_recorder.result
	var digs: int = result.team_a.player_total(&"digs") + result.team_b.player_total(&"digs")
	check_eq(digs, played.digs_up, "box-score digs should match the successful dig records")
	check(digs > 0, "box score should count digs now that DigAttempt exists")

func test_turnover_after_a_dig_attacks_from_the_other_side() -> void:
	var played := _seeded_rallies()
	check(played.transition_checked > 0, "expected at least one dug ball followed by an attack")
	check_eq(played.transition_wrong_team, 0, "after a dig the digging team must make the next attack")

# --- touch rules ---

func test_touch_fault_rules() -> void:
	var ctx := RallyState.new()
	var first := AthleteStats.new()
	var second := AthleteStats.new()
	check_eq(RallyEngine.touch_fault_for(ctx, first), "", "first contact is legal")
	ctx.team_touches = 1
	ctx.last_toucher = first
	check_eq(RallyEngine.touch_fault_for(ctx, first), "double_contact", "same player twice")
	check_eq(RallyEngine.touch_fault_for(ctx, second), "", "a team-mate may play the second ball")
	ctx.team_touches = 3
	ctx.last_toucher = second
	check_eq(RallyEngine.touch_fault_for(ctx, first), "four_touches", "fourth contact")

func test_touch_fault_ends_the_rally_for_the_other_team() -> void:
	var ctx := _dig_context()
	var engine := RallyEngine.new(_rng(1))
	var player := AthleteStats.new()
	ctx.team_touches = 3
	check(engine._touch_fault(ctx, player, "set"), "fourth contact should fault")
	check(ctx.is_terminal, "a fault ends the rally")
	check_eq(ctx.point_winner, ctx.team_without_ball, "the other team wins the point")
	var fault: AttemptOutcome = ctx.event_log.events.back()
	check_eq(str(fault.metadata.get("action")), "fault", "recorded as a fault event")
	check_eq(str(fault.metadata.get("fault")), "four_touches", "fault kind")
	check_eq(ctx.event_log.ball_touches.size(), ctx.event_log.events.size(), "events and ball touches stay paired")

# --- DigAttempt ---

func test_rally_cap_forces_the_dig_to_miss() -> void:
	var ctx := _dig_context()
	var digger := AthleteStats.new()
	digger.reception = 100.0
	var attempt := DigAttempt.new(digger, ctx, _rng(3))
	attempt.forced_miss = true
	var outcome := attempt.resolve()
	# A miss isn't a fault: the engine lands the ball next, which ends the rally.
	check_false(outcome.terminal, "the dig itself doesn't end the rally")
	check_false(outcome.success, "capped dig is a miss")
	check_eq(str(outcome.metadata.get("result")), "not_reached", "recorded as not reached")
	check(bool(outcome.metadata.get("rally_cap", false)), "the cap is marked in the record")
	check_eq(str(outcome.metadata.get("action")), "dig", "recorded as a dig")

func test_touch_chance_is_never_certain() -> void:
	check(DigAttempt.touch_chance_for(1.5, 0.0, 0.0) < 1.0, "a great digger against nothing still can miss")
	check(DigAttempt.touch_chance_for(0.0, 1.5, 3.0) > 0.0, "a hopeless dig still sometimes comes up")
	check(DigAttempt.touch_chance_for(0.8, 0.5, 0.0) > DigAttempt.touch_chance_for(0.8, 0.5, 0.4), "running further makes it harder")

func test_deflection_is_easier_to_dig_than_a_clean_hit() -> void:
	var ctx := _dig_context()
	var digger := AthleteStats.new()
	ctx.incoming_attack = {"spike_skill": 80.0, "set_difficulty": 0.3, "block_result": AttemptResults.BLOCK_NO_TOUCH}
	var clean := DigAttempt.new(digger, ctx, _rng(1)).attack_threat()
	ctx.incoming_attack["block_result"] = AttemptResults.BLOCK_DEFLECTION
	var deflected := DigAttempt.new(digger, ctx, _rng(1)).attack_threat()
	check(deflected < clean, "a block touch slows the ball (%.2f vs %.2f)" % [deflected, clean])

# --- box score ---

func test_failed_cover_credits_the_block_and_a_fault_is_an_error() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally(_rally("a", "a", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "good"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"blocker_ids": ["a4"]}),
		_ev("dig", "b5", "b", {"success": false, "terminal": true}),
	]))
	recorder.record_rally(_rally("a", "b", [
		_ev("serve", "a1", "a"),
		_ev("receive", "b1", "b", {"reception_grade": "good"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"success": false}),
		_ev("dig", "a5", "a"),
		_ev("fault", "a6", "a", {"success": false, "terminal": true}),
	]))
	var result := recorder.result
	check_eq(result.team_a.player_for("a4").block_solos, 1, "the block that the cover couldn't save")
	check_eq(result.team_b.player_for("b3").attacks_blocked, 1, "attack counted as blocked")
	check_eq(result.team_a.player_for("a5").digs, 1, "dig counted")
	check_eq(result.team_a.player_for("a6").setting_errors, 1, "touch fault is a ball-handling error")
	check_eq(result.team_b.points_from_opponent_errors, 1, "fault point")

# --- helpers ---

func _seeded_rallies() -> Dictionary:
	if _played.is_empty():
		_played = _play(SEED, RALLIES)
	return _played

func _play(seed_value: int, rally_count: int) -> Dictionary:
	var rng := _rng(seed_value)
	var team_a := TeamData.new()
	team_a.teamName = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.teamName = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	var histogram := {}
	var digs_up := 0
	var digs_missed := 0
	var transition_checked := 0
	var transition_wrong_team := 0
	var rallies := 0
	for _i in range(rally_count):
		if sim.match_over:
			break
		var point: Dictionary = sim.play_point()
		rallies += 1
		var events: Array = point["replay"].get("events", [])
		# Each event has a ball touch at the same index, carrying the acting team's name.
		var touches: Array = point["replay"].get("ball_touches", [])
		check_eq(touches.size(), events.size(), "events and ball touches stay paired")
		var attacks := 0
		var pending_digger_team: String = ""
		for index in range(mini(events.size(), touches.size())):
			var event: Dictionary = events[index]
			var team_name := str(touches[index].get("team_name", ""))
			match str(event.get("action", "")):
				"spike":
					attacks += 1
					if not pending_digger_team.is_empty():
						transition_checked += 1
						if team_name != pending_digger_team:
							transition_wrong_team += 1
						pending_digger_team = ""
				"dig":
					if bool(event.get("success", false)):
						digs_up += 1
						pending_digger_team = team_name
					else:
						digs_missed += 1
		histogram[attacks] = int(histogram.get(attacks, 0)) + 1
	return {
		"sim": sim,
		"rallies": rallies,
		"histogram": histogram,
		"digs_up": digs_up,
		"digs_missed": digs_missed,
		"transition_checked": transition_checked,
		"transition_wrong_team": transition_wrong_team,
	}

func _dig_context() -> RallyState:
	var ctx := RallyState.new()
	ctx.team_a = TeamData.new()
	ctx.team_a.teamName = "A"
	ctx.team_b = TeamData.new()
	ctx.team_b.teamName = "B"
	ctx.team_with_ball = ctx.team_a
	ctx.team_without_ball = ctx.team_b
	return ctx

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _rally(serving: String, winner: String, events: Array) -> Dictionary:
	return {"serving_team": serving, "point_winner": winner, "events": events}

func _ev(action: String, actor_id: String, team: String, extra: Dictionary = {}) -> Dictionary:
	var event := {"action": action, "actor_id": actor_id, "actor_name": actor_id, "team": team,
		"success": true, "terminal": false}
	event.merge(extra, true)
	return event
