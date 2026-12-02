class_name GameDate
extends RefCounted

## In-game dates as a day number (C1): days since 1 January 2000 (day 0), so dates are
## plain ints that sort, subtract and save cleanly. Gregorian calendar; no time of day.
## Pure maths (no clock), so the same date always gives the same day number.

const EPOCH_YEAR := 2000
const WEEKDAYS: Array[String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const MONTHS: Array[String] = ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]

## The day number of a date.
static func from_ymd(year: int, month: int, day: int) -> int:
	return _days_from_civil(year, month, day) - _days_from_civil(EPOCH_YEAR, 1, 1)

## {"year", "month", "day"} of a day number.
static func to_ymd(day_number: int) -> Dictionary:
	return _civil_from_days(day_number + _days_from_civil(EPOCH_YEAR, 1, 1))

## 0 = Monday … 6 = Sunday (1 January 2000 was a Saturday).
static func weekday(day_number: int) -> int:
	return posmod(day_number + 5, 7)

static func is_leap_year(year: int) -> bool:
	return (year % 4 == 0 and year % 100 != 0) or year % 400 == 0

static func days_in_month(year: int, month: int) -> int:
	if month == 2:
		return 29 if is_leap_year(year) else 28
	return 30 if month in [4, 6, 9, 11] else 31

## "Saturday 1 January 2000".
static func describe(day_number: int) -> String:
	var date := to_ymd(day_number)
	return "%s %d %s %d" % [WEEKDAYS[weekday(day_number)], date["day"], MONTHS[date["month"] - 1], date["year"]]

## "2000-01-01".
static func iso(day_number: int) -> String:
	var date := to_ymd(day_number)
	return "%04d-%02d-%02d" % [date["year"], date["month"], date["day"]]

# Howard Hinnant's days-from-civil algorithm (proleptic Gregorian, any year).
static func _days_from_civil(year: int, month: int, day: int) -> int:
	var y := year - (1 if month <= 2 else 0)
	var era := floori(y / 400.0)
	var yoe := y - era * 400
	var mp := (month + 9) % 12
	var doy := (153 * mp + 2) / 5 + day - 1
	var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
	return era * 146097 + doe

static func _civil_from_days(days: int) -> Dictionary:
	var era := floori(days / 146097.0)
	var doe := days - era * 146097
	var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	var y := yoe + era * 400
	var doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
	var mp := (5 * doy + 2) / 153
	var d := doy - (153 * mp + 2) / 5 + 1
	var m := mp + 3 if mp < 10 else mp - 9
	return {"year": y + (1 if m <= 2 else 0), "month": m, "day": d}
