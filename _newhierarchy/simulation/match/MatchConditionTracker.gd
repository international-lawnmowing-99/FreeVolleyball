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
## P2: athlete copy -> its entry above (or {} if none), found once rather than by key
## before every rally.
var _entries_by_athlete: Dictionary = {}

func _init(team_a_data: TeamMatchData = null, team_b_data: TeamMatchData = null) -> void:
	for pair in [["a", team_a_data], ["b", team_b_data]]:
		var data: TeamMatchData = pair[1]
		if data == null:
			continue
		for athlete in data.court_players + data.bench_players:
			var base: Dictionary = {}
			for field in JUMP_FIELDS + TOUCH_FIELDS:
				base[field] = float(athlete[field])
			# A3.1: a niggle costs jump and speed for the whole match (the copy's base only).
			if athlete.niggle_until > 0:
				InjuryModel.apply_niggle(base)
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
	for slot in ["a", "b"]:
		var data := sim.match_data_for_slot(slot)
		var mood := team_mood(sim, slot)
		for athlete in data.court_players:
			_apply(athlete, mood["pressure"], mood["momentum"])
		for athlete in data.bench_players:
			_apply(athlete, 0.0, 1.0)

## What a team's court players feel before a rally: {"pressure", "momentum"}.
static func team_mood(sim: MatchSimulation, slot: String) -> Dictionary:
	var deciding := sim.is_fifth_set()
	var target := 15 if deciding else 25
	return {
		"pressure": PressureModel.pressure(sim.points_for_slot(slot), sim.points_for_slot(MatchSimulation.other_slot(slot)), target, deciding),
		"momentum": PressureModel.momentum_factor(sim.run_length if sim.run_slot == slot else 0),
	}

## The match log's line for a player (R2c): their load and the ratings the rally plays with,
## each with the fresh rating it came from.
func describe(athlete: AthleteData) -> String:
	var entry: Dictionary = _athletes.get(MatchStatsRecorder.athlete_key(athlete), {})
	if entry.is_empty():
		return ""
	var ratings := PackedStringArray()
	for field in SKILL_FIELDS:
		ratings.append("%s %.0f/%.0f" % [field, float(athlete[field]), float(entry["base"][field])])
	return "load %.1f, jump capacity %d%%, %d jumps; rating/fresh: %s; speed %.1f m/s, spike reach %.2f m, block reach %.2f m, game read %.2f" % [
		float(entry["load"]), roundi(100.0 * jump_capacity(athlete)), int(entry["jumps"]), ", ".join(ratings),
		float(athlete.speed), float(athlete.spike_height), float(athlete.block_height), float(athlete.game_read)]

## Fatigue-only ratings for everyone, for decisions made between rallies.
func apply_fatigue_only() -> void:
	for entry in _athletes.values():
		_apply_entry(entry["athlete"], entry, 0.0, 1.0)

func _apply(athlete: AthleteData, pressure: float, momentum: float) -> void:
	var entry: Variant = _entries_by_athlete.get(athlete)
	if entry == null:
		entry = _athletes.get(MatchStatsRecorder.athlete_key(athlete), {})
		_entries_by_athlete[athlete] = entry
	if (entry as Dictionary).is_empty():
		return
	_apply_entry(athlete, entry, pressure, momentum)

## P2: written out field by field (the same sums in the same order as looping over
## JUMP_FIELDS, TOUCH_FIELDS and SKILL_FIELDS), since setting a property by name was most of
## the cost. With no pressure and no momentum every skill factor is exactly 1, so that
## step is skipped.
##
## P2: the ratings follow only from the fresh ones, the load, the athlete's stamina and
## game read (which the match never changes), the pressure and the momentum, and nothing
## else writes them during a match. So when the load, pressure and momentum are those of
## the last write to this very athlete, the write would give the same numbers and is
## skipped: the bench before every rally (after the fatigue-only pass), and anyone resting
## at no load.
func _apply_entry(athlete: AthleteData, entry: Dictionary, pressure: float, momentum: float) -> void:
	var load := float(entry["load"])
	if athlete == entry["athlete"]:
		var written: Variant = entry.get("written")
		if written != null and (written as PackedFloat64Array)[0] == load \
				and (written as PackedFloat64Array)[1] == pressure and (written as PackedFloat64Array)[2] == momentum:
			return
		entry["written"] = PackedFloat64Array([load, pressure, momentum])
	else:
		entry.erase("written")
	var base: Dictionary = entry["base"]
	var capacity := JumpDecayModel.jump_capacity(load, athlete.stamina)
	var jump_factor := JumpDecayModel.skill_factor(capacity, JumpDecayModel.JUMP_SKILL_SHARE)
	var touch_factor := JumpDecayModel.skill_factor(capacity, JumpDecayModel.TOUCH_SKILL_SHARE)
	# Jump heights scale with the jump itself; jumping skills with a share of it.
	athlete.spike = float(base[&"spike"]) * jump_factor
	athlete.block = float(base[&"block"]) * jump_factor
	athlete.serve = float(base[&"serve"]) * jump_factor
	athlete.vertical_jump = float(base[&"vertical_jump"]) * capacity
	athlete.jump_set_height = float(base[&"jump_set_height"]) * capacity
	athlete.reception = float(base[&"reception"]) * touch_factor
	athlete.set = float(base[&"set"]) * touch_factor
	athlete.dump = float(base[&"dump"]) * touch_factor
	athlete.speed = float(base[&"speed"]) * touch_factor
	# Reach heights include the standing reach, so only the jump part shrinks.
	var lost_jump := float(base[&"vertical_jump"]) * (1.0 - capacity)
	athlete.spike_height = float(base[&"spike_height"]) - lost_jump
	athlete.block_height = float(base[&"block_height"]) - lost_jump
	if pressure == 0.0 and momentum == 1.0:
		return
	var calm := PressureModel.composure(athlete)
	var factor := PressureModel.pressure_factor(pressure, calm)
	athlete.serve = athlete.serve * PressureModel.pressure_factor(pressure, calm, PressureModel.SERVE_PRESSURE_FACTOR) * momentum
	athlete.reception = athlete.reception * factor * momentum
	athlete.set = athlete.set * factor * momentum
	athlete.dump = athlete.dump * factor * momentum
	athlete.spike = athlete.spike * factor * momentum
	athlete.block = athlete.block * factor * momentum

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
