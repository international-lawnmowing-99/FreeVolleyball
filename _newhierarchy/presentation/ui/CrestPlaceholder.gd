class_name CrestPlaceholder
extends Control

## A club's crest at a width (U10, docs/ui-design.md §8.13): U7's ClubCrest drawing the club's
## recipe when its colours carry one (`UiKit.club_colours` of a club with an identity), else a
## shield in the club's primary colour with a band of its secondary, a `club.glow` rim and the
## club's initials in the display face. Never an image, never a real club's crest.

var colours: Dictionary = {}
var initials := ""

static func make(club_colours: Dictionary, club_name: String, width: float) -> CrestPlaceholder:
	var crest := CrestPlaceholder.new()
	crest.setup(club_colours, club_name, width)
	return crest

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func setup(club_colours: Dictionary, club_name: String, width: float) -> void:
	colours = club_colours
	initials = UiKit.initials(club_name)
	custom_minimum_size = Vector2(width, roundf(width * 1.17))
	tooltip_text = club_name
	accessibility_name = "%s crest" % club_name
	for child in get_children():
		child.queue_free()
	var recipe: Dictionary = club_colours.get("recipe", {})
	if not recipe.is_empty():
		var drawn := ClubCrest.new()
		drawn.decorative = true
		drawn.crest_size = roundf(width * 1.17)
		drawn.set_recipe(recipe, club_name)
		add_child(drawn)
	queue_redraw()

func _shield(inset: float) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	return PackedVector2Array([Vector2(inset, inset + h * 0.04), Vector2(w * 0.5, inset), Vector2(w - inset, inset + h * 0.04),
		Vector2(w - inset, h * 0.55), Vector2(w * 0.5, h - inset * 1.4), Vector2(inset, h * 0.55)])

func _draw() -> void:
	if colours.is_empty() or size.x <= 0.0 or not (colours.get("recipe", {}) as Dictionary).is_empty():
		return
	var rim := maxf(1.5, size.x * 0.045)
	draw_colored_polygon(_shield(0.0), colours["glow"])
	draw_colored_polygon(_shield(rim), colours["deep"])
	draw_colored_polygon(_shield(rim * 2.2), colours["primary"])
	var band := PackedVector2Array([Vector2(rim * 2.2, size.y * 0.30), Vector2(size.x - rim * 2.2, size.y * 0.30),
		Vector2(size.x - rim * 2.2, size.y * 0.44), Vector2(rim * 2.2, size.y * 0.44)])
	draw_colored_polygon(band, Color(colours["secondary"], 0.85))
	var font_size := roundi(size.x * (0.34 if initials.length() > 2 else 0.42))
	var font := ThemeBuilder.saira(800, font_size, font_size, 0.0, true)
	var width := font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var ink := ThemeTokens.color(&"text.primary")
	draw_string(font, Vector2((size.x - width) * 0.5, size.y * 0.72), initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
