class_name Calendar
extends RefCounted

## The in-game calendar (C1): the current date, a daily advance loop and a queue of
## events kept in per-day buckets. Scheduling adds to a day's bucket and a day's bucket
## is dropped once played, so nothing ever searches or removes from one big list (the
## GDD's slowest operation).
##
## Each day has a set of simulation flags (the GDD's "what to simulate"): the union of
## the standing daily flags and those of the day's events, so the world loop only runs
## what the day needs. Handlers registered per event kind run in scheduling order;
## within a day, events are ordered by their `order` and then by when they were added.
##
## Events are plain data: {"id", "day", "kind", "order", "flags": [...], "stop": bool,
## "data": {...}}. A "stop" event (a human team's match, an offer) ends advance_until().

const FLAG_MATCHES := "matches"
const FLAG_TRAINING := "training"
const FLAG_CONDITION := "condition"
const FLAG_TRANSFERS := "transfers"
const FLAG_FINANCE := "finance"
const FLAG_YOUTH := "youth"
const FLAG_RANKINGS := "rankings"

var today: int = 0
## Flags every day has (training and form tick daily).
var daily_flags: Array[String] = [FLAG_TRAINING, FLAG_CONDITION]
## day number -> Array of events.
var _buckets: Dictionary = {}
## kind -> Array of Callable(event: Dictionary, calendar: Calendar).
var _handlers: Dictionary = {}
var _next_id: int = 1
## Callable(day: int, calendar: Calendar) run at the start of every day, before its events
## (A3's training and recovery). Not saved: the owner registers them again.
var _day_start_handlers: Array[Callable] = []

func _init(start_day: int = 0) -> void:
	today = start_day

## Adds an event and returns it (with its id). Events in the past are refused (returns {}).
func schedule(day: int, kind: String, data: Dictionary = {}, flags: Array = [], stop: bool = false, order: int = 0) -> Dictionary:
	if day < today:
		push_error("Calendar: can't schedule '%s' on day %d, before today (%d)" % [kind, day, today])
		return {}
	var event := {"id": _next_id, "day": day, "kind": kind, "order": order, "flags": flags.duplicate(),
		"stop": stop, "data": data.duplicate(true)}
	_next_id += 1
	if not _buckets.has(day):
		_buckets[day] = []
	_buckets[day].append(event)
	return event

## Cancels an event by id on its day (looks only in that day's bucket).
func cancel(day: int, event_id: int) -> bool:
	var bucket: Array = _buckets.get(day, [])
	for i in range(bucket.size()):
		if int(bucket[i]["id"]) == event_id:
			bucket.remove_at(i)
			if bucket.is_empty():
				_buckets.erase(day)
			return true
	return false

## The events on a day, in the order they will run.
func events_on(day: int) -> Array:
	var bucket: Array = _buckets.get(day, []).duplicate()
	bucket.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["order"]) != int(b["order"]):
			return int(a["order"]) < int(b["order"])
		return int(a["id"]) < int(b["id"]))
	return bucket

## What the day will simulate: the daily flags plus its events'.
func flags_for(day: int) -> Array[String]:
	var flags: Array[String] = daily_flags.duplicate()
	for event in _buckets.get(day, []):
		for flag in event["flags"]:
			if not flags.has(flag):
				flags.append(flag)
	return flags

func on(kind: String, handler: Callable) -> void:
	if not _handlers.has(kind):
		_handlers[kind] = []
	_handlers[kind].append(handler)

## Runs `handler` at the start of every day played, before the day's events.
func on_day_start(handler: Callable) -> void:
	_day_start_handlers.append(handler)

## Plays today: runs each event's handlers, drops the day's bucket and moves to tomorrow.
## Returns {"day", "flags", "events", "stop"} for what was played.
func advance_day() -> Dictionary:
	var day := today
	for handler in _day_start_handlers:
		handler.call(day, self)
	var flags := flags_for(day)
	var events := events_on(day)
	var stop := false
	for event in events:
		for handler in _handlers.get(event["kind"], []):
			handler.call(event, self)
		stop = stop or bool(event["stop"])
	_buckets.erase(day)
	today += 1
	return {"day": day, "flags": flags, "events": events, "stop": stop}

## Advances day by day until a day with a stop event has been played, or `max_days`.
## Returns the reports of the days played.
func advance_until_stop(max_days: int = 366) -> Array:
	var reports: Array = []
	for _i in range(max_days):
		var report := advance_day()
		reports.append(report)
		if report["stop"]:
			break
	return reports

## The next day (from today) with any event, or -1.
func next_event_day() -> int:
	var best := -1
	for day in _buckets:
		if int(day) >= today and (best < 0 or int(day) < best):
			best = int(day)
	return best

## The first day from today with a stop event, or -1: where "continue" will stop unless
## something it plays schedules an earlier one (U3: the office's "Continue to …"). Reads only.
func next_stop_day() -> int:
	var best := -1
	for day in _buckets:
		if int(day) < today or (best >= 0 and int(day) >= best):
			continue
		for event in _buckets[day]:
			if bool(event["stop"]):
				best = int(day)
				break
	return best

## The events still to come of one kind, as the calendar holds them (changing one changes
## the event), in no particular order.
func pending_of(kind: String) -> Array:
	var found: Array = []
	for day in _buckets:
		for event in _buckets[day]:
			if str(event["kind"]) == kind:
				found.append(event)
	return found

func pending_count() -> int:
	var count := 0
	for day in _buckets:
		count += (_buckets[day] as Array).size()
	return count

## Schedules a competition's rounds (Fixtures.round_robin output) as match events, one
## round every `days_between` days from `first_day`, flagged for matches. A match
## involving one of `stop_teams` (the human managers' teams) stops the advance.
func schedule_rounds(competition_id: String, rounds: Array, first_day: int, days_between: int,
		stop_teams: Array = []) -> Array:
	var scheduled: Array = []
	for round_index in range(rounds.size()):
		var day := first_day + round_index * days_between
		for pair in rounds[round_index]:
			var stop := stop_teams.has(pair[0]) or stop_teams.has(pair[1])
			scheduled.append(schedule(day, "match", {"competition": competition_id, "round": round_index + 1,
				"home": pair[0], "away": pair[1]}, [FLAG_MATCHES], stop))
	return scheduled

## Plain data for saves.
func to_dict() -> Dictionary:
	var events: Array = []
	var days := _buckets.keys()
	days.sort()
	for day in days:
		for event in _buckets[day]:
			events.append(event.duplicate(true))
	return {"today": today, "daily_flags": daily_flags.duplicate(), "next_id": _next_id, "events": events}

static func from_dict(data: Dictionary) -> Calendar:
	var calendar := Calendar.new(int(data.get("today", 0)))
	calendar.daily_flags.assign(data.get("daily_flags", []))
	for event in data.get("events", []):
		var day := int(event["day"])
		if not calendar._buckets.has(day):
			calendar._buckets[day] = []
		calendar._buckets[day].append((event as Dictionary).duplicate(true))
	calendar._next_id = int(data.get("next_id", 1))
	return calendar
