class_name MatchConditionTracker
extends RefCounted

## Each athlete's condition through one match (M8): jump load, recovery, and
## the effective ratings the rally plays with.
##
## The match plays with its own athlete copies (TeamMatchData), so the tracker
## keeps each copy's fresh ratings as a base and, before every rally, writes
## base × fatigue × pressure × momentum back onto the copy. The rally engine
## reads ratings as before and needs no changes; the club's athletes are never
## touched (AGENTS.md sim rule 6). Load comes in as a snapshot
## (set_starting_load) and goes out in the box score (PlayerMatchStats.end_load),
## for the world to apply between-match recovery with JumpDecayModel.recover().

## Ratings that depend on jumping, and those that depend on touch and movement.
const JUMP_FIELDS: Array[StringName] = [&"spike", &"block", &"serve", &"vertical_jump",
	&"spike_height", &"block_height", &"jump_set_height"]
const TOUCH_FIELDS: Array[StringName] = [&"reception", &"set", &"dump", &"speed"]
## Ratings pressure and momentum act on (skills, not physical sizes).
const SKILL_FIELDS: Array[StringName] = [&"serve", &"reception", &"set", &"dump", &"spike", &"block"]

## Rest during timeouts and set breaks lasts as long as the match's RulesProfile says
## (timeout_seconds, technical_timeout_seconds, set_interval_seconds; F8.1).
## A rally plus the time between rallies, rested by players on the bench.
const BENCH_SECONDS_PER_RALLY := 35.0

## Athlete key -> {"athlete": AthleteData copy, "slot": "a"/"b", "base": {field: value},
## "load": float, "jumps": int}.
var _athletes: Dictionary = {}

func _init(team_a_data: TeamMatchData = null, team_b_data: TeamMatchData = null) -> void:
	for pair in [["a", team_a_data], ["b", team_b_data]]:
		var data: TeamMatchData = pair[1]
		if data == null:
			continue
		for athlete in data.court_players + data.bench_players:
			var base: Dictionary = {}
			for field in JUMP_FIELDS + TOUCH_FIELDS:
				base[field] = float(athlete[field])
			_athletes[MatchStatsRecorder.athlete_key(athlete)] = {
				"athlete": athlete, "slot": pair[0], "base": base, "load": 0.0, "jumps": 0,
			}

## Load carried into the match (athlete key -> jump equivalents), e.g. from a
## match the day before after JumpDecayModel.recover().
func set_starting_load(loads: Dictionary) -> void:
	for key in loads.keys():
		if _athletes.has(key):
			_athletes[key]["load"] = float(loads[key])

func load_of(key: String) -> float:
	return float(_athletes[key]["load"]) if _athletes.has(key) else 0.0

## Fraction of fresh jump height left (1 = fresh).
func jump_capacity(athlete: AthleteData) -> float:
	var key := MatchStatsRecorder.athlete_key(athlete)
	return JumpDecayModel.jump_capacity(load_of(key), athlete.stamina)

## Adds a committed rally's load, and lets the benches rest.
func record_rally(state: RallyState, team_a_data: TeamMatchData, team_b_data: TeamMatchData) -> void:
	var loads := LoadTrackingStage.rally_load(state)
	for key in loads.keys():
		if not _athletes.has(key):
			continue
		var entry: Dictionary = _athletes[key]
		entry["load"] = float(entry["load"]) + float(loads[key])
		if float(loads[key]) >= 1.0:
			entry["jumps"] = int(entry["jumps"]) + int(floor(float(loads[key])))
	for data in [team_a_data, team_b_data]:
		for athlete in data.bench_players:
			_rest(athlete, BENCH_SECONDS_PER_RALLY)

## Everyone rests (set break or timeout: both teams are off court).
func rest_everyone(seconds: float) -> void:
	for entry in _athletes.values():
		_rest(entry["athlete"], seconds)

func _rest(athlete: AthleteData, seconds: float) -> void:
	var entry: Dictionary = _athletes.get(MatchStatsRecorder.athlete_key(athlete), {})
	if entry.is_empty():
		return
	entry["load"] = JumpDecayModel.recover(float(entry["load"]), seconds, athlete.stamina)

## Writes effective ratings onto every athlete copy for the next rally. Bench
## players get fatigue only, so an AI weighing a substitution sees how fresh
## they are; court players also feel score pressure and their team's momentum.
func apply_before_rally(sim: MatchSimulation) -> void:
	var deciding := sim.is_fifth_set()
	var target := 15 if deciding else 25
	for slot in ["a", "b"]:
		var data := sim.match_data_for_slot(slot)
		var own := sim.points_for_slot(slot)
		var opponent := sim.points_for_slot(MatchSimulation.other_slot(slot))
		var pressure := PressureModel.pressure(own, opponent, target, deciding)
		var momentum := PressureModel.momentum_factor(sim.run_length if sim.run_slot == slot else 0)
		for athlete in data.court_players:
			_apply(athlete, pressure, momentum)
		for athlete in data.bench_players:
			_apply(athlete, 0.0, 1.0)

## Fatigue-only ratings for everyone, for decisions made between rallies.
func apply_fatigue_only() -> void:
	for entry in _athletes.values():
		_apply(entry["athlete"], 0.0, 1.0)

func _apply(athlete: AthleteData, pressure: float, momentum: float) -> void:
	var entry: Dictionary = _athletes.get(MatchStatsRecorder.athlete_key(athlete), {})
	if entry.is_empty():
		return
	var base: Dictionary = entry["base"]
	var capacity := JumpDecayModel.jump_capacity(float(entry["load"]), athlete.stamina)
	var jump_factor := JumpDecayModel.skill_factor(capacity, JumpDecayModel.JUMP_SKILL_SHARE)
	var touch_factor := JumpDecayModel.skill_factor(capacity, JumpDecayModel.TOUCH_SKILL_SHARE)
	var calm := PressureModel.composure(athlete)
	for field in JUMP_FIELDS:
		if field == &"spike_height" or field == &"block_height":
			continue
		# Jump heights scale with the jump itself; jumping skills with a share of it.
		var factor := capacity if field == &"vertical_jump" or field == &"jump_set_height" else jump_factor
		athlete[field] = float(base[field]) * factor
	for field in TOUCH_FIELDS:
		athlete[field] = float(base[field]) * touch_factor
	# Reach heights include the standing reach, so only the jump part shrinks.
	var lost_jump := float(base[&"vertical_jump"]) * (1.0 - capacity)
	athlete.spike_height = float(base[&"spike_height"]) - lost_jump
	athlete.block_height = float(base[&"block_height"]) - lost_jump
	for field in SKILL_FIELDS:
		var extra := PressureModel.SERVE_PRESSURE_FACTOR if field == &"serve" else 1.0
		athlete[field] = float(athlete[field]) * PressureModel.pressure_factor(pressure, calm, extra) * momentum

## Writes jumps and end-of-match load into the box score lines.
func write_to(result: MatchResult) -> void:
	for key in _athletes.keys():
		var entry: Dictionary = _athletes[key]
		var team_stats := result.team(str(entry["slot"]))
		if int(entry["jumps"]) == 0 and float(entry["load"]) == 0.0 and team_stats.player_for(key) == null:
			continue
		var athlete: AthleteData = entry["athlete"]
		var line := team_stats.ensure_player(key, "%s %s" % [athlete.first_name, athlete.last_name])
		line.jumps = int(entry["jumps"])
		line.end_load = float(entry["load"])
