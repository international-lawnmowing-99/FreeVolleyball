class_name DataTable
extends VBoxContainer

## The data table (U2, docs/ui-design.md §8.4): a sticky header sorted by any column (click it,
## or Confirm on it when focused; an arrow shows the sort and the header's accessible
## description says it), column sets and a column chooser (remembered per table for the
## session), the first column frozen when the rest scroll sideways, one selected row
## (`row_selected`), numbers right-aligned in tabular figures, a fixed narrow badge column, the
## human's club's row on `surface.2` with an accent edge, and an empty state. Only the rows in
## view are built (plus a margin), so a table of thousands scrolls as fast as one of ten. The
## rows take focus as one control: up and down move the focused row, Confirm selects it.
##
## Columns are dictionaries: {"id", "title", "tooltip" (every abbreviation has one),
## "numeric" (right-aligned, tabular, sorts high first), "badges" (a StatusBadge row), "width"}.
## The first column is the frozen one. Rows are dictionaries: {"id" (any value, given back on
## selection), "cells": {column id: text}, "sort": {column id: value to sort by, when the text
## isn't}, "tips": {column id: tooltip}, "badges": [statuses as StatusBadge.statuses_of gives],
## "own": true for the human's club}.

signal row_selected(id: Variant)
signal row_activated(id: Variant)
signal sort_changed(column: StringName, descending: bool)
signal empty_action

## Row height in px (§8.4: 32; 40 on Deck and 48 on touch come with U5–U6).
const ROW_HEIGHT := 32
const HEADER_HEIGHT := 32
## Rows built beyond those in view, so a scroll by a row or two rebuilds nothing.
const VIRTUAL_MARGIN := 2
## A table that fits its rows (no scroll of its own) shows at most this many; beyond, it
## scrolls and builds only the rows in view.
const FIT_MAX_ROWS := 200
## A table that fills and scrolls shows at least this many rows.
const MIN_VISIBLE_ROWS := 6
const DEFAULT_WIDTH := 80
const BADGE_WIDTH := 24
const ARROW_UP := " ↑"
const ARROW_DOWN := " ↓"
## Wheel steps scroll this many rows.
const WHEEL_ROWS := 3

## Per table id, for the session: {"set", "columns", "sort", "descending"}.
static var _remembered := {}

## The table's name for remembering its column set and sort ("" remembers nothing).
var table_id := ""
## Grow to fit the rows (up to FIT_MAX_ROWS) instead of filling and scrolling.
var fit_content := false:
	set(value):
		fit_content = value
		size_flags_vertical = Control.SIZE_FILL if value else Control.SIZE_EXPAND_FILL
		_relayout()
var columns: Array[Dictionary] = []
## Column set name -> the ids shown after the frozen column, in order.
var column_sets: Dictionary = {}
var current_set := ""
var shown: Array[StringName] = []
var sort_column: StringName = &""
var sort_descending := false
var selected_id: Variant = null
var focused_index := -1
var hovered_index := -1
## Draws the focused row's ring without focus (the gallery, §11.3).
var preview_focus := false

var _rows: Array[Dictionary] = []
var _order: Array[int] = []
var _toolbar: HBoxContainer
var _set_buttons: HBoxContainer
var _set_group: ButtonGroup
var _chooser: MenuButton
var _frame: HBoxContainer
var _frozen_header: Button
var _frozen_body: Control
var _hscroll: ScrollContainer
var _header: HBoxContainer
var _body: Control
var _vbar: VScrollBar
var _empty: EmptyState
var _frozen_ring: Panel
var _ring: Panel
## Built rows: [{"frozen": Panel, "rest": Panel, "edge": Panel, "first": Label, "cells": {id: Control}}].
var _pool: Array[Dictionary] = []
var _headers: Dictionary = {}

func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	theme_type_variation = &"VBoxTight"
	clip_contents = true
	_toolbar = HBoxContainer.new()
	_toolbar.visible = false
	add_child(_toolbar)
	_set_buttons = HBoxContainer.new()
	_set_buttons.theme_type_variation = &"HBoxTight"
	_toolbar.add_child(_set_buttons)
	_set_group = ButtonGroup.new()
	_chooser = MenuButton.new()
	_chooser.text = tr("Columns")
	_chooser.tooltip_text = tr("Choose the columns shown")
	_chooser.theme_type_variation = &"ButtonQuiet"
	_chooser.focus_mode = Control.FOCUS_ALL
	_chooser.get_popup().hide_on_checkable_item_selection = false
	_chooser.get_popup().id_pressed.connect(_on_chooser)
	_toolbar.add_child(_chooser)
	_frame = HBoxContainer.new()
	_frame.add_theme_constant_override(&"separation", 0)
	_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_frame)
	var frozen := VBoxContainer.new()
	frozen.add_theme_constant_override(&"separation", 0)
	_frame.add_child(frozen)
	_frozen_header = _header_button(-1)
	frozen.add_child(_frozen_header)
	_frozen_body = _make_body()
	frozen.add_child(_frozen_body)
	_hscroll = ScrollContainer.new()
	_hscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame.add_child(_hscroll)
	var rest := VBoxContainer.new()
	rest.add_theme_constant_override(&"separation", 0)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hscroll.add_child(rest)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override(&"separation", 0)
	rest.add_child(_header)
	_body = _make_body()
	_body.focus_mode = Control.FOCUS_NONE
	rest.add_child(_body)
	_vbar = VScrollBar.new()
	_vbar.step = 1.0
	_vbar.value_changed.connect(func(_value: float) -> void: _bind_rows())
	_frame.add_child(_vbar)
	_frozen_ring = _ring_panel(&"TableFocusStart", _frozen_body)
	_ring = _ring_panel(&"TableFocusEnd", _body)
	_empty = EmptyState.new()
	_empty.visible = false
	_empty.action_pressed.connect(func() -> void: empty_action.emit())
	add_child(_empty)
	_frozen_body.focus_mode = Control.FOCUS_ALL
	_frozen_body.focus_entered.connect(_on_focus_changed)
	_frozen_body.focus_exited.connect(_on_focus_changed)
	_frozen_body.resized.connect(_relayout)

## Sets the columns (the first is frozen) and the column sets (name -> ids after the first),
## then restores what this table showed last this session.
func set_columns(defs: Array, sets: Dictionary = {}) -> void:
	columns.clear()
	for def in defs:
		var column: Dictionary = (def as Dictionary).duplicate()
		column["id"] = StringName(column["id"])
		if not column.has("width"):
			column["width"] = BADGE_WIDTH * 3 if column.get("badges", false) else DEFAULT_WIDTH
		columns.append(column)
	column_sets = sets.duplicate(true)
	var remembered: Dictionary = _remembered.get(table_id, {}) if table_id != "" else {}
	var ids: Array[StringName] = []
	for column in columns.slice(1):
		ids.append(column["id"])
	if remembered.has("columns"):
		shown.assign((remembered["columns"] as Array).filter(func(id: StringName) -> bool: return ids.has(id)))
		current_set = str(remembered.get("set", ""))
	elif not column_sets.is_empty():
		current_set = str(column_sets.keys()[0])
		shown = _set_ids(current_set)
	else:
		current_set = ""
		shown = ids
	if remembered.has("sort") and (remembered["sort"] == columns[0]["id"] or ids.has(remembered["sort"])):
		sort_column = remembered["sort"]
		sort_descending = bool(remembered.get("descending", false))
	_build_toolbar()
	_build_columns()
	_sort()
	_relayout()

## Sets the rows (see the class doc). Keeps the selection when its id is still there.
func set_rows(rows: Array) -> void:
	_rows.clear()
	for row in rows:
		_rows.append(row)
	if selected_id != null and not _rows.any(func(row: Dictionary) -> bool: return row.get("id") == selected_id):
		selected_id = null
	focused_index = clampi(focused_index, -1, _rows.size() - 1)
	_sort()
	_relayout()

## The empty state's sentence and action (§8.4: why it's empty and what to do).
func set_empty_text(text: String, action_text: String = "") -> void:
	_empty.show_state(EmptyState.Kind.EMPTY, text, action_text)

func row_count() -> int:
	return _rows.size()

## The row shown at `index` (in the current sort).
func row_at(index: int) -> Dictionary:
	return _rows[_order[index]]

## The rows' ids in the order shown.
func ids_in_order() -> Array:
	var ids := []
	for index in _order:
		ids.append(_rows[index].get("id"))
	return ids

func cell_text(index: int, column: StringName) -> String:
	return str((row_at(index).get("cells", {}) as Dictionary).get(column, ""))

## Every cell's text and tooltip, row by row (for tests and the screens' text checks).
func text_dump() -> String:
	var lines := PackedStringArray()
	for index in range(_order.size()):
		var row := row_at(index)
		var parts := PackedStringArray()
		for column in columns:
			parts.append(str((row.get("cells", {}) as Dictionary).get(column["id"], "")))
			var tip := str((row.get("tips", {}) as Dictionary).get(column["id"], ""))
			if tip != "":
				parts.append(tip)
		for status in row.get("badges", []):
			parts.append(str(status.get("detail", "")))
		lines.append("  ".join(parts))
	return "\n".join(lines)

## How many rows are built (the virtualisation's measure).
func built_row_count() -> int:
	return _pool.size()

## How many rows fit in view.
func rows_in_view() -> int:
	return ceili(_view_height() / float(ROW_HEIGHT))

func is_empty_shown() -> bool:
	return _empty.visible

## Sorts by `column`: the same column again flips the direction, unless `descending` is given.
func sort_by(column: StringName, descending: int = -1) -> void:
	if descending >= 0:
		sort_descending = descending == 1
	elif column == sort_column:
		sort_descending = not sort_descending
	else:
		sort_descending = bool(_column(column).get("numeric", false))
	sort_column = column
	_remember()
	_sort()
	_update_headers()
	_bind_rows()
	sort_changed.emit(sort_column, sort_descending)

## The header cell of `column` (a Button), for focus and tests.
func header_button(column: StringName) -> Button:
	return _frozen_header if column == columns[0]["id"] else _headers.get(column)

func column_set_names() -> Array:
	return column_sets.keys()

func use_column_set(set_name: String) -> void:
	if not column_sets.has(set_name):
		return
	current_set = set_name
	shown = _set_ids(set_name)
	_remember()
	_build_toolbar()
	_build_columns()
	_relayout()

## Shows or hides a column (the chooser); the set becomes the manager's own ("").
func set_column_shown(column: StringName, on: bool) -> void:
	if on == shown.has(column) or column == columns[0]["id"]:
		return
	if on:
		var ids: Array[StringName] = []
		for each in columns.slice(1):
			if shown.has(each["id"]) or each["id"] == column:
				ids.append(each["id"])
		shown = ids
	else:
		shown.erase(column)
	current_set = ""
	_remember()
	_build_toolbar()
	_build_columns()
	_relayout()

func select_id(id: Variant) -> void:
	for index in range(_order.size()):
		if row_at(index).get("id") == id:
			select_index(index)
			return

func select_index(index: int) -> void:
	if index < 0 or index >= _order.size():
		return
	selected_id = row_at(index).get("id")
	focused_index = index
	_scroll_to(index)
	_bind_rows()
	row_selected.emit(selected_id)

## The index of the selected row in the current sort, or -1.
func selected_index() -> int:
	for index in range(_order.size()):
		if row_at(index).get("id") == selected_id:
			return index
	return -1

## Scrolls the rows to `pixels` from the top (the scroll bar does this too).
func scroll_to_pixels(pixels: float) -> void:
	_vbar.value = pixels
	_bind_rows()

## The control that takes focus for the rows.
func rows_control() -> Control:
	return _frozen_body

# --- Building ---

func _make_body() -> Control:
	var body := Control.new()
	body.clip_contents = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.gui_input.connect(_on_body_input.bind(body))
	body.mouse_exited.connect(func() -> void:
		hovered_index = -1
		_bind_rows())
	return body

func _ring_panel(variation: StringName, body: Control) -> Panel:
	var ring := Panel.new()
	ring.theme_type_variation = variation
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	ring.z_index = 1
	body.add_child(ring)
	return ring

func _header_button(_index: int) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"TableHeaderButton"
	button.custom_minimum_size = Vector2(0, HEADER_HEIGHT)
	button.clip_text = true
	button.focus_mode = Control.FOCUS_ALL
	return button

func _build_toolbar() -> void:
	for child in _set_buttons.get_children():
		_set_buttons.remove_child(child)
		child.free()
	for set_name in column_sets:
		var button := Button.new()
		button.text = tr(str(set_name))
		button.toggle_mode = true
		button.button_group = _set_group
		button.theme_type_variation = &"ButtonSegment"
		button.button_pressed = set_name == current_set
		button.pressed.connect(use_column_set.bind(str(set_name)))
		_set_buttons.add_child(button)
	var popup := _chooser.get_popup()
	popup.clear()
	for index in range(1, columns.size()):
		popup.add_check_item(_title(columns[index]), index)
		popup.set_item_checked(popup.item_count - 1, shown.has(columns[index]["id"]))
	_toolbar.visible = columns.size() > 2

func _on_chooser(id: int) -> void:
	set_column_shown(columns[id]["id"], not shown.has(columns[id]["id"]))

func _build_columns() -> void:
	for child in _header.get_children():
		_header.remove_child(child)
		child.free()
	_headers.clear()
	var first := columns[0]
	_setup_header(_frozen_header, first)
	_frozen_header.custom_minimum_size.x = int(first["width"])
	for id in shown:
		var button := _header_button(0)
		_setup_header(button, _column(id))
		button.custom_minimum_size.x = int(_column(id)["width"])
		_header.add_child(button)
		_headers[id] = button
	_frozen_body.custom_minimum_size.x = int(first["width"])
	_body.custom_minimum_size.x = _rest_width()
	_clear_pool()
	_update_headers()

func _setup_header(button: Button, column: Dictionary) -> void:
	for connection in button.pressed.get_connections():
		button.pressed.disconnect(connection["callable"])
	button.pressed.connect(sort_by.bind(column["id"]))
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT if column.get("numeric", false) else HORIZONTAL_ALIGNMENT_LEFT
	button.set_meta(&"column", column["id"])
	if column.get("badges", false):
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER

func _update_headers() -> void:
	if columns.is_empty():
		return
	for button in [_frozen_header] + _headers.values():
		var column := _column((button as Button).get_meta(&"column"))
		var sorted: bool = column["id"] == sort_column
		var arrow := (ARROW_DOWN if sort_descending else ARROW_UP) if sorted else ""
		(button as Button).text = _title(column) + arrow
		var tip := str(column.get("tooltip", ""))
		(button as Button).tooltip_text = (tip if tip != "" else _title(column)) + "\n" + tr("Select to sort")
		(button as Button).accessibility_name = tip if tip != "" else _title(column)
		(button as Button).accessibility_description = (tr("Sorted, highest first") if sort_descending else tr("Sorted, lowest first")) if sorted else ""

func _title(column: Dictionary) -> String:
	return tr(str(column.get("title", column["id"])))

func _column(id: StringName) -> Dictionary:
	for column in columns:
		if column["id"] == id:
			return column
	return {}

func _set_ids(set_name: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in column_sets.get(set_name, []):
		if not _column(StringName(id)).is_empty():
			ids.append(StringName(id))
	return ids

func _rest_width() -> int:
	var width := 0
	for id in shown:
		width += int(_column(id)["width"])
	return width

func _remember() -> void:
	if table_id != "":
		_remembered[table_id] = {"set": current_set, "columns": shown.duplicate(), "sort": sort_column, "descending": sort_descending}

## Forgets what every table remembered (tests).
static func forget_all() -> void:
	_remembered.clear()

# --- Sorting ---

func _sort() -> void:
	_order.clear()
	for index in range(_rows.size()):
		_order.append(index)
	_mark_dirty()
	if sort_column == &"" or columns.is_empty():
		return
	var column := _column(sort_column)
	var numeric := bool(column.get("numeric", false))
	var badges := bool(column.get("badges", false))
	var keys := []
	for row in _rows:
		keys.append(_sort_key(row, sort_column, numeric, badges))
	var descending := sort_descending
	_order.sort_custom(func(a: int, b: int) -> bool:
		var ka: Variant = keys[a]
		var kb: Variant = keys[b]
		if ka == kb:
			return a < b
		return (ka > kb) if descending else (ka < kb))
	_mark_dirty()

static func _sort_key(row: Dictionary, column: StringName, numeric: bool, badges: bool) -> Variant:
	var sort: Dictionary = row.get("sort", {})
	if sort.has(column):
		var value: Variant = sort[column]
		return float(value) if numeric and (value is int or value is float) else value
	if badges:
		return float((row.get("badges", []) as Array).size())
	var text := str((row.get("cells", {}) as Dictionary).get(column, ""))
	if numeric:
		return text.to_float() if text.is_valid_float() or text.is_valid_int() else -INF
	return text.to_lower()

# --- Virtualised rows ---

func _view_height() -> float:
	if fit_content:
		return mini(_rows.size(), FIT_MAX_ROWS) * ROW_HEIGHT
	if _frozen_body.size.y > 0.0:
		return _frozen_body.size.y
	var toolbar := HEADER_HEIGHT + 8 if _toolbar.visible else 0
	return maxf(size.y - HEADER_HEIGHT - toolbar, float(ROW_HEIGHT * 10))

func _relayout() -> void:
	if columns.is_empty() or _frozen_body == null:
		return
	var empty := _rows.is_empty()
	_empty.visible = empty
	_frame.visible = not empty
	var fit_rows := mini(_rows.size(), FIT_MAX_ROWS)
	var body_height := fit_rows * ROW_HEIGHT if fit_content else MIN_VISIBLE_ROWS * ROW_HEIGHT
	_frozen_body.custom_minimum_size.y = body_height
	_body.custom_minimum_size.y = body_height
	var wanted := mini(_rows.size(), rows_in_view() + VIRTUAL_MARGIN)
	if fit_content and _rows.size() <= FIT_MAX_ROWS:
		wanted = _rows.size()
	while _pool.size() < wanted:
		_pool.append(_build_row())
	while _pool.size() > wanted:
		var slot: Dictionary = _pool.pop_back()
		(slot["frozen"] as Node).free()
		(slot["rest"] as Node).free()
	var total := _rows.size() * ROW_HEIGHT
	_vbar.max_value = total
	_vbar.page = _view_height()
	_vbar.visible = total > _view_height() + 0.5
	_bind_rows()

func _clear_pool() -> void:
	for slot in _pool:
		(slot["frozen"] as Node).free()
		(slot["rest"] as Node).free()
	_pool.clear()

func _build_row() -> Dictionary:
	var frozen := Panel.new()
	frozen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frozen.size = Vector2(_frozen_body.custom_minimum_size.x, ROW_HEIGHT)
	_frozen_body.add_child(frozen)
	_frozen_body.move_child(_frozen_ring, -1)
	var edge := Panel.new()
	edge.theme_type_variation = &"TableEdge"
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.size = Vector2(3, ROW_HEIGHT)
	frozen.add_child(edge)
	var first := _cell_label(columns[0])
	first.position = Vector2(ThemeTokens.space(2) + 3, 0)
	first.size = Vector2(int(columns[0]["width"]) - ThemeTokens.space(3) - 3, ROW_HEIGHT)
	frozen.add_child(first)
	var rest := Panel.new()
	rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest.size = Vector2(_rest_width(), ROW_HEIGHT)
	_body.add_child(rest)
	_body.move_child(_ring, -1)
	var cells := {}
	var x := 0
	for id in shown:
		var column := _column(id)
		var width := int(column["width"])
		var cell: Control
		if column.get("badges", false):
			cell = HBoxContainer.new()
			cell.theme_type_variation = &"HBoxTight"
			(cell as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
		else:
			cell = _cell_label(column)
		cell.position = Vector2(x + ThemeTokens.space(2), 0)
		cell.size = Vector2(width - ThemeTokens.space(4), ROW_HEIGHT)
		rest.add_child(cell)
		cells[id] = cell
		x += width
	return {"frozen": frozen, "rest": rest, "edge": edge, "first": first, "cells": cells, "bound": -1}

func _cell_label(column: Dictionary) -> Label:
	var label := Label.new()
	var numeric := bool(column.get("numeric", false))
	label.theme_type_variation = &"LabelNumeric" if numeric else &""
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if numeric else HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label

func _first_row() -> int:
	return 0 if fit_content and _rows.size() <= FIT_MAX_ROWS else floori(_vbar.value / ROW_HEIGHT)

func _bind_rows() -> void:
	if columns.is_empty():
		return
	var first := _first_row()
	var offset := 0.0 if fit_content and _rows.size() <= FIT_MAX_ROWS else -fmod(_vbar.value, ROW_HEIGHT)
	_frozen_ring.visible = false
	_ring.visible = false
	for k in range(_pool.size()):
		var slot: Dictionary = _pool[k]
		var index := first + k
		var frozen: Panel = slot["frozen"]
		var rest: Panel = slot["rest"]
		var y := k * ROW_HEIGHT + offset
		frozen.position.y = y
		rest.position.y = y
		var present := index < _order.size()
		frozen.visible = present
		rest.visible = present
		if not present:
			continue
		var row := row_at(index)
		var own := bool(row.get("own", false))
		var selected: bool = selected_id != null and row.get("id") == selected_id
		var hovered := index == hovered_index
		var style := &"TableRowSelected" if selected else (&"TableRowHover" if own or hovered else &"TableRow")
		frozen.theme_type_variation = style
		rest.theme_type_variation = style
		(slot["edge"] as Panel).visible = own
		if index == focused_index and (_frozen_body.has_focus() or preview_focus):
			_frozen_ring.position = Vector2(0, y)
			_frozen_ring.size = Vector2(_frozen_body.size.x if _frozen_body.size.x > 0 else _frozen_body.custom_minimum_size.x, ROW_HEIGHT)
			_frozen_ring.visible = true
			_ring.position = Vector2(0, y)
			_ring.size = Vector2(_rest_width(), ROW_HEIGHT)
			_ring.visible = true
		if int(slot["bound"]) == index and not slot.get("dirty", true):
			continue
		slot["bound"] = index
		var cells: Dictionary = row.get("cells", {})
		var tips: Dictionary = row.get("tips", {})
		var first_id: StringName = columns[0]["id"]
		var first_label: Label = slot["first"]
		first_label.text = str(cells.get(first_id, ""))
		first_label.tooltip_text = str(tips.get(first_id, ""))
		for id in shown:
			var cell: Control = slot["cells"][id]
			if cell is Label:
				(cell as Label).text = str(cells.get(id, ""))
				cell.tooltip_text = str(tips.get(id, ""))
			else:
				for child in cell.get_children():
					cell.remove_child(child)
					child.queue_free()
				for status in row.get("badges", []):
					cell.add_child(StatusBadge.make(status["kind"], str(status.get("detail", ""))))
	for slot in _pool:
		slot["dirty"] = false

## Rows changed (new data or a new sort): every built row binds again.
func _mark_dirty() -> void:
	for slot in _pool:
		slot["dirty"] = true

func _scroll_to(index: int) -> void:
	if fit_content and _rows.size() <= FIT_MAX_ROWS:
		return
	var top := index * ROW_HEIGHT
	if top < _vbar.value:
		_vbar.value = top
	elif top + ROW_HEIGHT > _vbar.value + _view_height():
		_vbar.value = top + ROW_HEIGHT - _view_height()

func _on_focus_changed() -> void:
	if _frozen_body.has_focus() and focused_index < 0 and not _order.is_empty():
		focused_index = maxi(selected_index(), 0)
	_bind_rows()

func _index_at(body: Control, at: Vector2) -> int:
	var offset := 0.0 if fit_content and _rows.size() <= FIT_MAX_ROWS else fmod(_vbar.value, ROW_HEIGHT)
	var index := _first_row() + int((at.y + offset) / ROW_HEIGHT)
	return index if index >= 0 and index < _order.size() else -1

func _on_body_input(event: InputEvent, body: Control) -> void:
	if event is InputEventMouseMotion:
		var index := _index_at(body, (event as InputEventMouseMotion).position)
		if index != hovered_index:
			hovered_index = index
			_bind_rows()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _vbar.visible:
				scroll_to_pixels(_vbar.value + ROW_HEIGHT * WHEEL_ROWS * (-1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
				_accept()
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			var index := _index_at(body, button.position)
			_frozen_body.grab_focus()
			if index >= 0:
				select_index(index)
				if button.double_click:
					row_activated.emit(selected_id)
			_accept()
	elif body == _frozen_body and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		_on_key(event)

func _on_key(event: InputEvent) -> void:
	if _order.is_empty():
		return
	var step := 0
	if event.is_action_pressed(&"ui_down", true):
		step = 1
	elif event.is_action_pressed(&"ui_up", true):
		step = -1
	elif event.is_action_pressed(&"ui_page_down", true):
		step = rows_in_view()
	elif event.is_action_pressed(&"ui_page_up", true):
		step = -rows_in_view()
	elif event.is_action_pressed(&"ui_accept"):
		select_index(maxi(focused_index, 0))
		row_activated.emit(selected_id)
		_accept()
		return
	if step == 0:
		return
	if (step == -1 and focused_index <= 0) or (step == 1 and focused_index >= _order.size() - 1):
		return  # let focus leave the table
	focused_index = clampi(focused_index + step, 0, _order.size() - 1)
	_scroll_to(focused_index)
	_bind_rows()
	_accept()

func _accept() -> void:
	if is_inside_tree():
		accept_event()
