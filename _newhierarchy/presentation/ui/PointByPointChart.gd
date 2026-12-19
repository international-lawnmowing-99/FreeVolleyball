class_name PointByPointChart
extends VBoxContainer

## The point-by-point chart (U12, docs/ui-design.md §7.8, §8.14 "Momentum"): one bar per point
## of a set in the order played, up in the upper side's colour for its points and down in the
## other side's for theirs, about a centre line, so runs read as blocks of one colour. A title
## ("Set 2 · point by point") with the score, and under the bars the chips for the last rally's
## length and the current run ("Rally: 9 contacts · 11.4 s", "Run 4–0"). It draws only what it
## is given (the live screen gives it BroadcastFacts for the moment played back), and its
## accessible description and tooltip say the same in words (the text equivalent).

const BAR_HEIGHT := 80.0
const BAR_WIDTH := 6.0
const BAR_GAP := 2.0

var title: Label
var score_label: Label
var bars: Bars
var rally_chip: Label
var run_chip: Label

func _init() -> void:
	theme_type_variation = &"VBox"
	var top := HBoxContainer.new()
	title = UiKit.label("", &"label")
	title.uppercase = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	score_label = UiKit.label("", &"label")
	top.add_child(score_label)
	add_child(top)
	bars = Bars.new()
	add_child(bars)
	var chips := HFlowContainer.new()
	rally_chip = _chip()
	run_chip = _chip()
	chips.add_child(rally_chip.get_parent())
	chips.add_child(run_chip.get_parent())
	add_child(chips)

static func _chip() -> Label:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelInset"
	var label := UiKit.label("", &"caption")
	panel.add_child(label)
	return label

## Shows set `set_number`'s `points` (the scoring slot of each, in order), with `up` the slot
## drawn above the line, `colours` {"a": Color, "b": Color}, `codes` {"a": "VAL", "b": "CAS"},
## the last rally ({} for none: BroadcastFacts.last_rally) and the current run.
func show_points(set_number: int, points: Array[String], up: String, colours: Dictionary, codes: Dictionary,
		rally: Dictionary = {}, run: Dictionary = {}) -> void:
	var counts := {"a": 0, "b": 0}
	for slot in points:
		counts[slot] = int(counts.get(slot, 0)) + 1
	title.text = tr("Set %d · point by point") % set_number
	score_label.text = "%d–%d" % [int(counts["a"]), int(counts["b"])]
	bars.points = points
	bars.up = up
	bars.colours = colours
	bars.queue_redraw()
	if not rally.is_empty():
		var contacts := int(rally["contacts"])
		rally_chip.text = (tr("Rally: 1 contact · %.1f s") % float(rally["seconds"])) if contacts == 1 else \
			(tr("Rally: %d contacts · %.1f s") % [contacts, float(rally["seconds"])])
	rally_chip.get_parent().visible = not rally.is_empty()
	var length := int(run.get("length", 0))
	run_chip.text = tr("Run %d–0, %s") % [length, str(codes.get(str(run.get("team", "")), ""))] if length >= 2 else ""
	run_chip.get_parent().visible = length >= 2
	var words := describe(set_number, points, codes)
	bars.accessibility_name = tr("Set %d point by point") % set_number
	bars.accessibility_description = words
	bars.tooltip_text = words

## The chart in words: "Set 2: VAL 14, CAS 12. Points in order: VAL, VAL, CAS, …".
static func describe(set_number: int, points: Array[String], codes: Dictionary) -> String:
	if points.is_empty():
		return "Set %d: no points yet." % set_number
	var order: Array[String] = []
	var counts := {"a": 0, "b": 0}
	for slot in points:
		order.append(str(codes.get(slot, slot)))
		counts[slot] = int(counts.get(slot, 0)) + 1
	return "Set %d: %s %d, %s %d. Points in order: %s." % [set_number, str(codes.get("a", "a")), int(counts["a"]),
		str(codes.get("b", "b")), int(counts["b"]), ", ".join(order)]

## The bars: one per point, narrowing when a long set wouldn't fit.
class Bars:
	extends Control
	var points: Array[String] = []
	var up := "a"
	var colours := {}

	func _init() -> void:
		custom_minimum_size = Vector2(0, BAR_HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var middle := size.y / 2.0
		draw_line(Vector2(0, middle), Vector2(size.x, middle), ThemeTokens.color(&"line"), 1.0)
		if points.is_empty():
			return
		var step := minf(BAR_WIDTH + BAR_GAP, size.x / points.size())
		var width := maxf(step - maxf(step * 0.25, 1.0), 1.0)
		var reach := middle - 4.0
		for i in range(points.size()):
			var slot := points[i]
			var colour: Color = colours.get(slot, ThemeTokens.color(&"text.secondary"))
			var x := i * step
			if slot == up:
				draw_rect(Rect2(x, middle - 4.0 - reach * 0.85, width, reach * 0.85), colour)
			else:
				draw_rect(Rect2(x, middle + 4.0, width, reach * 0.85), colour)
