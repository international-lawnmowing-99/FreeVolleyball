class_name TimelineTextPrinter
extends RefCounted

## Turns a MatchTimeline into a readable log (R1b): the first presentation layer, and
## the main way for an agent to see what a match did. It reads only the timeline.
##
## Each event is one line: match clock, set and score, the event and who made it. With
## `show_players`, the line-up for each serve and every touch are followed by where each
## player was, as world (x, z): x along the court with the net at 0, z across it.

var show_players: bool = true
var _names: Dictionary = {}
var _team_names: Dictionary = {}

## The whole timeline as lines of text.
func print_lines(timeline: MatchTimeline) -> PackedStringArray:
	var lines := PackedStringArray()
	learn(timeline)
	lines.append("Match timeline (schema v%d): %s v %s, %d events" % [timeline.schema_version,
		_team_names.get("a", "a"), _team_names.get("b", "b"), timeline.size()])
	for event in timeline.events:
		if event.type == "rally_start":
			lines.append("")
		lines.append(describe(event))
		if show_players and not event.players.is_empty() and event.type in ["rally_start", "serve", "receive", "dig", "set", "spike", "block"]:
			for player_line in _players(event):
				lines.append(player_line)
	return lines

func print_text(timeline: MatchTimeline) -> String:
	return "\n".join(print_lines(timeline))

## Reads the timeline's names, which describe() needs.
func learn(timeline: MatchTimeline) -> void:
	_team_names = timeline.team_names
	_names.clear()
	for event in timeline.events:
		_learn_names(event)

## One event without its clock and score, for a log that shows those elsewhere.
func describe_body(event: TimelineEvent) -> String:
	return describe(event).trim_prefix(_head(event)).strip_edges()

static func _head(event: TimelineEvent) -> String:
	return "[%s] S%d %2d-%-2d " % [_clock(event.time), event.set_number, int(event.score[0]), int(event.score[1])]

## One event as a line.
func describe(event: TimelineEvent) -> String:
	var head := _head(event)
	match event.type:
		"coin_toss":
			return head + "COIN TOSS (%s): %s serves first, %s on the %s end" % [event.cause,
				_team(event.details.get("first_server", "")), _team("a"), _end(float(event.details.get("team_a_side", 0.0)))]
		"lineup":
			var six: Array = []
			var positions: Array = event.details.get("positions", [])
			for i in range(positions.size()):
				six.append("P%d %s" % [i + 1, _name(positions[i])])
			var libero := str(event.details.get("acting_libero", ""))
			return head + "LINEUP %s: %s%s" % [_team(event.team), ", ".join(six),
				("; libero %s" % _name(libero)) if not libero.is_empty() else ""]
		"side_switch":
			return head + "SIDE SWITCH (%s): %s now on the %s end" % [event.cause, _team("a"),
				_end(float(event.details.get("team_a_side", 0.0)))]
		"rally_start":
			return head + "RALLY %d: %s serves, %s" % [event.rally, _team(event.team), _name(event.actor)]
		"point":
			var after: Array = event.details.get("score_after", event.score)
			return head + "POINT %s -> %d-%d%s" % [_team(event.team), int(after[0]), int(after[1]),
				"" if event.cause == "point" else " (%s)" % event.cause]
		"set_end":
			return head + "SET %d to %s, %d-%d%s" % [event.set_number, _team(event.team), int(event.score[0]),
				int(event.score[1]), "" if event.cause.is_empty() else " (%s)" % event.cause]
		"match_end":
			var sets: Array = event.details.get("sets_won", [0, 0])
			return head + "MATCH to %s, %d-%d in sets" % [_team(event.team), int(sets[0]), int(sets[1])]
		"timeout", "tactic_change", "set_lineup", "libero_change":
			return head + "%s %s %s%s" % [event.type.to_upper().replace("_", " "), _team(event.team),
				_command_summary(event), "" if event.cause.is_empty() else " (%s)" % event.cause]
		"substitution":
			var outs: Array = event.details.get("players_out", [])
			var ins: Array = event.details.get("players_in", [])
			var swaps: Array = []
			for i in range(mini(outs.size(), ins.size())):
				swaps.append("%s off, %s on" % [_name(outs[i]), _name(ins[i])])
			return head + "SUBSTITUTION %s: %s%s" % [_team(event.team), "; ".join(swaps),
				"" if event.cause.is_empty() else " (%s)" % event.cause]
		"libero_replacement":
			if str(event.details.get("direction", "")) == "exchange":
				return head + "LIBERO %s exchange: %s on for %s at P%d" % [_team(event.team),
					_name(event.details.get("libero", "")), _name(event.details.get("libero_out", "")), int(event.details.get("position", 0))]
			return head + "LIBERO %s %s: %s for %s at P%d" % [_team(event.team), str(event.details.get("direction", "")),
				_name(event.details.get("libero", "")), _name(event.details.get("player", "")), int(event.details.get("position", 0))]
		"forced_removal":
			var removed: Array = event.details.get("players_out", [])
			return head + "REMOVAL %s: %s (%s) -> %s%s" % [_team(event.team), _name(removed[0] if not removed.is_empty() else ""),
				str(event.details.get("removal", "")), str(event.details.get("outcome", "")),
				(", %s on" % _name(event.details["player_in"])) if event.details.has("player_in") else ""]
		"injury":
			var days := int(event.details.get("days", 0))
			return head + "INJURY %s: %s, %s (%s): out for %d day%s%s" % [_team(event.team), _name(event.details.get("athlete", "")),
				str(event.details.get("injury", "")), str(event.details.get("during", "")), days, "" if days == 1 else "s",
				"; the rally is played again" if bool(event.details.get("replayed", false)) else ", plays on"]
		"sanction":
			var member := str(event.details.get("member", ""))
			return head + "SANCTION %s%s: %s -> %s (rule %s)" % [_team(event.team),
				(" " + _name(member)) if not member.is_empty() else "", str(event.details.get("conduct", "")).replace("_", " "),
				str(event.details.get("sanction", "")).replace("_", " "), str(event.details.get("rule", ""))]
		"technical_timeout":
			return head + "TECHNICAL TIMEOUT at %d" % int(event.details.get("at", 0))
		"incomplete_set", "incomplete_match", "default":
			return head + "%s: %s" % [event.type.to_upper().replace("_", " "), _team(event.team)]
	# A touch.
	var line := head + "  %-7s %s (%s) -> %s" % [event.type.to_upper(), _name(event.actor), event.team, event.cause]
	var extras: Array = []
	for key in ["serve_type", "set_quality", "attack_type", "technique", "fault", "rule", "fault_kind"]:
		if event.details.has(key) and str(event.details[key]) != "":
			extras.append("%s=%s" % [key, str(event.details[key])])
	if not event.ball.is_empty():
		var origin: Vector3 = event.ball["origin"]
		var landing := event.ball_position_after(float(event.ball["duration"]))
		extras.append("ball %s -> %s in %.2fs" % [_xyz(origin), _xyz(landing), float(event.ball["duration"])])
	if not extras.is_empty():
		line += " [" + ", ".join(extras) + "]"
	return line

func _players(event: TimelineEvent) -> PackedStringArray:
	var lines := PackedStringArray()
	for slot in ["a", "b"]:
		var parts: Array = []
		for player in event.players:
			if str(player.get("team", "")) != slot:
				continue
			var position: Vector3 = player.get("position", Vector3.ZERO)
			var action := str(player.get("action", ""))
			parts.append("%s %s%s" % [_short(_name(player.get("athlete", ""), str(player.get("name", "")))), _xz(position),
				(" " + action) if not action.is_empty() else ""])
		if not parts.is_empty():
			lines.append("      %s: %s" % [slot, "; ".join(parts)])
	return lines

## An athlete's name from their key, once the timeline has been read.
func name_of(key: String) -> String:
	return _name(key)

func _learn_names(event: TimelineEvent) -> void:
	for player in event.players:
		var key := str(player.get("athlete", ""))
		if not key.is_empty():
			_names[key] = str(player.get("name", key))
	var names: Dictionary = event.details.get("names", {})
	for key in names:
		_names[key] = names[key]

func _name(key: Variant, fallback: String = "") -> String:
	var text := str(key)
	if text.is_empty():
		return fallback if not fallback.is_empty() else "-"
	return str(_names.get(text, fallback if not fallback.is_empty() else text))

static func _short(full_name: String) -> String:
	var parts := full_name.split(" ")
	if parts.size() < 2:
		return full_name
	return "%s.%s" % [parts[0].left(1), parts[parts.size() - 1]]

func _team(slot: Variant) -> String:
	return str(_team_names.get(str(slot), str(slot)))

static func _command_summary(event: TimelineEvent) -> String:
	if event.details.has("tactic_key"):
		return "%s=%s" % [event.details["tactic_key"], str(event.details["tactic_value"])]
	if event.details.has("libero"):
		return "libero %s" % event.details["libero"]
	return ""

static func _end(side: float) -> String:
	return "-x" if side < 0.0 else "+x"

static func _clock(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]

static func _xyz(value: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [value.x, value.y, value.z]

static func _xz(value: Vector3) -> String:
	return "(%.1f,%.1f)" % [value.x, value.z]
