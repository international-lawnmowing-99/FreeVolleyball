class_name EmptyState
extends VBoxContainer

## Empty, loading and error states for a list or view (U2, docs/ui-design.md §8.12, §8.4): a
## sentence saying why and what to do, and the action when there is one ("No free agents
## match these filters." + "Clear filters"). Loading says what it is doing; an error says what
## happened, never a stack trace, and stays until resolved (§8.7).

signal action_pressed

enum Kind { EMPTY, LOADING, ERROR }

var kind: Kind = Kind.EMPTY
var message: Label
var action: Button

func _init() -> void:
	theme_type_variation = &"VBoxLoose"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message = UiKit.label("", &"body", &"text.secondary")
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(240, 0)
	add_child(message)
	action = UiButton.quiet("")
	action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	action.visible = false
	action.pressed.connect(func() -> void: action_pressed.emit())
	add_child(action)

static func make(text: String, action_text: String = "", state: Kind = Kind.EMPTY) -> EmptyState:
	var made := EmptyState.new()
	made.show_state(state, text, action_text)
	return made

## Shows `text` (already translated) in `state`, with an action button when `action_text` is set.
func show_state(state: Kind, text: String, action_text: String = "") -> void:
	kind = state
	message.text = text
	UiKit.set_tone(message, &"negative" if state == Kind.ERROR else &"text.secondary", &"text.primary")
	action.text = action_text
	action.visible = action_text != ""
	accessibility_name = text
