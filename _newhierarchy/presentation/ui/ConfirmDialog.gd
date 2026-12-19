class_name ConfirmDialog
extends Control

## The confirmation dialog (U2, docs/ui-design.md §8.6, principle 8): for irreversible or
## costly actions only. The title states the action, the body states the cost, the buttons
## are the action's verb and Cancel, and Cancel (the safe choice) has the initial focus. Back
## or Escape cancels.

signal confirmed
signal cancelled

var title_label: Label
var body_label: Label
var cancel_button: Button
var action_button: Button
var opener: Control

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scrim := Panel.new()
	scrim.theme_type_variation = &"PanelScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelSheet"
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.theme_type_variation = &"VBoxLoose"
	column.custom_minimum_size = Vector2(360, 0)
	panel.add_child(column)
	title_label = UiKit.label("", &"heading")
	column.add_child(title_label)
	body_label = UiKit.label("", &"body", &"text.secondary")
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.custom_minimum_size = Vector2(360, 0)
	column.add_child(body_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	cancel_button = UiButton.secondary(tr("Cancel"), cancel)
	buttons.add_child(cancel_button)
	action_button = UiButton.danger("", confirm)
	buttons.add_child(action_button)

## Asks over `host`: `title` (the action), `body` (its cost), `verb` (the action's button).
## `on_confirm` runs if confirmed. `danger` false makes the action Primary (costly, not destructive).
static func ask(host: Control, title: String, body: String, verb: String, on_confirm: Callable = Callable(),
		danger: bool = true, from: Control = null) -> ConfirmDialog:
	var dialog := ConfirmDialog.new()
	dialog.title_label.text = title
	dialog.body_label.text = body
	dialog.action_button.text = verb
	UiButton.set_kind(dialog.action_button, UiButton.Kind.DANGER if danger else UiButton.Kind.PRIMARY)
	dialog.accessibility_name = title
	dialog.accessibility_description = body
	dialog.opener = from
	if on_confirm.is_valid():
		dialog.confirmed.connect(on_confirm)
	# The dialog covers the whole window. Inside a container (the match day's column) the
	# container would lay it out as one more row, so it goes on the window's root instead.
	var layer: Node = host.get_window() if host.is_inside_tree() else host
	layer.add_child(dialog)
	return dialog

## The safe choice has the initial focus (§8.6).
func initial_focus() -> Control:
	return cancel_button

func _ready() -> void:
	initial_focus().grab_focus.call_deferred()

func confirm() -> void:
	_close()
	confirmed.emit()

func cancel() -> void:
	_close()
	cancelled.emit()

func _close() -> void:
	if opener != null and is_instance_valid(opener) and opener.is_inside_tree():
		opener.grab_focus()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
