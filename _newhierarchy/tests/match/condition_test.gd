extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M8: in-match fatigue (JumpDecayModel), recovery, score pressure, momentum,
## and AI substitutions that use them. All of it is match-local.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]


# --- models ---

func test_jump_decay_has_a_free_phase_then_falls() -> void:
	var stamina := 0.5
	var free := JumpDecayModel.free_jumps(stamina)
	check(free >= JumpDecayModel.FREE_JUMPS_MIN and free <= JumpDecayModel.FREE_JUMPS_MAX, "free phase 60–85 jumps")
	check(JumpDecayModel.jump_capacity(free, stamina) > 0.99, "close to free up to the threshold")
	var previous := 1.0
	for load in [0.0, 40.0, free, free + 20.0, free + 40.0, free + 80.0, free + 200.0]:
		var capacity := JumpDecayModel.jump_capacity(load, stamina)
		check(capacity <= previous + 1e-9, "never improves with load (%.0f)" % load)
		previous = capacity
	check(JumpDecayModel.jump_capacity(free + 60.0, stamina) < 0.9, "elastic loss bites after the free phase")
	check(JumpDecayModel.jump_capacity(free + 30.0, 1.0) > JumpDecayModel.jump_capacity(free + 30.0, 0.0),
		"fitter athletes last longer")

func test_recovery_curve_between_sets_and_matches() -> void:
	var after_set := JumpDecayModel.recover(100.0, MatchConditionTracker.SET_BREAK_SECONDS, 0.5)
	check(after_set < 100.0 and after_set > 90.0, "a set break gives back a few per cent (%.1f)" % after_set)
	check(JumpDecayModel.recover(100.0, 24.0 * 3600.0, 0.5) < 1.0, "a day's rest clears nearly all of it")
	check(JumpDecayModel.recover(100.0, 600.0, 1.0) < JumpDecayModel.recover(100.0, 600.0, 0.0), "fitter recovers faster")

func test_pressure_and_momentum() -> void:
	check(is_zero_approx(PressureModel.pressure(5, 3, 25, false)), "no pressure early in a set")
	var tight := PressureModel.pressure(23, 23, 25, false)
	check(tight > 0.6, "late and level is tense (%.2f)" % tight)
	check(PressureModel.pressure(24, 23, 25, false) > PressureModel.pressure(22, 23, 25, false), "set point adds pressure")
	check(PressureModel.pressure(12, 12, 15, true) > 0.0 and is_zero_approx(PressureModel.pressure(12, 12, 25, false)),
		"12-12 is late in the fifth set but early in the others")
	check(PressureModel.pressure(24, 16, 25, false) < tight, "a blowout is less tense")
	check(PressureModel.pressure_factor(1.0, 1.0) == 1.0, "fully composed: no effect")
	check(PressureModel.pressure_factor(1.0, 0.0, PressureModel.SERVE_PRESSURE_FACTOR) < PressureModel.pressure_factor(1.0, 0.0),
		"serving suffers most")
	check_eq(PressureModel.momentum_factor(2), 1.0, "no momentum on a short run")
	check(is_equal_approx(PressureModel.momentum_factor(50), 1.0 + PressureModel.MOMENTUM_MAX), "momentum is capped")


# --- in a match ---

func test_load_lowers_effective_ratings_on_the_match_copy_only() -> void:
	var team_a := _team("A", 1)
	var club_spikes := _spikes(team_a)
	var sim := MatchSimulation.new(team_a, _team("B", 2), 3)
	sim.record_detail = false
	var tired := sim.match_data_for_slot("a").court_players[2]
	var fresh := sim.match_data_for_slot("a").court_players[3]
	var base_spike := tired.spike
	var base_reach := tired.spike_height
	var fresh_spike := fresh.spike
	sim.condition_tracker.set_starting_load({MatchStatsRecorder.athlete_key(tired): 250.0})
	sim.condition_tracker.apply_before_rally(sim)
	check(tired.spike < base_spike * 0.95, "a heavily loaded athlete jumps and hits worse")
	check(tired.spike_height < base_reach and tired.spike_height > base_reach - 1.0, "reach shrinks with the jump, not to nothing")
	check(is_equal_approx(fresh.spike, fresh_spike), "a fresh athlete at 0-0 plays at base")
	check_eq(_spikes(team_a), club_spikes, "the club's athletes are untouched")

	var before := sim.condition_tracker.load_of(MatchStatsRecorder.athlete_key(tired))
	sim.condition_tracker.rest_everyone(MatchConditionTracker.SET_BREAK_SECONDS)
	check(sim.condition_tracker.load_of(MatchStatsRecorder.athlete_key(tired)) < before, "rest lowers the load")

func test_pressure_reaches_court_players_late_in_a_close_set() -> void:
	var sim := MatchSimulation.new(_team("A", 4), _team("B", 5), 6)
	sim.record_detail = false
	sim.play_point()
	var nervous: AthleteData = null
	for athlete in sim.match_data_for_slot("a").court_players:
		if PressureModel.composure(athlete) < 0.9:
			nervous = athlete
	if not check_not_null(nervous, "found a player who feels pressure"):
		return
	sim.condition_tracker.apply_before_rally(sim)
	var calm_serve := nervous.serve
	sim.score.points[sim.team_a] = 23
	sim.score.points[sim.team_b] = 23
	sim.run_slot = ""
	sim.condition_tracker.apply_before_rally(sim)
	check(nervous.serve < calm_serve, "serving at 23-23 is harder than at the start")

func test_box_score_reports_jumps_and_end_load() -> void:
	var sim := MatchSimulation.new(_team("A", 7), _team("B", 8), 9)
	sim.record_detail = false
	for _i in range(40):
		sim.play_point()
	var result := sim.build_match_result()
	var total_jumps := 0
	for line in result.team_a.players + result.team_b.players:
		check(line.jumps >= line.attack_attempts, "%s: every spike is a jump" % line.player_name)
		check(line.end_load >= 0.0, "load is never negative")
		total_jumps += line.jumps
	check(total_jumps > 0, "jumps counted")

func test_ai_substitutes_a_tired_starter() -> void:
	var team_a := _team("A", 11)
	_equalise(team_a)
	var sim := MatchSimulation.new(team_a, _team("B", 12), 13)
	sim.record_detail = false
	var data := sim.match_data_for_slot("a")
	var tired := data.court_players[1]
	sim.condition_tracker.set_starting_load({MatchStatsRecorder.athlete_key(tired): 300.0})
	var subbed := false
	for _i in range(6):
		sim.play_point()
		for event in sim.last_decision_events:
			if event.get("type") == "substitution" and event.get("reason") == "fatigue" and event.get("applied", false):
				subbed = true
		if subbed:
			break
	check(subbed, "the AI took the tired starter off")
	check(data.bench_players.has(tired), "the tired starter is on the bench")

func test_ai_brings_a_rested_starter_back() -> void:
	var team_a := _team("A", 14)
	_equalise(team_a)
	var sim := MatchSimulation.new(team_a, _team("B", 15), 16)
	sim.record_detail = false
	var data := sim.match_data_for_slot("a")
	var starter := data.court_players[1]
	var key := MatchStatsRecorder.athlete_key(starter)
	sim.condition_tracker.set_starting_load({key: 300.0})
	for _i in range(6):
		sim.play_point()
		if data.bench_players.has(starter):
			break
	if not check(data.bench_players.has(starter), "starter went off"):
		return
	# Fully rested now, and the substitute is tired in turn.
	var substitute_key: String = sim.command_queue.ledger("a").partner.get(key, "")
	sim.condition_tracker.set_starting_load({key: 0.0, substitute_key: 300.0})
	for _i in range(4):
		sim.play_point()
		if data.court_players.has(starter) or sim.current_set_number() > 1:
			break
	check(data.court_players.has(starter), "the rested starter came back")


# --- helpers ---

func _spikes(team: TeamData) -> Array[float]:
	var values: Array[float] = []
	for athlete in team.match_players:
		values.append(athlete.spike)
	return values

## Every player the same, so a tired starter is clearly worse than the bench.
func _equalise(team: TeamData) -> void:
	for athlete in team.match_players:
		for field in [&"serve", &"reception", &"block", &"set", &"spike", &"dump"]:
			athlete[field] = 60.0
		athlete.stamina = 0.5
		athlete.game_read = 0.4

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
