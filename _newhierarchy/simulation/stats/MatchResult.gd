class_name MatchResult
extends Resource

## The stats outcome of one match (M9). A plain Resource with typed exported
## fields so it can be saved under user:// and summed across many matches
## (TeamMatchStats.add) by the M10 calibration harness.
##
## Built by MatchStatsRecorder from rally records; nothing in the rally engine
## writes to it.

@export var team_a: TeamMatchStats
@export var team_b: TeamMatchStats
## Points per finished set, x = team A, y = team B.
@export var set_scores: Array[Vector2i] = []
## "a", "b", or "" while the match is unfinished.
@export var winner_slot: String = ""
@export var total_rallies: int = 0
## Ball contacts summed over every rally (serve included), for rally length (M10).
@export var total_contacts: int = 0
## Ball flight time summed over every rally, in seconds.
@export var total_rally_time: float = 0.0

## Version of this record's layout. 1: match totals only (M9); 2: also set_lines (M9.1).
## A saved result with no version field loads as 1, so the default stays 1 and the
## recorders stamp SCHEMA_VERSION on what they build.
const SCHEMA_VERSION := 2
@export var schema_version: int = 1

## Per-set box-score lines (M9.1), one MatchResult per set played so far, in set order,
## for a by-set filter. Each holds only that set's counts (set_number 1, 2, …; its
## set_scores is that one set's score, empty while the set is being played). The match
## totals are the sum of the set lines, except the M8 load figures (jumps, end_load),
## which only the totals carry. Empty in a version 1 result.
@export var set_lines: Array[MatchResult] = []
## 0 for a whole match; the set's number for one of set_lines.
@export var set_number: int = 0

## Load figures that belong to the whole match, not to a set (M8).
const MATCH_ONLY_FIELDS := [&"jumps", &"end_load"]

## The set now being counted, and a snapshot of the totals at its start. Not saved:
## only the recorders use them while the match is played.
var _open_set: int = 0
var _set_start: Dictionary = {}

func _init() -> void:
	team_a = TeamMatchStats.new()
	team_a.team_slot = "a"
	team_b = TeamMatchStats.new()
	team_b.team_slot = "b"

func team(slot: String) -> TeamMatchStats:
	return team_a if slot == "a" else team_b

func opponent(slot: String) -> TeamMatchStats:
	return team_b if slot == "a" else team_a

func sets_won(slot: String) -> int:
	var won := 0
	for set_score in set_scores:
		if (set_score.x > set_score.y) == (slot == "a"):
			won += 1
	return won

## The line for set `number` (1 for the first set), or null if that set has none.
func set_line(number: int) -> MatchResult:
	for line in set_lines:
		if line.set_number == number:
			return line
	return null

## Recorders call this before counting anything that belongs to set `number`. Starting a
## new set closes the open one: its line is the totals now less the totals at its start,
## so the set lines always add up to the totals. Set numbers only go up; anything counted
## for an earlier set goes into the open one.
func mark_set(number: int) -> void:
	schema_version = SCHEMA_VERSION
	if number <= _open_set:
		return
	if _open_set > 0:
		_store_open_line()
	_open_set = number
	_set_start = _snapshot()

## Brings the open set's line up to date and gives each line its set's score and winner.
## Recorders call it once set_scores is filled in.
func refresh_set_lines() -> void:
	if _open_set > 0:
		_store_open_line()
	for line in set_lines:
		var index := line.set_number - 1
		line.set_scores.clear()
		line.winner_slot = ""
		if index >= 0 and index < set_scores.size():
			line.set_scores.append(set_scores[index])
			line.winner_slot = "a" if set_scores[index].x > set_scores[index].y else "b"

func _snapshot() -> Dictionary:
	return {
		"total_rallies": total_rallies, "total_contacts": total_contacts, "total_rally_time": total_rally_time,
		"a": _team_counts(team_a), "b": _team_counts(team_b),
	}

static func _team_counts(stats: TeamMatchStats) -> Dictionary:
	var fields := {}
	for field in TeamMatchStats.COUNT_FIELDS:
		fields[field] = int(stats.get(field))
	var players := {}
	for line in stats.players:
		var counts := {}
		for field in PlayerMatchStats.COUNT_FIELDS:
			counts[field] = int(line.get(field))
		players[line.athlete_id] = counts
	return {"fields": fields, "players": players}

func _store_open_line() -> void:
	var line := MatchResult.new()
	line.schema_version = SCHEMA_VERSION
	line.set_number = _open_set
	line.total_rallies = total_rallies - int(_set_start["total_rallies"])
	line.total_contacts = total_contacts - int(_set_start["total_contacts"])
	line.total_rally_time = total_rally_time - float(_set_start["total_rally_time"])
	for slot in ["a", "b"]:
		_fill_set_team(team(slot), _set_start[slot], line.team(slot))
	if not set_lines.is_empty() and set_lines[-1].set_number == _open_set:
		set_lines[-1] = line
	else:
		set_lines.append(line)

## `into` gets `total` less `start`; a player keeps a line only if they did something in
## the set. Player lines stay in the totals' order.
static func _fill_set_team(total: TeamMatchStats, start: Dictionary, into: TeamMatchStats) -> void:
	into.team_name = total.team_name
	var start_fields: Dictionary = start["fields"]
	for field in TeamMatchStats.COUNT_FIELDS:
		into.set(field, int(total.get(field)) - int(start_fields.get(field, 0)))
	var start_players: Dictionary = start["players"]
	for total_line in total.players:
		var before: Dictionary = start_players.get(total_line.athlete_id, {})
		var line := PlayerMatchStats.new()
		var any := false
		for field in PlayerMatchStats.COUNT_FIELDS:
			var count := int(total_line.get(field)) - int(before.get(field, 0))
			if count != 0:
				line.set(field, count)
				any = true
		if any:
			line.athlete_id = total_line.athlete_id
			line.player_name = total_line.player_name
			line.team_slot = total_line.team_slot
			into.players.append(line)

## Plain data (N4): every saved field, the teams, their players and the set lines as nested
## dictionaries, so a server can send a finished match's box score to its clients (a
## Resource can't cross the wire: objects are never decoded). `from_dict()` rebuilds it.
func to_dict() -> Dictionary:
	var data := _plain_fields(self, ["team_a", "team_b", "set_scores", "set_lines"])
	data["team_a"] = _team_to_dict(team_a)
	data["team_b"] = _team_to_dict(team_b)
	var scores: Array = []
	for set_score in set_scores:
		scores.append([set_score.x, set_score.y])
	data["set_scores"] = scores
	var lines: Array = []
	for line in set_lines:
		lines.append(line.to_dict())
	data["set_lines"] = lines
	return data

static func from_dict(data: Dictionary) -> MatchResult:
	var result := MatchResult.new()
	_set_plain_fields(result, data)
	result.team_a = _team_from_dict(data.get("team_a", {}))
	result.team_b = _team_from_dict(data.get("team_b", {}))
	for set_score in data.get("set_scores", []):
		if set_score is Array and set_score.size() == 2:
			result.set_scores.append(Vector2i(int(set_score[0]), int(set_score[1])))
	for line in data.get("set_lines", []):
		if line is Dictionary:
			result.set_lines.append(from_dict(line))
	return result

static func _team_to_dict(stats: TeamMatchStats) -> Dictionary:
	var data := _plain_fields(stats, ["players"])
	var players: Array = []
	for line in stats.players:
		players.append(_plain_fields(line, []))
	data["players"] = players
	return data

static func _team_from_dict(data: Dictionary) -> TeamMatchStats:
	var stats := TeamMatchStats.new()
	_set_plain_fields(stats, data)
	for line_data in data.get("players", []):
		if line_data is Dictionary:
			var line := PlayerMatchStats.new()
			_set_plain_fields(line, line_data)
			stats.players.append(line)
	return stats

## The script's saved fields of plain types (numbers, strings, bools), less `skip`.
static func _plain_fields(object: Object, skip: Array) -> Dictionary:
	var data := {}
	for property in object.get_property_list():
		var usage := int(property["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		var name := str(property["name"])
		if skip.has(name) or not int(property["type"]) in [TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_BOOL]:
			continue
		data[name] = object.get(name)
	return data

## Sets the plain fields `_plain_fields()` wrote, by their declared types; anything else in
## `data` (unknown names, other types) is left alone, so a doctored message can't set more.
static func _set_plain_fields(object: Object, data: Dictionary) -> void:
	for property in object.get_property_list():
		var name := str(property["name"])
		var usage := int(property["usage"])
		if not data.has(name) or usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or usage & PROPERTY_USAGE_STORAGE == 0:
			continue
		var value: Variant = data[name]
		match int(property["type"]):
			TYPE_INT:
				if value is int or value is float:
					object.set(name, int(value))
			TYPE_FLOAT:
				if value is int or value is float:
					object.set(name, float(value))
			TYPE_STRING:
				if value is String:
					object.set(name, value)
			TYPE_BOOL:
				if value is bool:
					object.set(name, value)

## A fixed-width text box score, for the debug UI and logs.
func format_box_score() -> String:
	var lines: Array[String] = []
	var set_texts: Array[String] = []
	for set_score in set_scores:
		set_texts.append("%d-%d" % [set_score.x, set_score.y])
	lines.append("%s %d - %d %s   (%s)   rallies: %d" % [
		team_a.team_name, sets_won("a"), sets_won("b"), team_b.team_name,
		", ".join(set_texts), total_rallies
	])
	for team_stats in [team_a, team_b]:
		lines.append("")
		lines.append(_format_team(team_stats))
	return "\n".join(lines)

func _format_team(stats: TeamMatchStats) -> String:
	var lines: Array[String] = []
	lines.append("%s   points %d (kills %d, aces %d, blocks %d, opp. errors %d, penalties %d, other %d)" % [
		stats.team_name, stats.points_won, stats.points_from_kills, stats.points_from_aces,
		stats.points_from_blocks, stats.points_from_opponent_errors, stats.points_from_penalties, stats.points_unattributed
	])
	lines.append("  side-out %s (%d/%d)   break-point %s (%d/%d)   attack %s" % [
		_percent(stats.side_out_rate()), stats.side_outs, stats.receive_rallies,
		_percent(stats.break_point_rate()), stats.break_points, stats.serve_rallies,
		_three_places(stats.attack_efficiency())
	])
	lines.append("  %-20s %3s %3s %3s %3s %6s | %3s %3s %3s | %3s %-11s %4s | %3s %3s %3s %3s %5s" % [
		"Player", "K", "E", "BS", "TA", "Att%", "SA", "SE", "SV", "Rec", "#/+/-/=", "Rat",
		"BkS", "BkA", "Dig", "Ast", "Pts"
	])
	var ordered: Array[PlayerMatchStats] = stats.players.duplicate()
	ordered.sort_custom(func(x: PlayerMatchStats, y: PlayerMatchStats) -> bool:
		return x.points_scored() > y.points_scored()
	)
	for line in ordered:
		lines.append("  %-20s %3d %3d %3d %3d %6s | %3d %3d %3d | %3d %-11s %4.2f | %3d %3d %3d %3d %5.1f" % [
			line.player_name.left(20), line.kills, line.attack_errors, line.attacks_blocked,
			line.attack_attempts, _three_places(line.attack_efficiency()),
			line.aces, line.service_errors, line.serve_attempts,
			line.reception_attempts,
			"%d/%d/%d/%d" % [line.reception_perfect, line.reception_good, line.reception_poor, line.reception_errors],
			line.reception_rating(),
			line.block_solos, line.block_assists, line.digs, line.set_assists, line.points_scored()
		])
	return "\n".join(lines)

static func _percent(rate: float) -> String:
	return "%.1f%%" % (rate * 100.0)

## Attack % is conventionally shown as .345 rather than 34.5 %.
static func _three_places(rate: float) -> String:
	var text := "%.3f" % rate
	return text.replace("0.", ".")
