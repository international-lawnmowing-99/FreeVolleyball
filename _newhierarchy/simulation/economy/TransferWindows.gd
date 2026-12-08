class_name TransferWindows
extends RefCounted

## E2: when a nation's clubs may sign players, from res://Data/transfer_windows.json (real
## leagues' published dates where known, else one window from the season's end to about
## two weeks before the first league round). Each league keeps its windows as plain data
## (`LeagueData.transfer_windows`: {"name", "opens": [month, day], "closes": [month, day]}),
## which saves with the world.

const PATH := "res://Data/transfer_windows.json"
## Days before a window closes that the human manager is reminded.
const CLOSING_REMINDER_DAYS := 7

static var _data: Dictionary = {}

## The windows for `nation_id`'s leagues.
static func for_nation(nation_id: String) -> Array:
	if _data.is_empty():
		_data = _load()
	var entry: Dictionary = _data.get("nations", {}).get(nation_id, _data.get("default", {}))
	var windows: Array = []
	for window in entry.get("windows", []):
		var parsed := {"name": str(window["name"]), "opens": _month_day(window["opens"]), "closes": _month_day(window["closes"])}
		if window.has("eligible_from_round"):
			parsed["eligible_from_round"] = int(window["eligible_from_round"])
		if window.has("max_signings"):
			parsed["max_signings"] = int(window["max_signings"])
		windows.append(parsed)
	return windows

static func _load() -> Dictionary:
	var file := FileAccess.open(PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	if not parsed is Dictionary:
		push_error("TransferWindows: can't read %s" % PATH)
		return {"default": {"windows": [{"name": "Summer window", "opens": "07-01", "closes": "09-30"}]}}
	return parsed

static func _month_day(text: String) -> Array:
	var parts := text.split("-")
	return [int(parts[0]), int(parts[1])]

## The window open on `day`, or {}.
static func open_on(windows: Array, day: int) -> Dictionary:
	for window in windows:
		var span := dates(window, day)
		if not span.is_empty():
			return window
	return {}

## The first and last day of `window`'s occurrence that contains `day`, as
## {"opens", "closes"} day numbers, or {} when `day` is outside it. A window that runs over
## the new year (opens after it closes) is handled.
static func dates(window: Dictionary, day: int) -> Dictionary:
	var year := int(GameDate.to_ymd(day)["year"])
	for start_year in [year - 1, year]:
		var opens := GameDate.from_ymd(start_year, window["opens"][0], window["opens"][1])
		var close_year: int = start_year + (1 if _after(window["opens"], window["closes"]) else 0)
		var closes := GameDate.from_ymd(close_year, window["closes"][0], window["closes"][1])
		if day >= opens and day <= closes:
			return {"opens": opens, "closes": closes}
	return {}

## The next day on or after `day` that a window opens, or -1 without windows.
static func next_opening(windows: Array, day: int) -> int:
	var best := -1
	var year := int(GameDate.to_ymd(day)["year"])
	for window in windows:
		for y in [year, year + 1]:
			var opens := GameDate.from_ymd(y, window["opens"][0], window["opens"][1])
			if opens >= day and (best < 0 or opens < best):
				best = opens
	return best

## Every occurrence of the windows that opens in the season starting on 1 July `year`
## (to 30 June of the next year), as {"name", "opens", "closes"} day numbers.
static func in_season(windows: Array, year: int) -> Array:
	var found: Array = []
	var first := GameDate.from_ymd(year, 7, 1)
	var last := GameDate.from_ymd(year + 1, 6, 30)
	for window in windows:
		for y in [year, year + 1]:
			var opens := GameDate.from_ymd(y, window["opens"][0], window["opens"][1])
			if opens < first or opens > last:
				continue
			var span := dates(window, opens)
			found.append({"name": window["name"], "opens": span["opens"], "closes": span["closes"]})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["opens"]) < int(b["opens"]))
	return found

## "Open until 30 September 2026 (Summer window)" or "Closed: the Winter window opens on …".
static func describe(windows: Array, day: int) -> String:
	var window := open_on(windows, day)
	if not window.is_empty():
		return "Transfer window open until %s (%s)" % [GameDate.describe(dates(window, day)["closes"]), window["name"]]
	var next := next_opening(windows, day)
	if next < 0:
		return "No transfer windows"
	return "Transfer window closed: the %s opens on %s" % [open_on(windows, next)["name"], GameDate.describe(next)]

static func _after(a: Array, b: Array) -> bool:
	return int(a[0]) > int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) > int(b[1]))
