class_name Fmt
extends RefCounted

## The one formatter for numbers, money, dates, heights, percentages and positions (U1,
## docs/ui-design.md §10.2). It follows the locale TranslationServer reports, as far as Godot
## gives one: Godot has no number formats of its own, so the separators come from a short
## table by language (English's by default); words (month and day names, "cm") go through
## tr(). Heights follow the unit setting (`imperial`, from GameSettings).

## Heights in feet and inches instead of centimetres (the settings' unit choice).
static var imperial := false

const WEEKDAYS: Array[String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const MONTHS: Array[String] = ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]
## [decimal separator, group separator] by language; others use English's.
const SEPARATORS := {
	"en": [".", ","], "de": [",", "."], "es": [",", "."], "it": [",", "."], "pt": [",", "."],
	"nl": [",", "."], "tr": [",", "."], "id": [",", "."], "fr": [",", " "], "pl": [",", " "],
	"ru": [",", " "], "cs": [",", " "], "sv": [",", " "], "fi": [",", " "], "nb": [",", " "],
	"uk": [",", " "],
}
## Languages that put a space between a number and "%".
const SPACED_PERCENT := ["fr", "de", "sv", "fi", "nb", "cs", "ru", "uk", "pl"]

static func _language() -> String:
	return TranslationServer.get_locale().get_slice("_", 0)

static func _tr(text: String) -> String:
	return String(TranslationServer.translate(text))

## A whole number with group separators: "1,234,567".
static func number(value: int) -> String:
	var digits := str(absi(value))
	var group: String = SEPARATORS.get(_language(), SEPARATORS["en"])[1]
	var out := ""
	while digits.length() > 3:
		out = group + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out

## A number with `places` decimals in the locale's separators: "3.5".
static func decimal(value: float, places: int = 1) -> String:
	var text := ("%." + str(places) + "f") % value
	var separator: String = SEPARATORS.get(_language(), SEPARATORS["en"])[0]
	return text.replace(".", separator) if separator != "." else text

## Money, compact ("$1.2m", "$450k", "$800"; the default, for tables and summaries) or in
## full ("$1,234,567"). The game's money is dollars throughout.
static func money(amount: float, compact: bool = true) -> String:
	var sign := "-" if amount < 0.0 else ""
	var size := absf(amount)
	if not compact:
		return "%s$%s" % [sign, number(roundi(size))]
	if size >= 1000000.0:
		return "%s$%sm" % [sign, decimal(size / 1000000.0, 1)]
	if size >= 1000.0:
		return "%s$%sk" % [sign, number(roundi(size / 1000.0))]
	return "%s$%s" % [sign, number(roundi(size))]

## "Sunday 25 October 2026" (where space allows).
static func date_long(day_number: int) -> String:
	var date := GameDate.to_ymd(day_number)
	return "%s %d %s %d" % [_tr(WEEKDAYS[GameDate.weekday(day_number)]), date["day"], _tr(MONTHS[date["month"] - 1]), date["year"]]

## "Sunday 25 October", for the near future (the time loop's "Continue to …", §5.3).
static func date_day(day_number: int) -> String:
	var date := GameDate.to_ymd(day_number)
	return "%s %d %s" % [_tr(WEEKDAYS[GameDate.weekday(day_number)]), date["day"], _tr(MONTHS[date["month"] - 1])]

## "Sun 25 Oct" (tables), with the year when `with_year`: "25 Oct 2026".
static func date_short(day_number: int, with_year: bool = false) -> String:
	var date := GameDate.to_ymd(day_number)
	var month := _tr(MONTHS[date["month"] - 1]).left(3)
	if with_year:
		return "%d %s %d" % [date["day"], month, date["year"]]
	return "%s %d %s" % [_tr(WEEKDAYS[GameDate.weekday(day_number)]).left(3), date["day"], month]

## A height in metres as "198 cm", or "6 ft 6 in" with the imperial setting.
static func height(metres: float) -> String:
	if imperial:
		var inches := roundi(metres / 0.0254)
		return "%d ft %d in" % [inches / 12, inches % 12]
	return "%d cm" % roundi(metres * 100.0)

## A fraction as a percentage: 0.456 -> "46%" ("46 %" in languages that space it).
static func percent(fraction: float, places: int = 0) -> String:
	var value := decimal(fraction * 100.0, places) if places > 0 else str(roundi(fraction * 100.0))
	return value + (" %" if _language() in SPACED_PERCENT else "%")

## A position: "1st", "22nd" in English; "1." elsewhere until U9 adds each language's.
static func ordinal(n: int) -> String:
	if _language() != "en":
		return "%d." % n
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		suffix = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suffix]
