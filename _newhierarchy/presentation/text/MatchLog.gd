class_name MatchLog
extends RefCounted

## Turns a MatchTimeline into the match log's messages (R2c): for every moment, what was
## intended, how it was carried out and with which rolls, what the ball did, and where every
## player was and is going. It reads only the timeline (AGENTS.md rule 4). The choices and rolls
## come from each event's `trace` and `facts`, which a match recorded in detail has; a timeline
## loaded from a save has neither, and its log says what the events themselves do.
##
## A message is {"id", "type", "phase", "team" ("a", "b" or ""), "actor" (athlete key or ""),
## "outcome" ("good", "bad" or ""), "text", "rows"}. `rows` is the detail under it:
## [{"text", "team", "actor"}]. Every attribute but the text can be muted (Filter).

## Message types, in the order the panel lists them.
const TYPES := {
	"intention": "Intention", "read": "Read", "check": "Rule check", "execution": "Execution", "ball": "Ball struck",
	"movement": "Movement", "condition": "Condition", "call": "Call", "match": "Score and match",
}
const PHASES := {
	"between rallies": "Between rallies", "serve": "Serve", "receive": "Receive", "set": "Set", "attack": "Attack",
	"block": "Block", "dig": "Dig", "fault": "Fault", "landing": "Ball down", "point": "Point",
}
const OUTCOMES := {"good": "Came off", "bad": "Went wrong", "": "No result"}
## The sim's event types that are a touch, and the phase each belongs to.
const TOUCH_PHASES := {
	"serve": "serve", "net_cord": "serve", "receive": "receive", "dig": "dig", "set": "set", "spike": "attack",
	"block": "block", "fault": "fault", "landing": "landing",
}
## Planner phases that aren't the log's own.
const NOTE_PHASES := {"net_cord": "serve"}

const RESULTS := {
	"serve": {"in_play": "in play", "fault": "missed the serve"},
	"receive": {"perfect": "perfect pass", "playable": "playable pass", "shank": "shanked it", "fault": "handling fault",
		"attackable_overpass": "overpassed, right on the net", "free_ball_overpass": "overpassed, a free ball", "overpass_out": "sent it over and out",
		"not_reached": "couldn't get to it"},
	"set": {"perfect": "perfect set", "imperfect_own_side": "off target, on our side", "imperfect_over_net": "drifted over the net",
		"fault": "handling fault", "free_ball_over": "free ball over"},
	"spike": {"in_play": "over the net", "error": "attack error", "into_net": "into the net, but still alive"},
	"block": {"no_touch": "no touch", "snick": "brushed the fingertips", "deflection": "slowed it for the defence", "reflection": "sent it back, coverable",
		"kill_block": "straight down: stuffed", "blocking_error": "went into the net"},
	"landing": {"in": "landed in", "out": "landed out"},
	"net_cord": {"over": "clipped the tape and rolled over"},
}
const GOOD := ["perfect", "playable", "in_play", "deflection", "reflection", "kill_block", "over", "free_ball_over"]
const NEUTRAL := ["in", "out", "no_touch", "snick"]

var timeline: MatchTimeline
var _printer := TimelineTextPrinter.new()

func _init(_timeline: MatchTimeline = null) -> void:
	set_timeline(_timeline if _timeline != null else MatchTimeline.new())

func set_timeline(_timeline: MatchTimeline) -> void:
	timeline = _timeline
	learn()

## Reads the names again after the timeline has grown.
func learn() -> void:
	_printer.learn(timeline)

func name_of(key: String) -> String:
	return _printer.name_of(key)

func team_name(slot: String) -> String:
	return str(timeline.team_names.get(slot, slot))

## The athletes named so far: [{"key", "name", "team"}], by team and then name.
func players() -> Array[Dictionary]:
	var found := {}
	for event in timeline.events:
		for key in event.details.get("names", {}):
			found[key] = {"key": str(key), "name": str(event.details["names"][key]), "team": event.team}
	var result: Array[Dictionary] = []
	result.assign(found.values())
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["team"], a["name"], a["key"]] < [b["team"], b["name"], b["key"]])
	return result

## The events rally by rally: [{"rally", "first", "last"}] (event indices), the line-ups and the
## toss before the first rally in a group of their own (rally 0).
func groups() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(timeline.events.size()):
		var rally: int = timeline.events[i].rally
		if result.is_empty() or int(result.back()["rally"]) != rally:
			result.append({"rally": rally, "first": i, "last": i})
		else:
			result.back()["last"] = i
	return result

## A rally's own line, as it stands at event `upto` (so it doesn't give the point away).
func group_title(group: Dictionary, upto: int) -> String:
	var first: TimelineEvent = timeline.events[int(group["first"])]
	if int(group["rally"]) == 0:
		return "Before the match"
	var title := "Set %d, rally %d, %d-%d" % [first.set_number, int(group["rally"]), int(first.score[0]), int(first.score[1])]
	for i in range(int(group["first"]), mini(int(group["last"]), upto) + 1):
		var event: TimelineEvent = timeline.events[i]
		if event.type == "rally_start":
			title = "Set %d, rally %d, %d-%d: %s serves for %s" % [event.set_number, event.rally, int(event.score[0]), int(event.score[1]),
				name_of(event.actor), team_name(event.team)]
		elif event.type == "point":
			title += "  -> point %s" % team_name(event.team)
	return title

## U4: one event as the live screen's ticker says it (docs/ui-design.md §8.8): a plain line
## ("Rossi attacks: attack error"), never coordinates, rolls or enum names. "" for an event
## the ticker passes over.
func ticker_line(index: int) -> String:
	var event: TimelineEvent = timeline.events[index]
	var who := name_of(event.actor) if event.actor != "" else ""
	var team := team_name(event.team)
	var details := event.details
	match event.type:
		"coin_toss":
			return "%s serve first" % team_name(str(details.get("first_server", "")))
		"lineup":
			return "%s line up" % team
		"rally_start":
			return "%s serves for %s" % [who, team]
		"point":
			var after: Array = details.get("score_after", event.score)
			var own := 0 if event.team == "a" else 1
			return "Point %s, %d–%d" % [team, int(after[own]), int(after[1 - own])]
		"set_end":
			return "Set %d to %s, %d–%d" % [event.set_number, team, maxi(int(event.score[0]), int(event.score[1])),
				mini(int(event.score[0]), int(event.score[1]))]
		"match_end":
			var sets: Array = details.get("sets_won", [0, 0])
			return "%s win the match, %d–%d in sets" % [team, maxi(int(sets[0]), int(sets[1])), mini(int(sets[0]), int(sets[1]))]
		"side_switch":
			return "The teams change ends"
		"timeout":
			return "Timeout, %s" % team
		"technical_timeout":
			return "Technical timeout"
		"tactic_change":
			return "%s change their tactics" % team
		"set_lineup":
			return "%s set their six" % team
		"libero_change":
			return "%s change their libero" % team
		"substitution":
			var outs: Array = details.get("players_out", [])
			var ins: Array = details.get("players_in", [])
			var swaps: Array[String] = []
			for i in range(mini(outs.size(), ins.size())):
				swaps.append("%s for %s" % [name_of(str(ins[i])), name_of(str(outs[i]))])
			return "Substitution, %s: %s" % [team, ", ".join(swaps)]
		"libero_replacement":
			var libero := name_of(str(details.get("libero", "")))
			var other := name_of(str(details.get("libero_out" if str(details.get("direction", "")) == "exchange" else "player", "")))
			return "%s comes on for %s" % [libero, other] if str(details.get("direction", "")) != "out" else "%s comes back on for %s" % [other, libero]
		"forced_removal":
			var removed: Array = details.get("players_out", [])
			return "%s has to come off" % name_of(str(removed[0])) if not removed.is_empty() else "%s lose a player" % team
		"injury":
			return "%s is hurt (%s)" % [name_of(str(details.get("athlete", ""))), str(details.get("injury", "")).replace("_", " ")]
		"sanction":
			return "%s: %s for %s" % [team, str(details.get("sanction", "")).replace("_", " "), str(details.get("conduct", "")).replace("_", " ")]
		"incomplete_set", "incomplete_match", "default":
			return "%s: %s" % [RallyTrace.plain(event.type).capitalize(), team]
	if not TOUCH_PHASES.has(event.type):
		return ""
	var known: Dictionary = RESULTS.get("receive" if event.type == "dig" else event.type, {})
	var result := str(known.get(event.cause, RallyTrace.plain(event.cause)))
	match event.type:
		"serve":
			return "%s serves" % who if event.cause == "in_play" else "%s: %s" % [who, result]
		"set":
			var target := str(event.details.get("target_attacker_name", event.facts.get("target_attacker_name", "")))
			return "%s sets for %s" % [who, target] if target != "" and event.cause == "perfect" else "%s sets: %s" % [who, result]
		"spike":
			return "%s attacks" % who if event.cause == "in_play" else "%s attacks: %s" % [who, result]
		"receive":
			return "%s passes: %s" % [who, result]
		"dig":
			return "%s digs: %s" % [who, result]
		"block":
			return "%s blocks: %s" % [who, result]
		"fault":
			return "Fault: %s" % RallyTrace.plain(event.cause)
		"landing":
			return "The ball %s" % result
	return "%s: %s" % [who, result] if who != "" else result.capitalize()

## Every message of one event, in the order things happened.
func messages_for(index: int) -> Array[Dictionary]:
	var event: TimelineEvent = timeline.events[index]
	var result: Array[Dictionary] = []
	if not TOUCH_PHASES.has(event.type):
		_add_match_event(result, event)
	else:
		var phase: String = TOUCH_PHASES[event.type]
		_add_notes(result, event, false)
		result.append(_message("execution", phase, event.team, event.actor, _execution_text(event), _execution_rows(event), _outcome(event)))
		if not event.ball.is_empty():
			result.append(_ball_message(event, phase))
		_add_notes(result, event, true)
		if event.trace.is_empty():
			_add_recorded_movement(result, event, phase)
	for i in range(result.size()):
		result[i]["id"] = "%d:%d:%s" % [index, i, result[i]["type"]]
	return result

func _add_match_event(result: Array[Dictionary], event: TimelineEvent) -> void:
	var phase := "between rallies"
	var type := "match"
	if event.type == "point":
		phase = "point"
	elif not event.type in ["coin_toss", "lineup", "side_switch", "set_end", "match_end", "rally_start"]:
		type = "call"
	elif event.type == "rally_start":
		phase = "serve"
	_add_notes(result, event, false)
	# The line already names the team and the player, so the message needs no actor of its own
	# unless one player made it happen.
	var rows: Array = []
	if event.type != "lineup":
		for key in event.details:
			rows.append(_row("%s: %s" % [RallyTrace.plain(str(key)), _value(event.details[key])]))
	else:
		var positions: Array = event.details.get("positions", [])
		for i in range(positions.size()):
			rows.append(_row("P%d %s" % [i + 1, name_of(str(positions[i]))], event.team, str(positions[i])))
	result.append(_message(type, phase, event.team, event.actor, _printer.describe_body(event), rows))

func _add_notes(result: Array[Dictionary], event: TimelineEvent, after: bool) -> void:
	for note in event.trace:
		if bool(note["after"]) != after or str(note["type"]) == RallyTrace.ROLL:
			continue
		var rows: Array = []
		for row in note["rows"]:
			rows.append(_row(row) if row is String else row)
		var phase := str(note["phase"])
		result.append(_message(str(note["type"]), str(NOTE_PHASES.get(phase, phase)), str(note["team"]), str(note["actor"]), str(note["text"]), rows))

## "rolled 12 against a difficulty of 40: shanked it".
func _execution_text(event: TimelineEvent) -> String:
	var shorts := PackedStringArray()
	for note in event.trace:
		if str(note["type"]) == RallyTrace.ROLL and str(note.get("short", "")) != "":
			shorts.append(str(note["short"]))
	var text := _result_text(event)
	return "%s: %s" % [", ".join(shorts), text] if not shorts.is_empty() else text

func _result_text(event: TimelineEvent) -> String:
	if event.type == "fault":
		return "fault: %s%s" % [RallyTrace.plain(event.cause), " (rule %s)" % str(event.details["rule"]) if event.details.has("rule") else ""]
	var known: Dictionary = RESULTS.get("receive" if event.type == "dig" else event.type, {})
	var text := str(known.get(event.cause, RallyTrace.plain(event.cause)))
	var facts := event.facts if not event.facts.is_empty() else event.details
	match event.type:
		"serve":
			if facts.has("serve_speed_kmh"):
				text += ", a %s serve at %.0f km/h" % [str(facts.get("serve_type", "")), float(facts["serve_speed_kmh"])]
			if facts.has("fault_kind"):
				text += " (%s)" % RallyTrace.plain(str(facts["fault_kind"]))
			elif not bool(facts.get("lands_in", true)):
				text += ", heading out"
		"receive", "dig":
			if facts.has("miss_distance"):
				text += ", %.1f m from the aim" % float(facts["miss_distance"])
		"set":
			if str(facts.get("target_attacker_name", "")) != "":
				text += " for %s on the %s" % [str(facts["target_attacker_name"]), str(facts.get("set_lane", ""))]
		"spike":
			if facts.has("spike_speed_kmh"):
				text += ", a %s at %.0f km/h" % [{"controlled": "controlled swing", "tool": "swing at the hands", "recycle": "soft ball into the block"}.get(
					str(facts.get("attack_type", "spike")), str(facts.get("attack_type", "spike"))), float(facts["spike_speed_kmh"])]
			if facts.has("error_kind"):
				text += " (%s)" % RallyTrace.plain(str(facts["error_kind"]))
			elif not bool(facts.get("lands_in", true)):
				text += ", heading out"
		"block":
			if str(facts.get("reason", "")) != "":
				text += " (%s)" % RallyTrace.plain(str(facts["reason"]))
		"landing":
			text += " at %s" % RallyTrace.at(event.ball_position_after(float(event.ball["duration"]))) if not event.ball.is_empty() else ""
			if facts.has("receive_call") and str(facts["receive_call"]) == "both_leave":
				text += ": the receivers left it to each other"
	return text

## The dice, then everything else the attempt worked out.
func _execution_rows(event: TimelineEvent) -> Array:
	var rows: Array = []
	for note in event.trace:
		if str(note["type"]) == RallyTrace.ROLL:
			rows.append(_row(str(note["text"])))
	var facts := event.facts if not event.facts.is_empty() else event.details
	for key in facts:
		if str(key) != "ball_snapshot":
			rows.append(_row("%s: %s" % [RallyTrace.plain(str(key)), _value(facts[key])]))
	return rows

func _ball_message(event: TimelineEvent, phase: String) -> Dictionary:
	var origin: Vector3 = event.ball["origin"]
	var velocity: Vector3 = event.ball["velocity"]
	var gravity_scale := float(event.ball.get("gravity_scale", 1.0))
	var duration := float(event.ball["duration"])
	var end := event.ball_position_after(duration)
	var peak_time := clampf(velocity.y / (BallFlight.GRAVITY * maxf(gravity_scale, 0.01)), 0.0, duration)
	return _message("ball", phase, event.team, event.actor, "ball %s %s at %.1f m -> %s at %.1f m in %.2f s" % [
		"falls from" if event.type == "landing" else "struck at", RallyTrace.at(origin), origin.y, RallyTrace.at(end), end.y, duration], [
		_row("leaves at %.1f m/s (%.0f km/h), velocity %s" % [velocity.length(), velocity.length() * 3.6, _value(velocity)]),
		_row("peaks at %.2f m after %.2f s" % [event.ball_position_after(peak_time).y, peak_time]),
		_row("gravity x%.2f%s" % [gravity_scale, " (topspin pulls it down harder)" if gravity_scale > 1.0 else ""])])

## The movement of a timeline without notes (a saved match): each player's recorded path.
func _add_recorded_movement(result: Array[Dictionary], event: TimelineEvent, phase: String) -> void:
	for slot in ["a", "b"]:
		var rows: Array = []
		for player in event.players:
			if str(player.get("team", "")) != slot:
				continue
			var from: Vector3 = player["position"]
			var path: Array = player.get("path", [])
			var to := Vector3(float(path.back()[1]), 0.0, float(path.back()[3])) if not path.is_empty() else from
			rows.append(_row("%s  %s%s" % [str(player.get("name", "")), RallyTrace.at(from),
				" holds" if Vector2(to.x - from.x, to.z - from.z).length() < 0.05 else " -> %s by the next contact" % RallyTrace.at(to)],
				slot, str(player.get("athlete", ""))))
		if not rows.is_empty():
			result.append(_message("movement", phase, slot, "", "%s move" % team_name(slot), rows))

static func _outcome(event: TimelineEvent) -> String:
	if event.cause in NEUTRAL:
		return ""
	return "good" if event.cause in GOOD else "bad"

static func _message(type: String, phase: String, team: String, actor: String, text: String, rows: Array, outcome: String = "") -> Dictionary:
	return {"id": "", "type": type, "phase": phase, "team": team, "actor": actor, "outcome": outcome, "text": text, "rows": rows}

static func _row(text: String, team: String = "", actor: String = "") -> Dictionary:
	return {"text": text, "team": team, "actor": actor}

## A recorded value as text: numbers short, points as (x, y, z).
func _value(value: Variant) -> String:
	if value is float:
		return "%.3f" % value
	if value is Vector3:
		return "(%.2f, %.2f, %.2f)" % [value.x, value.y, value.z]
	if value is Dictionary:
		if value.size() == 3 and value.has("x") and value.has("y") and value.has("z"):
			return _value(Vector3(float(value["x"]), float(value["y"]), float(value["z"])))
		var parts := PackedStringArray()
		for key in value:
			parts.append("%s %s" % [RallyTrace.plain(str(key)), _value(value[key])])
		return "{%s}" % ", ".join(parts)
	if value is Array:
		var parts := PackedStringArray()
		for item in value:
			parts.append(_value(item))
		return "[%s]" % ", ".join(parts)
	if value is bool:
		return "yes" if value else "no"
	return _printer.name_of(str(value)) if value is String and value != "" else str(value)


## What is muted. A message shows when none of its attributes is muted; its rows about single
## players follow the team and player mutes, and a message that is only a list of players
## (a team's movement) goes when all of them are muted.
class Filter:
	extends RefCounted

	const ATTRIBUTES: Array[String] = ["team", "phase", "type", "actor", "outcome"]

	## Attribute -> {muted value: true}.
	var muted := {"team": {}, "phase": {}, "type": {}, "actor": {}, "outcome": {}}
	## Only messages with this text in them or in their rows ("" for all).
	var search: String = ""

	func set_muted(attribute: String, value: String, on: bool) -> void:
		if on:
			muted[attribute][value] = true
		else:
			muted[attribute].erase(value)

	func is_muted(attribute: String, value: String) -> bool:
		return muted[attribute].has(value)

	func visible_rows(message: Dictionary) -> Array:
		return (message["rows"] as Array).filter(func(row: Dictionary) -> bool:
			return not (str(row["actor"]) != "" and is_muted("actor", str(row["actor"]))) \
				and not (str(row["team"]) != "" and is_muted("team", str(row["team"]))))

	func shows(message: Dictionary) -> bool:
		for attribute in ["team", "phase", "type", "outcome"]:
			if is_muted(attribute, str(message[attribute])):
				return false
		var about_players: bool = str(message["actor"]) == "" and (message["rows"] as Array).any(func(row: Dictionary) -> bool: return str(row["actor"]) != "")
		if about_players:
			if not visible_rows(message).any(func(row: Dictionary) -> bool: return str(row["actor"]) != ""):
				return false
		elif is_muted("actor", str(message["actor"])):
			return false
		return search.strip_edges() == "" or _matches(message)

	func _matches(message: Dictionary) -> bool:
		var wanted := search.strip_edges()
		if str(message["text"]).containsn(wanted):
			return true
		return visible_rows(message).any(func(row: Dictionary) -> bool: return str(row["text"]).containsn(wanted))
