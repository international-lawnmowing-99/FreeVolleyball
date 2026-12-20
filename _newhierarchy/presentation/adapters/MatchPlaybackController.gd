class_name MatchPlaybackController
extends RefCounted

## The clock that plays a MatchTimeline to views (R3): the 2D helper, the 3D court, overlays
## and the text log all follow one controller, so they always show the same instant. It
## reads only the timeline (AGENTS.md rule 4) and accepts a timeline that grows while it
## plays (multiplayer seam 6): events appended later are picked up when the clock reaches
## them.
##
## Two ways to use it:
## - Play: advance(delta) moves the clock by delta × speed and emits `event_reached` for
##   each event passed, in order, exactly once per pass. A negative speed plays backwards
##   without emitting events (views re-sample state_at()).
## - Look: state_at(t) is a pure function of the timeline and t (docs/replay-viewer.md §2), so seeking
##   and playing give the same picture at the same time.
##
## Dead ball: the match clock keeps the real gaps between rallies (15 s, a timeout's 30 s, a
## set break), which are nothing to watch. Playing, the clock spends at most
## `dead_ball_hold` seconds of match time in such a gap and then jumps to where the players set
## off for the next serve (M15: the walk to it and the server's run-up are recorded with the
## line-up), or DEAD_BALL_LEAD before its end; seeking and state_at() still use the full clock.

signal event_reached(event: TimelineEvent)
signal time_changed(time: float)

## Events after which nothing moves until the next event: a rally's end and everything
## between rallies and sets. The gap after one of them is dead ball.
const DEAD_BALL_AFTER := {
	"point": true, "coin_toss": true, "lineup": true, "side_switch": true, "set_end": true, "match_end": true,
	"timeout": true, "substitution": true, "tactic_change": true, "libero_change": true,
	"libero_replacement": true, "set_lineup": true, "forced_removal": true, "injury": true,
	"incomplete_set": true, "incomplete_match": true, "default": true, "sanction": true,
	"technical_timeout": true,
}

var timeline: MatchTimeline
var time: float = 0.0
var speed: float = 1.0
var playing: bool = false
## Seconds of match time shown of a dead-ball gap before playing jumps to its end; negative
## plays the whole gap.
var dead_ball_hold: float = 1.5
## Seconds of a dead-ball gap's end still played after the jump.
const DEAD_BALL_LEAD: float = 1.5
## Index of the first event not yet passed (time > clock, or not yet reached).
var _next_index: int = 0

func _init(_timeline: MatchTimeline = null) -> void:
	timeline = _timeline if _timeline != null else MatchTimeline.new()

func play() -> void:
	playing = true

func pause() -> void:
	playing = false

## The end of what there is to see: the last event, and the players finishing their moves
## after a point (M15).
func end_time() -> float:
	if timeline.events.is_empty():
		return 0.0
	return tail_end(timeline.events.size() - 1)

## When the movement recorded with the point that event `index` belongs to is over; the
## event's own time if it isn't a point, or the set or match end that came with one.
func tail_end(index: int) -> float:
	var time_of: float = timeline.events[index].time
	while index >= 0 and timeline.events[index].time >= time_of:
		if timeline.events[index].type == "point":
			return maxf(time_of, _path_limit(timeline.events[index], false))
		index -= 1
	return time_of

## When the players set off for the serve of the `rally_start` at event `index`.
func lead_in_start(index: int) -> float:
	return minf(timeline.events[index].time, _path_limit(timeline.events[index], true))

static func _path_limit(event: TimelineEvent, earliest: bool) -> float:
	var limit: float = event.time
	for player in event.players:
		var path: Array = player.get("path", [])
		if not path.is_empty():
			limit = minf(limit, float(path.front()[0])) if earliest else maxf(limit, float(path.back()[0]))
	return limit

## The next rally's line-up after event `index` with only dead ball in between, or -1.
func _next_lineup(index: int) -> int:
	for i in range(index + 1, timeline.events.size()):
		if timeline.events[i].type == "rally_start":
			return i
		if not DEAD_BALL_AFTER.has(timeline.events[i].type):
			return -1
	return -1

## Moves the clock if playing; emits the events passed when going forwards.
func advance(delta: float) -> void:
	if not playing or is_zero_approx(delta * speed):
		return
	var target := time + delta * speed
	if speed > 0.0:
		var end := maxf(end_time(), time)
		target = minf(target, end)
		while true:
			while _next_index < timeline.events.size() and timeline.events[_next_index].time <= target:
				var event: TimelineEvent = timeline.events[_next_index]
				_next_index += 1
				time = event.time
				event_reached.emit(event)
			# A dead-ball gap shown for long enough: on to its end, carrying the rest of
			# this step past it.
			if dead_ball_hold < 0.0 or _next_index <= 0 or _next_index >= timeline.events.size():
				break
			var last: TimelineEvent = timeline.events[_next_index - 1]
			var held_until: float = last.time + dead_ball_hold
			var resume: float = timeline.events[_next_index].time - DEAD_BALL_LEAD
			var lineup := _next_lineup(_next_index - 1)
			if lineup >= 0:
				resume = minf(resume, lead_in_start(lineup))
			# Only once per gap: a clock already at the lead-in plays it out in real time (it
			# used to jump again every frame, all the way to the end of the next rally).
			if not DEAD_BALL_AFTER.has(last.type) or target <= held_until or resume <= held_until or time >= resume:
				break
			target = minf(resume + (target - maxf(held_until, time)), end)
			time = resume
		time = target
		if _next_index >= timeline.events.size() and time >= end:
			playing = false
	else:
		seek(maxf(target, 0.0))
		if time <= 0.0:
			playing = false
		return
	time_changed.emit(time)

## Jumps to `t` without emitting events; events at exactly `t` count as passed.
func seek(t: float) -> void:
	time = clampf(t, 0.0, maxf(end_time(), 0.0))
	_next_index = _first_after(time)
	time_changed.emit(time)

## Jumps to event `index` as just passed (several events can share a time, so seeking by
## time alone can't land between them). Emits nothing; a negative index is the start.
func seek_to_event(index: int) -> void:
	if index < 0 or timeline.events.is_empty():
		time = 0.0
		_next_index = 0
	else:
		index = mini(index, timeline.events.size() - 1)
		time = timeline.events[index].time
		_next_index = index + 1
	time_changed.emit(time)

## Index of the last event passed, or -1 at the start.
func current_index() -> int:
	return _next_index - 1

## Jumps to the next event (emitting it) or back to the previous one.
func step(direction: int = 1) -> void:
	if direction >= 0:
		if _next_index < timeline.events.size():
			var event: TimelineEvent = timeline.events[_next_index]
			_next_index += 1
			time = event.time
			event_reached.emit(event)
			time_changed.emit(time)
		return
	var index := _next_index - 2
	if index < 0:
		seek(0.0)
		_next_index = 0
		return
	time = timeline.events[index].time
	_next_index = index + 1
	time_changed.emit(time)

## The last event at or before the clock, or null.
func current_event() -> TimelineEvent:
	return timeline.events[_next_index - 1] if _next_index > 0 else null

## What the match looks like at `t`, from the timeline alone:
## {"time", "event" (the last event at or before t), "set", "score", "ball" (Vector3, or
## null when no ball is in flight), "flight" (the event whose ball that is, or null), "players" ({athlete key: {"team", "name", "position",
## "facing", "action"}}, moved in a straight line from one snapshot to the next within a
## rally)}.
func state_at(t: float) -> Dictionary:
	var index := _first_after(t) - 1
	var state := {"time": t, "event": null, "set": 1, "score": [0, 0], "ball": null, "flight": null, "players": {}}
	if index < 0:
		return state
	var event: TimelineEvent = timeline.events[index]
	state["event"] = event
	state["set"] = event.set_number
	state["score"] = event.score.duplicate()
	if event.type == "point":
		state["score"] = event.details.get("score_after", event.score)
	# The ball: the latest event with a flight that hasn't finished by t.
	for i in range(index, -1, -1):
		var flying: TimelineEvent = timeline.events[i]
		if flying.rally != event.rally or flying.type == "point":
			break
		if not flying.ball.is_empty():
			var elapsed := t - flying.time
			if elapsed <= float(flying.ball["duration"]) + 0.0001:
				state["ball"] = flying.ball_position_after(elapsed)
				state["flight"] = flying
			break
	# Players: along the paths recorded with the latest snapshot (M12, M15: each runs to where
	# the next one starts). In the lead-in to a serve, the next line-up's. Without paths (a
	# match played in the background), straight from one snapshot to the next in the rally.
	var from := _snapshot_at_or_before(index)
	var lineup := _next_lineup(index) if DEAD_BALL_AFTER.has(event.type) else -1
	if lineup >= 0 and t >= lead_in_start(lineup):
		from = lineup
	if from < 0:
		return state
	var a: TimelineEvent = timeline.events[from]
	var to := _snapshot_after(from)
	var weight := 0.0
	var next_positions := {}
	if to >= 0:
		var span: float = timeline.events[to].time - a.time
		weight = clampf((t - a.time) / span, 0.0, 1.0) if span > 0.0 else 0.0
		for player in timeline.events[to].players:
			next_positions[player["athlete"]] = player["position"]
	for player in a.players:
		var position: Vector3 = player["position"]
		var path: Array = player.get("path", [])
		if not path.is_empty():
			position = path_position(path, t)
		elif next_positions.has(player["athlete"]):
			position = position.lerp(next_positions[player["athlete"]], weight)
		state["players"][player["athlete"]] = {"team": player["team"], "name": player["name"],
			"position": position, "facing": player["facing"], "action": player["action"]}
	return state

## Where a recorded path ([[time, x, y, z], …], in time order) is at `t`: between its
## waypoints in a straight line, held at either end.
static func path_position(path: Array, t: float) -> Vector3:
	var first: Array = path[0]
	if t <= float(first[0]):
		return Vector3(float(first[1]), float(first[2]), float(first[3]))
	for i in range(1, path.size()):
		var b: Array = path[i]
		if t <= float(b[0]):
			var a: Array = path[i - 1]
			var span: float = float(b[0]) - float(a[0])
			var weight: float = (t - float(a[0])) / span if span > 0.0 else 1.0
			return Vector3(float(a[1]), float(a[2]), float(a[3])).lerp(Vector3(float(b[1]), float(b[2]), float(b[3])), weight)
	var last: Array = path.back()
	return Vector3(float(last[1]), float(last[2]), float(last[3]))

func _snapshot_at_or_before(index: int) -> int:
	for i in range(index, -1, -1):
		if not timeline.events[i].players.is_empty():
			return i
	return -1

## The next snapshot in the same rally as `index`, or -1.
func _snapshot_after(index: int) -> int:
	var rally := timeline.events[index].rally
	for i in range(index + 1, timeline.events.size()):
		var event: TimelineEvent = timeline.events[i]
		if event.rally != rally or event.type == "point":
			return -1
		if not event.players.is_empty():
			return i
	return -1

## Index of the first event later than `t` (binary search; events are in time order).
func _first_after(t: float) -> int:
	var low := 0
	var high := timeline.events.size()
	while low < high:
		var middle := (low + high) / 2
		if timeline.events[middle].time <= t:
			low = middle + 1
		else:
			high = middle
	return low
