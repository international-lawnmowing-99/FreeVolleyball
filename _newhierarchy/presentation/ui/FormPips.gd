class_name FormPips
extends HBoxContainer

## A club's recent form as pips (U10, docs/ui-design.md §6.3): one small square a result,
## oldest first, with its letter (W or L) on `positive` or `negative`, so it reads without
## colour (principle 5). Its tooltip says it in words.

const PIP := 22

static func make(form: Array) -> FormPips:
	var pips := FormPips.new()
	pips.show_form(form)
	return pips

func _init() -> void:
	add_theme_constant_override(&"separation", 4)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func show_form(form: Array) -> void:
	for child in get_children():
		child.free()
	var words: Array[String] = []
	for result in form:
		var won := str(result) == "W"
		words.append("won" if won else "lost")
		var box := StyleBoxFlat.new()
		box.bg_color = ThemeTokens.color(&"positive" if won else &"negative")
		box.set_corner_radius_all(3)
		var pip := PanelContainer.new()
		pip.add_theme_stylebox_override(&"panel", box)
		pip.custom_minimum_size = Vector2(PIP, PIP)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var letter := UiKit.label(str(result), &"label", &"", HORIZONTAL_ALIGNMENT_CENTER)
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UiKit.paint(letter, ThemeTokens.color(&"surface.sunken"))
		pip.add_child(letter)
		add_child(pip)
	tooltip_text = "Form, oldest first: %s" % ", ".join(words) if not words.is_empty() else "No results yet"
	visible = not form.is_empty()
