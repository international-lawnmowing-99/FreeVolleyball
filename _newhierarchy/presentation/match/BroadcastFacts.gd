class_name BroadcastFacts
extends RefCounted

## What the broadcast package says (U12, docs/ui-design.md §8.14), worked out from a
## MatchTimeline up to the event being played back and never past it (§6.11: the score has one
## source): the set's points in order for the point-by-point chart (§7.8), the current run, the
## last rally's length, set point and match point from the RulesProfile, how a point was won
## (Kill, Block, Ace, Tip, or the other side's error) with its how-line and the player's match
## numbers, the numbers on the players' discs and the block in the air for the broadcast court.
## Pure functions of the timeline (AGENTS.md rule 4); the views only draw what these return.

## Touch events that count as a contact in a rally's length.
const CONTACTS := ["serve", "receive", "dig", "set", "spike", "block"]
## Tags for the point graphic, by how the point was won.
const KILL := "Kill"
const TIP := "Tip"
const BLOCK := "Block"
const ACE := "Ace"
const ERROR := "Error"
## Tags that get the full point graphic (the player, the how-line, the numbers); an error gets
## only its tag and the ticker line (§8.14).
const FEATURED := [KILL, TIP, BLOCK, ACE]
## The block jump as the broadcast court draws it: how far either side of the block it shows.
const BLOCK_AIR := 0.45
const ATTACK_WORDS := {"spike": "Hit hard", "controlled": "Controlled swing", "tip": "Tip", "tool": "Off the block",
	"recycle": "Played off the block"}
const SERVE_WORDS := {"jump": "Jump serve", "float": "Float serve", "underarm": "Underarm serve"}

## The number on each athlete's disc: {athlete key: number}, 1 up within each team, in the
## order of the athlete keys the timeline's line-ups name. A stand-in for shirt numbers, which
## athletes don't have yet; stable through a match.
static func squad_numbers(timeline: MatchTimeline) -> Dictionary:
	var by_team := {}
	for event in timeline.events:
		if event.type != "lineup":
			continue
		var keys: Array = by_team.get(event.team, [])
		for key in (event.details.get("names", {}) as Dictionary).keys():
			if not keys.has(str(key)):
				keys.append(str(key))
		by_team[event.team] = keys
	var numbers := {}
	for slot in by_team:
		var keys: Array = by_team[slot]
		keys.sort()
		for i in range(keys.size()):
			numbers[keys[i]] = i + 1
	return numbers

## The block nearest the clock `t` within BLOCK_AIR seconds, looking around event `index`
## (the last event passed) in the same rally: {"time", "team", "height" (the ball's height at
## the block)}, or {} when no block is in the air.
static func block_near(timeline: MatchTimeline, index: int, t: float) -> Dictionary:
	var events := timeline.events
	if events.is_empty():
		return {}
	var here := clampi(index, 0, events.size() - 1)
	var rally := events[here].rally
	for i in range(maxi(here - 6, 0), mini(here + 6, events.size())):
		var event: TimelineEvent = events[i]
		if event.type != "block" or event.rally != rally or absf(event.time - t) >= BLOCK_AIR:
			continue
		var height := 0.0
		if not event.ball.is_empty():
			height = (event.ball["origin"] as Vector3).y
		return {"time": event.time, "team": event.team, "height": height}
	return {}

## The set shown at event `index` (-1: before the match): the set of the last event passed.
static func set_at(timeline: MatchTimeline, index: int) -> int:
	if index < 0 or timeline.events.is_empty():
		return 1
	return timeline.events[mini(index, timeline.events.size() - 1)].set_number

## The points of set `set_number` played back by event `index`, in order: the scoring side's
## slot for each ("a" or "b"). Never includes a point the playback hasn't reached.
static func set_points(timeline: MatchTimeline, index: int, set_number: int) -> Array[String]:
	var points: Array[String] = []
	for i in range(mini(index + 1, timeline.events.size())):
		var event: TimelineEvent = timeline.events[i]
		if event.type == "point" and event.set_number == set_number:
			points.append(event.team)
	return points

## The run the last point belongs to: {"team": its side, "length": points in a row}; length 0
## before the set's first point.
static func current_run(points: Array[String]) -> Dictionary:
	if points.is_empty():
		return {"team": "", "length": 0}
	var team: String = points.back()
	var length := 0
	for i in range(points.size() - 1, -1, -1):
		if points[i] != team:
			break
		length += 1
	return {"team": team, "length": length}

## The last rally finished by event `index`: {"rally", "contacts", "seconds", "point" (the
## point event's index)}, or {} when no rally has been played back to its point.
static func last_rally(timeline: MatchTimeline, index: int) -> Dictionary:
	var events := timeline.events
	for i in range(mini(index, events.size() - 1), -1, -1):
		if events[i].type != "point":
			continue
		var rally := events[i].rally
		var contacts := 0
		var first := -1.0
		for j in range(i, -1, -1):
			var event: TimelineEvent = events[j]
			if event.rally != rally:
				break
			if event.type in CONTACTS and not (event.type == "block" and event.cause == "no_touch"):
				contacts += 1
				first = event.time
		return {"rally": rally, "contacts": contacts, "seconds": maxf(events[i].time - first, 0.0) if first >= 0.0 else 0.0, "point": i}
	return {}

## Sets each side had won before set `set_number`, from the set ends played back by `index`: [a, b].
static func sets_before(timeline: MatchTimeline, index: int, set_number: int) -> Array:
	var sets := [0, 0]
	for i in range(mini(index + 1, timeline.events.size())):
		var event: TimelineEvent = timeline.events[i]
		if event.type == "set_end" and event.set_number < set_number:
			sets[0 if event.team == "a" else 1] += 1
	return sets

## Set point or match point for the score shown: {"slot", "kind" ("set", "match", "set_won",
## "match_won")} for the side the next point would give the set to (or that has just won it),
## or {} for neither. `points` are [a, b] as played back and `sets` the sets each side won
## before this one (sets_before); the target (25, or the deciding set's 15), the lead needed
## (2) and the sets to win come from `rules`.
static func point_tag(rules: RulesProfile, set_number: int, points: Array, sets: Array) -> Dictionary:
	if rules == null:
		rules = RulesProfile.new()
	var target := rules.points_for_set(set_number)
	for i in range(2):
		var own := int(points[i])
		var other := int(points[1 - i])
		var takes_match := int(sets[i]) + 1 >= rules.sets_to_win
		var slot := "a" if i == 0 else "b"
		if own >= target and own >= other + rules.lead_needed:
			return {"slot": slot, "kind": "match_won" if takes_match else "set_won"}
	for i in range(2):
		var own := int(points[i]) + 1
		var other := int(points[1 - i])
		if own >= target and own >= other + rules.lead_needed:
			return {"slot": "a" if i == 0 else "b", "kind": "match" if int(sets[i]) + 1 >= rules.sets_to_win else "set"}
	return {}

## How the point at event `point_index` was won, from its rally's touches: {"tag" (KILL, TIP,
## BLOCK, ACE, ERROR or "" for none of those), "team" (who won it), "actor" (the player it is
## credited to, or who erred), "touch" (that touch's event index), "how" (a plain line), "speed"
## (km/h of the decisive ball, 0 when unknown)}.
static func point_story(timeline: MatchTimeline, point_index: int, names: Dictionary = {}) -> Dictionary:
	var events := timeline.events
	var point: TimelineEvent = events[point_index]
	var winner := point.team
	var touches: Array[int] = []
	for j in range(point_index - 1, -1, -1):
		if events[j].rally != point.rally:
			break
		if events[j].type in CONTACTS or events[j].type == "fault":
			touches.push_front(j)
	var story := {"tag": "", "team": winner, "actor": "", "touch": -1, "how": "", "speed": 0.0}
	# The winner's last contact, and what the losing side did after it.
	var last_win := -1
	for j in touches:
		if events[j].team == winner and events[j].type != "fault":
			last_win = j
	for j in touches:
		var event: TimelineEvent = events[j]
		if j < last_win or event.team == winner:
			continue
		if event.type == "fault" or (event.type in ["spike", "serve"]) or (event.type == "block" and event.cause == "blocking_error"):
			story["tag"] = ERROR
			story["actor"] = event.actor
			story["touch"] = j
			story["how"] = _error_words(event, names)
	if story["tag"] == ERROR or last_win < 0:
		if last_win < 0 and story["tag"] == "" and not touches.is_empty():
			story["tag"] = ERROR
			story["touch"] = touches.back()
			story["actor"] = events[touches.back()].actor
			story["how"] = _error_words(events[touches.back()], names)
		return story
	var decisive: TimelineEvent = events[last_win]
	story["actor"] = decisive.actor
	story["touch"] = last_win
	story["speed"] = _speed(decisive)
	match decisive.type:
		"spike":
			var kind := str(decisive.details.get("attack_type", "spike"))
			story["tag"] = TIP if kind == "tip" else KILL
			var parts: Array[String] = ["%s from zone %d" % [str(ATTACK_WORDS.get(kind, "Attack")), attack_zone(decisive, timeline.court_geometry())]]
			for j in touches:
				if j > last_win and events[j].type == "block" and events[j].team != winner:
					parts.append("past %s's block" % _surname(names, events[j].actor) if events[j].cause == "no_touch"
						else "off %s's block" % _surname(names, events[j].actor))
					break
			if story["speed"] > 0.0 and kind != "tip":
				parts.append("%d km/h" % roundi(story["speed"]))
			story["how"] = " · ".join(parts)
		"block":
			if decisive.cause == "kill_block":
				story["tag"] = BLOCK
				var attacker := ""
				for j in range(touches.size() - 1, -1, -1):
					if touches[j] < last_win and events[touches[j]].type == "spike":
						attacker = events[touches[j]].actor
						break
				story["how"] = "Stuffed %s's attack" % _surname(names, attacker) if attacker != "" else "Stuffed at the net"
		"serve":
			story["tag"] = ACE
			var parts: Array[String] = [str(SERVE_WORDS.get(str(decisive.details.get("serve_type", "")), "Serve"))]
			var speed := float(decisive.details.get("serve_speed_kmh", story["speed"]))
			story["speed"] = speed
			for j in touches:
				if j > last_win and events[j].type == "receive":
					parts.append("%s %s" % [_surname(names, events[j].actor),
						"couldn't reach it" if events[j].cause == "not_reached" else "couldn't control the pass"])
					break
			if speed > 0.0:
				parts.append("%d km/h" % roundi(speed))
			story["how"] = " · ".join(parts)
	return story

## The court zone (1 to 6) an attack was hit from, from its contact point and the attacking
## side's view (front row 4, 3, 2 from left to right; back row 5, 6, 1).
static func attack_zone(event: TimelineEvent, court: CourtGeometry) -> int:
	if event.ball.is_empty():
		return 4
	var contact: Vector3 = event.ball["origin"]
	var side := -1.0 if contact.x < 0.0 else 1.0
	var relative := CourtGeometry.to_team_relative(contact, side)
	var third := court.half_width / 3.0
	var front := relative.x < court.attack_line
	if relative.z > third:
		return 4 if front else 5
	if relative.z < -third:
		return 2 if front else 1
	return 3 if front else 6

## One player's numbers in the match up to event `index`, from the points played back:
## {"points", "kills", "attacks", "attack_errors", "blocks", "aces", "efficiency" (kills less
## errors over attacks, 0–1; 0 with no attacks)}.
static func player_numbers(timeline: MatchTimeline, index: int, actor: String) -> Dictionary:
	var numbers := {"points": 0, "kills": 0, "attacks": 0, "attack_errors": 0, "blocks": 0, "aces": 0, "efficiency": 0.0}
	var last_point := -1
	for i in range(mini(index, timeline.events.size() - 1), -1, -1):
		if timeline.events[i].type == "point":
			last_point = i
			break
	for i in range(last_point + 1):
		var event: TimelineEvent = timeline.events[i]
		if event.type == "spike" and event.actor == actor:
			numbers["attacks"] += 1
		if event.type != "point":
			continue
		var story := point_story(timeline, i)
		if str(story["actor"]) != actor:
			continue
		match str(story["tag"]):
			KILL, TIP:
				numbers["kills"] += 1
				numbers["points"] += 1
			BLOCK:
				numbers["blocks"] += 1
				numbers["points"] += 1
			ACE:
				numbers["aces"] += 1
				numbers["points"] += 1
			ERROR:
				if timeline.events[int(story["touch"])].type == "spike":
					numbers["attack_errors"] += 1
	if int(numbers["attacks"]) > 0:
		numbers["efficiency"] = float(int(numbers["kills"]) - int(numbers["attack_errors"])) / float(numbers["attacks"])
	return numbers

## The three numbers the point graphic shows for a `tag`: [[value text, label], …].
static func featured_numbers(tag: String, numbers: Dictionary) -> Array:
	var efficiency := "%d%%" % roundi(float(numbers["efficiency"]) * 100.0)
	match tag:
		BLOCK:
			return [_count(numbers, "blocks", "block"), _count(numbers, "points", "point"), _count(numbers, "kills", "kill")]
		ACE:
			return [_count(numbers, "aces", "ace"), _count(numbers, "points", "point"), _count(numbers, "kills", "kill")]
	return [_count(numbers, "kills", "kill"), [efficiency, "attack efficiency"], _count(numbers, "points", "point")]

static func _count(numbers: Dictionary, key: String, one: String) -> Array:
	var value := int(numbers[key])
	return [str(value), one if value == 1 else key]

## Every athlete's full name the timeline's line-ups give: {key: "First Last"}.
static func names_of(timeline: MatchTimeline) -> Dictionary:
	var names := {}
	for event in timeline.events:
		if event.type == "lineup":
			names.merge(event.details.get("names", {}))
	return names

static func _surname(names: Dictionary, key: String) -> String:
	var full := str(names.get(key, ""))
	if full == "":
		return "their"
	var parts := full.split(" ", false)
	return parts[parts.size() - 1]

static func _speed(event: TimelineEvent) -> float:
	if event.ball.is_empty():
		return 0.0
	return (event.ball["velocity"] as Vector3).length() * 3.6

static func _error_words(event: TimelineEvent, names: Dictionary) -> String:
	var who := _surname(names, event.actor) if event.actor != "" else ""
	match event.type:
		"serve":
			return "%s missed the serve" % who
		"spike":
			return "%s's attack went wrong" % who
		"block":
			return "%s touched the net blocking" % who
		"fault":
			return "Fault: %s" % RallyTrace.plain(event.cause)
	return "%s: %s" % [who, RallyTrace.plain(event.cause)]
