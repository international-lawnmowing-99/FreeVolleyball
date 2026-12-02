extends "res://_newhierarchy/tests/framework/TestCase.gd"

## C1: dates as day numbers, the daily advance loop, per-day event buckets, simulation
## flags, stop events and scheduling a competition's rounds.

func test_dates() -> void:
	check_eq(GameDate.from_ymd(2000, 1, 1), 0, "day 0")
	check_eq(GameDate.describe(0), "Saturday 1 January 2000", "a Saturday")
	check_eq(GameDate.from_ymd(2000, 3, 1) - GameDate.from_ymd(2000, 2, 28), 2, "2000 was a leap year")
	check_eq(GameDate.from_ymd(1900, 3, 1) - GameDate.from_ymd(1900, 2, 28), 1, "1900 was not")
	check_eq(GameDate.iso(GameDate.from_ymd(2026, 12, 2)), "2026-12-02", "round trip")
	check_eq(GameDate.WEEKDAYS[GameDate.weekday(GameDate.from_ymd(2026, 12, 2))], "Wednesday", "2 December 2026")
	check_eq(GameDate.to_ymd(-1), {"year": 1999, "month": 12, "day": 31}, "before the epoch")
	for day in range(-800, 3000, 37):
		var date := GameDate.to_ymd(day)
		check_eq(GameDate.from_ymd(date["year"], date["month"], date["day"]), day, "day %d round trip" % day)

func test_days_play_their_events_in_order() -> void:
	var calendar := Calendar.new(GameDate.from_ymd(2026, 9, 1))
	var seen: Array = []
	calendar.on("note", func(event: Dictionary, _calendar: Calendar) -> void: seen.append(event["data"]["text"]))
	var today := calendar.today
	calendar.schedule(today + 1, "note", {"text": "late"}, [], false, 5)
	calendar.schedule(today + 1, "note", {"text": "early"}, [], false, 1)
	calendar.schedule(today, "note", {"text": "first"})
	check_eq(calendar.pending_count(), 3, "three events")
	var first := calendar.advance_day()
	check_eq(seen, ["first"], "today's event")
	check_eq(first["day"], today, "the report names the day")
	calendar.advance_day()
	check_eq(seen, ["first", "early", "late"], "ordered within the day")
	check_eq(calendar.pending_count(), 0, "played days are dropped")
	check_eq(calendar.today, today + 2, "two days on")

func test_flags_per_day() -> void:
	var calendar := Calendar.new(0)
	calendar.schedule(3, "match", {}, [Calendar.FLAG_MATCHES])
	calendar.schedule(3, "window", {}, [Calendar.FLAG_TRANSFERS])
	check_eq(calendar.flags_for(2), [Calendar.FLAG_TRAINING, Calendar.FLAG_CONDITION], "a quiet day trains")
	var flags := calendar.flags_for(3)
	check(flags.has(Calendar.FLAG_MATCHES) and flags.has(Calendar.FLAG_TRANSFERS), "a match day with a window")

func test_advance_until_a_stop_event() -> void:
	var calendar := Calendar.new(0)
	calendar.schedule(4, "match", {"home": "ai", "away": "ai2"}, [Calendar.FLAG_MATCHES])
	calendar.schedule(9, "match", {"home": "us", "away": "ai"}, [Calendar.FLAG_MATCHES], true)
	calendar.schedule(12, "match", {}, [Calendar.FLAG_MATCHES])
	var reports := calendar.advance_until_stop()
	check_eq(reports.size(), 10, "days 0..9")
	check_eq(calendar.today, 10, "stopped after the human match day")
	check_eq(calendar.next_event_day(), 12, "the next event")
	check(calendar.cancel(12, int(calendar.events_on(12)[0]["id"])), "cancelled")
	check_eq(calendar.next_event_day(), -1, "nothing left")

func test_scheduling_a_competition() -> void:
	var calendar := Calendar.new(GameDate.from_ymd(2026, 10, 1))
	var rounds := Fixtures.round_robin(["A", "B", "C", "D"], true)
	var events := calendar.schedule_rounds("league", rounds, calendar.today + 2, 7, ["B"])
	check_eq(events.size(), 12, "a double round robin of four")
	check_eq(int(events.back()["day"]), calendar.today + 2 + 5 * 7, "six weekly rounds")
	var played: Array = []  # lambdas capture ints by value, so count in an array
	var stops := 0
	calendar.on("match", func(event: Dictionary, _calendar: Calendar) -> void: played.append(event["id"]))
	while calendar.next_event_day() >= 0:
		for report in calendar.advance_until_stop():
			if report["stop"]:
				stops += 1
	check_eq(played.size(), 12, "every match was played")
	check_eq(stops, 6, "the human team's six match days each stopped the advance")

func test_save_round_trip() -> void:
	var calendar := Calendar.new(100)
	calendar.schedule(105, "match", {"home": "A", "away": "B"}, [Calendar.FLAG_MATCHES], true)
	calendar.schedule(101, "note", {"text": "x"})
	var copy := Calendar.from_dict(bytes_to_var(var_to_bytes(calendar.to_dict())))
	check_eq(copy.to_dict(), calendar.to_dict(), "same calendar")
	var later := copy.schedule(110, "note")
	check_eq(int(later["id"]), 3, "ids continue")
