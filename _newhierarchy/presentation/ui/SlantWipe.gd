class_name SlantWipe
extends Control

## The wipe (U10, docs/ui-design.md §7.9): a band in the club's colours sweeps across on the
## slant in about 350 ms, carrying the wordmark's amber slash; it covers the change underneath
## (`covered` is called when the screen is hidden), then leaves the way it came. Under reduced
## motion it is a 150 ms cross-fade through the window surface. Used entering and leaving
## match day, into and out of replays, before a moment and between a set's end and the set
## break (U12, U13); the gallery shows it. It covers its parent and takes no input.

signal finished

## The band in the club's colours, and the cross-fade's surface.
var band: Control
var fade: ColorRect
var running := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

## Runs the wipe in `colours` (club_colours); `covered` is called at the moment the screen is
## covered. Without the tree (tests), it calls `covered` and finishes at once.
func play(colours: Dictionary, covered: Callable = Callable()) -> void:
	_clear()
	if not is_inside_tree():
		if covered.is_valid():
			covered.call()
		finished.emit()
		return
	running = true
	visible = true
	var tween := create_tween()
	if UiKit.reduced_motion:
		fade = ColorRect.new()
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.color = Color(ThemeTokens.color(&"surface.0"), 0.0)
		fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(fade)
		var half := ThemeTokens.WIPE_FADE_TIME * 0.5
		tween.tween_property(fade, "color:a", 1.0, half)
		if covered.is_valid():
			tween.tween_callback(covered)
		tween.tween_property(fade, "color:a", 0.0, half)
	else:
		band = _make_band(colours)
		add_child(band)
		var travel := size.x + band.size.x
		band.position = Vector2(-band.size.x, 0)
		var half := ThemeTokens.WIPE_TIME * 0.5
		tween.set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(band, "position:x", (size.x - band.size.x) * 0.5, half).set_ease(Tween.EASE_OUT)
		if covered.is_valid():
			tween.tween_callback(covered)
		tween.tween_property(band, "position:x", -travel * 0.5 - band.size.x, half).set_ease(Tween.EASE_IN)
	tween.finished.connect(func() -> void:
		_clear()
		running = false
		visible = false
		finished.emit())

## The band: wider than the screen by its slant, the club's gradient with the mesh, and the
## slash across its leading edge.
func _make_band(colours: Dictionary) -> Control:
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lean := size.y * ThemeTokens.SLANT
	made.size = Vector2(size.x + lean * 2.0, size.y)
	var shape := StyleBoxFlat.new()
	shape.bg_color = Color.WHITE
	shape.skew = Vector2(ThemeTokens.SLANT, 0.0)
	shape.expand_margin_left = 0
	var back := UiKit.backdrop(UiKit.club_gradient(colours, 100.0), shape, {"opacity": ThemeTokens.MESH_OPACITY})
	made.add_child(back)
	var slash := Panel.new()
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := StyleBoxFlat.new()
	bar.bg_color = ThemeTokens.color(&"accent")
	bar.skew = Vector2(ThemeTokens.SLANT, 0.0)
	slash.add_theme_stylebox_override(&"panel", bar)
	slash.size = Vector2(24, size.y)
	slash.position = Vector2(made.size.x - 24, 0)
	made.add_child(slash)
	return made

func _clear() -> void:
	for child in get_children():
		child.queue_free()
	band = null
	fade = null
