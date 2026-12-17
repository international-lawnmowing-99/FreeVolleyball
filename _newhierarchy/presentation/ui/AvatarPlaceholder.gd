class_name AvatarPlaceholder
extends Control

## A player's avatar until U11's portraits (U10, docs/ui-design.md §7.13, §6.3's squad strip):
## a circle in the club's gradient colours with the player's initials, greyed when the player
## is out, and their status badge at its corner. U11's PlayerPortrait replaces it (the avatar
## crop); its pending state is a silhouette, never a blank.

const SIZE := 56

var colours: Dictionary = {}
var initials := ""
var out := false
var _badged := false

static func make(club_colours: Dictionary, first_name: String, last_name: String, statuses: Array, is_out: bool) -> AvatarPlaceholder:
	var avatar := AvatarPlaceholder.new()
	avatar.colours = club_colours
	avatar.initials = (first_name.left(1) + last_name.left(1)).to_upper()
	avatar.out = is_out
	avatar.tooltip_text = "%s %s" % [first_name, last_name]
	avatar.accessibility_name = avatar.tooltip_text
	if not statuses.is_empty():
		var badge := StatusBadge.make(statuses[0]["kind"], str(statuses[0].get("detail", "")))
		badge.position = Vector2(SIZE - 18, SIZE - 18)
		avatar.add_child(badge)
		avatar._badged = true
		avatar.tooltip_text += " · " + str(StatusBadge.WORDS.get(statuses[0]["kind"], ""))
	return avatar

func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _draw() -> void:
	if colours.is_empty():
		return
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5
	var fill: Color = colours["mid"]
	var deep: Color = colours["deep"]
	if out:
		fill = Color.from_hsv(0, 0, fill.get_luminance() * 0.7)
		deep = Color.from_hsv(0, 0, deep.get_luminance() * 0.7)
	draw_circle(centre, radius, deep)
	draw_circle(centre + Vector2(radius * 0.12, -radius * 0.12), radius * 0.82, fill.lerp(deep, 0.35))
	draw_arc(centre, radius - 0.5, 0.0, TAU, 48, Color(colours["glow"], 0.35 if not out else 0.15), 1.0, true)
	var font_size := roundi(radius * 0.72)
	var font := ThemeBuilder.saira(700, font_size, font_size)
	var width := font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var ink := ThemeTokens.color(&"text.primary" if not out else &"text.secondary")
	draw_string(font, Vector2(centre.x - width * 0.5, centre.y + font_size * 0.34), initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	if _badged:
		# A disc behind the badge so its icon reads over the avatar.
		draw_circle(Vector2(size.x - 10, size.y - 10), 12.0, ThemeTokens.color(&"surface.1"))
