class_name Sheet
extends Control

## A sheet (U2, docs/ui-design.md §8.6): secondary content over the current view (a player
## profile, a filter panel), from the right on Expanded and Wide layouts and from the bottom on
## Compact and Medium. Back or Escape closes it (as does the scrim or its close button), and
## focus returns to what opened it.

signal closed

const SIDE_WIDTH := 420.0
## A bottom sheet's share of the height.
const BOTTOM_SHARE := 0.6

var side := true
var opener: Control
var panel: PanelContainer
var title_label: Label
var content: VBoxContainer
var close_button: Button

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scrim := Panel.new()
	scrim.theme_type_variation = &"PanelScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			close())
	add_child(scrim)
	panel = PanelContainer.new()
	panel.theme_type_variation = &"PanelSheet"
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	title_label = UiKit.label("", &"heading")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	close_button = UiButton.quiet(tr("Close"), close)
	head.add_child(close_button)
	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)

## Opens a sheet titled `title` over `host` holding `body`; focus returns to `from` on close.
static func open(host: Control, title: String, body: Control, from: Control = null) -> Sheet:
	var sheet := Sheet.new()
	sheet.title_label.text = title
	sheet.accessibility_name = title
	sheet.content.add_child(body)
	sheet.opener = from
	host.add_child(sheet)
	sheet.place(UiLayout.layout_class(host))
	return sheet

func _ready() -> void:
	close_button.grab_focus.call_deferred()

## Places the panel for a layout class: from the right on Expanded and Wide, else from the bottom.
func place(layout_class: int) -> void:
	side = layout_class >= UiLayout.LayoutClass.EXPANDED
	if side:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.anchor_top = 0.0
		panel.anchor_bottom = 1.0
		panel.offset_left = -SIDE_WIDTH
		panel.offset_right = 0.0
		panel.offset_top = 0.0
		panel.offset_bottom = 0.0
	else:
		panel.anchor_left = 0.0
		panel.anchor_right = 1.0
		panel.anchor_top = 1.0 - BOTTOM_SHARE
		panel.anchor_bottom = 1.0
		panel.offset_left = 0.0
		panel.offset_right = 0.0
		panel.offset_top = 0.0
		panel.offset_bottom = 0.0

func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	if opener != null and is_instance_valid(opener) and opener.is_inside_tree():
		opener.grab_focus()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
