class_name PointGraphic
extends PanelContainer

## The point graphic (U12, docs/ui-design.md §8.14): a lower third shown between rallies after a
## point, on a panel in the side's colour cut on the slant. After a kill, a block, an ace or a
## tip: the tag (Kill, Block, Ace, Tip), the line on how ("Hit hard from zone 4 · past Rossi's
## block · 68 km/h"), the player's number and name large, and three of their match numbers.
## After the other side's error: the tag and the line only. It stays HOLD_SECONDS or until
## `dismiss` (the manager acts, or the next rally starts), whichever is first. It slides in on
## the slant and fades out, or appears and goes at once under reduced motion (§7.9). The hero
## portrait breaking out of its top edge comes with U11; the live screen puts the same words in
## the ticker.

const HOLD_SECONDS := 3.0
const ENTER_SECONDS := 0.2
const SLIDE := 40.0

## Seconds left on screen (0 when hidden).
var seconds_left := 0.0
var tag: SlantTag
var how: Label
var name_label: Label
var numbers_row: HBoxContainer
var _tween: Tween

func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var top := HBoxContainer.new()
	top.theme_type_variation = &"HBox"
	tag = SlantTag.new("", Color.WHITE)
	top.add_child(tag)
	how = UiKit.label("", &"body")
	how.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(how)
	column.add_child(top)
	name_label = UiKit.label("", &"display")
	name_label.uppercase = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(name_label)
	numbers_row = HBoxContainer.new()
	numbers_row.theme_type_variation = &"HBoxLoose"
	column.add_child(numbers_row)

## Shows a point: `story` from BroadcastFacts.point_story, the player's `full_name` and disc
## `number` (ignored for an error), `numbers` ([[value, label], …]) and the side's `colour`.
func show_point(story: Dictionary, full_name: String, number: int, numbers: Array, colour: Color) -> void:
	var featured := str(story.get("tag", "")) in BroadcastFacts.FEATURED
	tag.set_text(tr(str(story.get("tag", ""))))
	how.text = str(story.get("how", ""))
	name_label.visible = featured
	numbers_row.visible = featured
	name_label.text = ("#%d %s" % [number, full_name]) if number > 0 else full_name
	for child in numbers_row.get_children():
		numbers_row.remove_child(child)
		child.queue_free()
	for pair in numbers:
		var cell := HBoxContainer.new()
		cell.add_child(UiKit.label(str(pair[0]), &"title"))
		var word := UiKit.label(tr(str(pair[1])), &"caption")
		word.size_flags_vertical = Control.SIZE_SHRINK_END
		cell.add_child(word)
		numbers_row.add_child(cell)
	var box := StyleBoxFlat.new()
	box.bg_color = colour.darkened(0.55)
	box.border_color = colour.lightened(0.2)
	box.border_width_top = 4
	box.skew = Vector2(SlantTag.SLANT * 0.5, 0.0)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 16
	box.content_margin_left = ThemeTokens.space(6)
	box.content_margin_right = ThemeTokens.space(8)
	box.content_margin_top = ThemeTokens.space(2)
	box.content_margin_bottom = ThemeTokens.space(3)
	add_theme_stylebox_override(&"panel", box)
	accessibility_description = "%s. %s%s" % [tag.label.text, how.text, (". " + name_label.text) if featured else ""]
	seconds_left = HOLD_SECONDS
	visible = true
	set_process(true)
	_enter()

## Hides it now (the manager acted, or a rally started).
func dismiss() -> void:
	seconds_left = 0.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	visible = false
	modulate.a = 1.0
	set_process(false)

func _process(delta: float) -> void:
	if not visible:
		set_process(false)
		return
	seconds_left -= delta
	if seconds_left <= 0.0:
		_leave()

func _enter() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate.a = 1.0
	if UiKit.reduced_motion or not is_inside_tree():
		return
	modulate.a = 0.0
	var home := position
	position = home - Vector2(SLIDE, 0.0)
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "modulate:a", 1.0, ENTER_SECONDS).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", home, ENTER_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func _leave() -> void:
	set_process(false)
	seconds_left = 0.0
	if UiKit.reduced_motion or not is_inside_tree():
		dismiss()
		return
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, ENTER_SECONDS).set_ease(Tween.EASE_IN)
	_tween.tween_callback(dismiss)
