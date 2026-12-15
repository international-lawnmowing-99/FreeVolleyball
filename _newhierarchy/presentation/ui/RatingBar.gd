class_name RatingBar
extends HBoxContainer

## A rating on a 0–100 track (U2, docs/ui-design.md §7.8, §9.4, principle 4): exact values as
## a plain bar and number; scouted values as a range band in `estimate` with its midpoint
## marked, the number with the estimate mark (≈) and the scout's last look in the tooltip;
## unknown values as an empty track and "Not scouted". It holds only what it is given for the
## state it shows: a scouted bar is given the range, never the true value, and showing
## unknown forgets any value it had, so nothing hidden can reach its text, tooltip or drawing.

enum RatingState { EXACT, SCOUTED, UNKNOWN }

const TRACK_WIDTH := 120
const TRACK_HEIGHT := 8
const NUMBER_WIDTH := 64

var state: RatingState = RatingState.UNKNOWN
## EXACT: the value; SCOUTED: the range's ends. Cleared for UNKNOWN.
var value := 0.0
var low := 0.0
var high := 0.0
var _track: Control
var _number: Label

func _init() -> void:
	theme_type_variation = &"HBoxTight"
	_track = Control.new()
	_track.custom_minimum_size = Vector2(TRACK_WIDTH, TRACK_HEIGHT + 8)
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	add_child(_track)
	_number = Label.new()
	_number.custom_minimum_size = Vector2(NUMBER_WIDTH, 0)
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_number)
	show_unknown()

## A plain value (the club's own player, or "see everything").
func show_exact(rating: float, name: String = "") -> void:
	state = RatingState.EXACT
	value = clampf(rating, 0.0, 100.0)
	low = 0.0
	high = 0.0
	_number.text = Fmt.number(roundi(value))
	_number.theme_type_variation = &"LabelNumeric"
	tooltip_text = name
	accessibility_name = ("%s %s" % [name, _number.text]).strip_edges()
	_track.queue_redraw()

## A scouted range: `from`–`to`, `seen` saying when and how ("Scouted 12 Sep, 3 matches watched").
func show_scouted(from: float, to: float, seen: String, name: String = "") -> void:
	state = RatingState.SCOUTED
	low = clampf(minf(from, to), 0.0, 100.0)
	high = clampf(maxf(from, to), 0.0, 100.0)
	value = 0.0
	_number.text = "≈" + Fmt.number(roundi((low + high) / 2.0))
	_number.theme_type_variation = &"LabelEstimate"
	tooltip_text = ("%s: " % name if name != "" else "") + tr("estimate %s–%s") % [Fmt.number(roundi(low)), Fmt.number(roundi(high))] + ("\n" + seen if seen != "" else "")
	accessibility_name = tooltip_text.replace("\n", ". ")
	_track.queue_redraw()

## Not scouted: an empty track and the words, nothing else.
func show_unknown(name: String = "") -> void:
	state = RatingState.UNKNOWN
	value = 0.0
	low = 0.0
	high = 0.0
	_number.text = tr("Not scouted")
	_number.theme_type_variation = &"LabelCaption"
	tooltip_text = ("%s: " % name if name != "" else "") + tr("Not scouted")
	accessibility_name = tooltip_text
	_track.queue_redraw()

## The number shown ("72", "≈68", "Not scouted").
func shown_text() -> String:
	return _number.text

func _draw_track() -> void:
	var w := _track.size.x
	var y := (_track.size.y - TRACK_HEIGHT) / 2.0
	_track.draw_rect(Rect2(0, y, w, TRACK_HEIGHT), ThemeTokens.color(&"surface.3"))
	match state:
		RatingState.EXACT:
			_track.draw_rect(Rect2(0, y, w * value / 100.0, TRACK_HEIGHT), ThemeTokens.color(&"info"))
		RatingState.SCOUTED:
			var estimate := ThemeTokens.color(&"estimate")
			_track.draw_rect(Rect2(w * low / 100.0, y, maxf(w * (high - low) / 100.0, 2.0), TRACK_HEIGHT), Color(estimate, 0.45))
			var mid := w * (low + high) / 200.0
			_track.draw_rect(Rect2(mid - 1.0, y - 3.0, 2.0, TRACK_HEIGHT + 6.0), estimate)
