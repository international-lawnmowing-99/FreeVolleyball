class_name PlayerChip
extends HBoxContainer

## The player chip (U2, docs/ui-design.md §8.11): shirt number when there is one, name, role
## abbreviation and status badges, in one line, for lists and courts. PlayerCard builds on it.

## Role abbreviations for the chip (table headers and chips only, §3 principle 6; the full
## name is in the tooltip).
const ROLE_ABBREVIATIONS := {
	"Setter": "S", "Setter (5-1)": "S", "Opposite": "OPP", "Outside hitter": "OH", "Middle blocker": "MB", "Libero": "L",
}

var number_label: Label
var name_label: Label
var role_label: Label
var badges: HBoxContainer

func _init() -> void:
	theme_type_variation = &"HBoxTight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	number_label = UiKit.label("", &"numeric", &"text.secondary")
	name_label = UiKit.label("", &"body")
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_label = UiKit.label("", &"caption")
	badges = HBoxContainer.new()
	badges.theme_type_variation = &"HBoxTight"
	for part in [number_label, name_label, role_label, badges]:
		(part as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE if part != badges else Control.MOUSE_FILTER_PASS
		add_child(part)

static func make(name: String, role: String = "", statuses: Array = [], number: int = -1) -> PlayerChip:
	var chip := PlayerChip.new()
	chip.setup(name, role, statuses, number)
	return chip

## `role` is the role's full name; the chip shows its abbreviation.
func setup(name: String, role: String = "", statuses: Array = [], number: int = -1) -> void:
	number_label.text = str(number) if number >= 0 else ""
	number_label.visible = number >= 0
	name_label.text = name
	role_label.text = abbreviation(role)
	role_label.tooltip_text = role
	role_label.visible = role != ""
	for child in badges.get_children():
		badges.remove_child(child)
		child.queue_free()
	for status in statuses:
		badges.add_child(StatusBadge.make(status["kind"], str(status.get("detail", ""))))
	accessibility_name = spoken(name, role, statuses, number)

static func abbreviation(role: String) -> String:
	return str(ROLE_ABBREVIATIONS.get(role, role.left(3).to_upper() if role != "" else ""))

## "4, A. Barahona, Setter, Injured: …".
static func spoken(name: String, role: String, statuses: Array, number: int = -1) -> String:
	var parts := PackedStringArray()
	if number >= 0:
		parts.append(str(number))
	parts.append(name)
	if role != "":
		parts.append(role)
	for status in statuses:
		var badge := StatusBadge.make(status["kind"], str(status.get("detail", "")))
		parts.append(badge.spoken())
		badge.free()
	return ", ".join(parts)
