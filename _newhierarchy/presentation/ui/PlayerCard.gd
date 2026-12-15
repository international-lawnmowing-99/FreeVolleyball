class_name PlayerCard
extends Button

## The player card (U2, docs/ui-design.md §8.11): a chip (its spot or note, the name, status
## badges) plus the numbers the context needs, and, where a choice is being made, its
## legality as a badge and a word ("Can come on", "Can't: …") rather than only a fill colour.
## A Button, so a panel can make it choosable; its states are the theme's ButtonCard
## variations (chosen is an accent outline, out a dimmer surface).

enum Legality { NONE, CAN, CANNOT, OUT, CHOSEN }

const SIZE := Vector2(188, 70)
const VARIATIONS := {
	Legality.NONE: &"ButtonCard", Legality.CAN: &"ButtonCard", Legality.CANNOT: &"ButtonCard",
	Legality.OUT: &"ButtonCardOut", Legality.CHOSEN: &"ButtonCardChosen",
}
const LEGALITY_ICONS := {Legality.CAN: &"can", Legality.CANNOT: &"cannot", Legality.OUT: &"cannot", Legality.CHOSEN: &"substitution"}
const LEGALITY_TONES := {Legality.CAN: &"positive", Legality.CANNOT: &"negative", Legality.OUT: &"text.secondary", Legality.CHOSEN: &"accent"}

var legality: Legality = Legality.NONE
var legality_word := ""
var tag := ""
var player_name := ""
var detail := ""
var _tag: Label
var _chip: PlayerChip
var _detail: Label
var _legality_row: HBoxContainer
var _legality_icon: TextureRect
var _legality_word: Label

func _init() -> void:
	custom_minimum_size = SIZE
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	var margin := MarginContainer.new()
	margin.theme_type_variation = &"MarginPanel"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, ThemeTokens.space(2) if side in [&"margin_left", &"margin_right"] else ThemeTokens.space(1))
	add_child(margin)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(lines)
	var top := HBoxContainer.new()
	top.theme_type_variation = &"HBoxTight"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	_tag = UiKit.label("", &"caption")
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_tag)
	_chip = PlayerChip.new()
	_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.set_role(_chip.name_label, &"label", &"text.primary")
	top.add_child(_chip)
	_detail = UiKit.label("", &"caption")
	_detail.clip_text = true
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(_detail)
	_legality_row = HBoxContainer.new()
	_legality_row.theme_type_variation = &"HBoxTight"
	_legality_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(_legality_row)
	_legality_icon = TextureRect.new()
	_legality_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_legality_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_legality_icon.custom_minimum_size = Vector2(14, 14)
	_legality_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legality_row.add_child(_legality_icon)
	_legality_word = UiKit.label("", &"caption")
	_legality_word.clip_text = true
	_legality_word.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_legality_word.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legality_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legality_row.add_child(_legality_word)
	set_legality(Legality.NONE)

## Fills the card: `card_tag` (its spot or note: "P4", "libero in"), the player's name and
## role, the context's numbers (`numbers`, one line) and status badges.
func setup(card_tag: String, name: String, role: String = "", numbers: String = "", statuses: Array = []) -> void:
	tag = card_tag
	player_name = name
	detail = numbers
	_tag.text = card_tag
	_tag.visible = card_tag != ""
	_chip.setup(name, role, statuses)
	_chip.role_label.visible = false
	_detail.text = numbers
	_detail.visible = numbers != ""
	_update_spoken()

## An empty spot (no player): the tag alone, disabled.
func setup_empty(card_tag: String) -> void:
	setup(card_tag, "")
	set_legality(Legality.NONE)
	disabled = true

## Shows `state` with `word` (a default word for it when ""), e.g. CANNOT and "Can't: the libero replaced him".
func set_legality(state: Legality, word: String = "") -> void:
	legality = state
	theme_type_variation = VARIATIONS[state]
	legality_word = word if word != "" else default_word(state)
	_legality_row.visible = state != Legality.NONE
	if state != Legality.NONE:
		var tone: StringName = LEGALITY_TONES[state]
		_legality_icon.texture = Icons.icon(LEGALITY_ICONS[state])
		_legality_icon.modulate = ThemeTokens.color(tone)
		_legality_word.text = legality_word
		UiKit.set_tone(_legality_word, tone if state != Legality.OUT else &"", &"text.secondary")
	_update_spoken()

func default_word(state: Legality) -> String:
	match state:
		Legality.CAN:
			return tr("Can come on")
		Legality.CANNOT:
			return tr("Can't come on")
		Legality.OUT:
			return tr("Out")
		Legality.CHOSEN:
			return tr("Chosen")
	return ""

## Everything the card says, line by line (its accessible name; tests read it).
func summary() -> String:
	var lines := PackedStringArray()
	lines.append(("%s  %s" % [tag, player_name]).strip_edges())
	if detail != "":
		lines.append(detail)
	if legality != Legality.NONE:
		lines.append(legality_word)
	return "\n".join(lines)

func _update_spoken() -> void:
	accessibility_name = summary().replace("\n", ", ")
