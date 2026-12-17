class_name ClubCrest
extends Control

## A club's crest (U7, docs/ui-design.md §7.12, §8.13, §11.6), drawn from its recipe
## (ClubIdentity.crest) as vector shapes, no images, so it is sharp at any size from 16 to
## 160 px: the shape filled with the field colour, the division in the band colour clipped to
## the shape, the emblem, a soft sheen, and a light edge that holds on dark surfaces. Without a
## recipe it draws a plain shield in the surface colours (the fallback state, §12).
##
## Its accessible name is "<club> crest", unless `decorative` is set because the club's name
## is already beside it (§8.13).
##
##   var crest := ClubCrest.new()
##   crest.set_club(club)        # or set_recipe(identity.crest, "Valdora Volley")
##   crest.crest_size = 30

## The recipe's drawing space (the style frames' crest viewBox).
const VIEW := Vector2(120, 140)
const MIN_SIZE := 16.0
const MAX_SIZE := 160.0
## Points per curve segment and per circle.
const CURVE_STEPS := 10
const CIRCLE_STEPS := 40

## Height in px (16–160); the width follows the shape's 6:7.
var crest_size := 64.0: set = set_crest_size
## The crest recipe drawn ({} for the fallback shield).
var recipe: Dictionary = {}
var club_name := ""
## The club's name is beside the crest: no accessible name of its own.
var decorative := false:
	set(value):
		decorative = value
		_update_name()
var _geometry: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_crest_size(crest_size)

func set_crest_size(value: float) -> void:
	crest_size = clampf(value, MIN_SIZE, MAX_SIZE)
	custom_minimum_size = Vector2(roundf(crest_size * VIEW.x / VIEW.y), crest_size)
	queue_redraw()

func set_club(club: ClubData) -> void:
	set_recipe(club.identity.crest if club != null and club.identity != null else {}, club.name if club != null else "")

func set_recipe(new_recipe: Dictionary, name_for_crest: String = "") -> void:
	recipe = new_recipe
	club_name = name_for_crest
	_geometry = geometry(recipe)
	_update_name()
	queue_redraw()

func _update_name() -> void:
	accessibility_name = "" if decorative or club_name.is_empty() else tr("%s crest") % club_name
	tooltip_text = "" if decorative else club_name

func _draw() -> void:
	if _geometry.is_empty():
		_geometry = geometry(recipe)
	var scale := minf(size.x / VIEW.x, size.y / VIEW.y)
	var offset := (size - VIEW * scale) / 2.0
	draw_set_transform(offset, 0.0, Vector2(scale, scale))
	var outline: PackedVector2Array = _geometry["shape"]
	if recipe.is_empty():
		draw_colored_polygon(outline, ThemeTokens.color(&"surface.2"))
		_draw_edge(outline, ThemeTokens.color(&"line"), scale)
		draw_set_transform(Vector2.ZERO)
		return
	var hairline := 1.0 / scale
	draw_colored_polygon(outline, _colour("field"))
	for part in _geometry["division"]:
		_fill(part, _colour("band"), hairline)
	var emblem := _colour("emblem_colour")
	if recipe.has("emblem_outline"):
		var ring := _colour("emblem_outline")
		for fill in _geometry["emblem_fills"]:
			if not fill.has("colour"):
				_outline(fill["points"], ring, 5.0)
		for stroke in _geometry["emblem_strokes"]:
			var faded := ring
			faded.a *= float(stroke.get("alpha", 1.0)) ** 2
			draw_polyline(stroke["points"], faded, float(stroke["width"]) + 5.0, true)
	for fill in _geometry["emblem_fills"]:
		_fill(fill["points"], _colour(str(fill["colour"])) if fill.has("colour") else emblem, hairline)
	for stroke in _geometry["emblem_strokes"]:
		var colour := emblem
		colour.a *= float(stroke.get("alpha", 1.0))
		draw_polyline(stroke["points"], colour, float(stroke["width"]), true)
	draw_polygon(outline, _sheen(outline))
	_draw_edge(outline, _colour("edge"), scale)
	draw_set_transform(Vector2.ZERO)

## A polygon with a 1 px antialiased rim, as draw_colored_polygon draws hard edges.
func _fill(points: PackedVector2Array, colour: Color, hairline: float) -> void:
	draw_colored_polygon(points, colour)
	_outline(points, colour, hairline)

func _outline(points: PackedVector2Array, colour: Color, width: float) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, colour, width, true)

## The edge: 4 units in the drawing space, but never thinner than 1 px on screen.
func _draw_edge(outline: PackedVector2Array, colour: Color, scale: float) -> void:
	var closed := outline.duplicate()
	closed.append(outline[0])
	colour.a = 0.9
	draw_polyline(closed, colour, maxf(4.0, 1.2 / scale), true)

func _colour(key: String) -> Color:
	var value: Variant = recipe.get(key, Color.GRAY)
	return value if value is Color else Color(str(value))

## Light from the top left, shade to the bottom right, per vertex.
static func _sheen(outline: PackedVector2Array) -> PackedColorArray:
	var colours := PackedColorArray()
	for point in outline:
		var t := clampf((point.x / VIEW.x + point.y / VIEW.y) / 2.0, 0.0, 1.0)
		colours.append(Color(1, 1, 1, 0.22 * (1.0 - t / 0.5)) if t < 0.5 else Color(0, 0, 0, 0.18 * (t - 0.5) / 0.5))
	return colours

## The crest's shapes in the 120 × 140 drawing space: {"shape": the outline,
## "division": [polygons clipped to the outline], "emblem_fills": [{"points", "colour"?}],
## "emblem_strokes": [{"points", "width", "alpha"?}]}. Static so tests can check it.
static func geometry(for_recipe: Dictionary) -> Dictionary:
	var outline := shape_points(str(for_recipe.get("shape", "heater")))
	var parts: Array[PackedVector2Array] = []
	if not for_recipe.is_empty():
		for polygon in division_polygons(str(for_recipe.get("division", ""))):
			# Both are convex or simple, so the intersection has no holes.
			for clipped in Geometry2D.intersect_polygons(polygon, outline):
				parts.append(clipped)
	var emblem := emblem_shapes(str(for_recipe.get("emblem", "")), str(for_recipe.get("division", "")))
	return {"shape": outline, "division": parts, "emblem_fills": emblem["fills"], "emblem_strokes": emblem["strokes"]}

static func shape_points(shape: String) -> PackedVector2Array:
	match shape:
		"round":
			return _circle(Vector2(60, 69), 57)
		"hex":
			return PackedVector2Array([Vector2(60, 4), Vector2(112, 32), Vector2(112, 100), Vector2(60, 128), Vector2(8, 100), Vector2(8, 32)])
		"diamond":
			return PackedVector2Array([Vector2(60, 4), Vector2(114, 66), Vector2(60, 132), Vector2(6, 66)])
		"badge":
			var badge := PackedVector2Array([Vector2(14, 8), Vector2(106, 8), Vector2(112, 20), Vector2(112, 70)])
			badge.append_array(_cubic(Vector2(112, 70), Vector2(112, 104), Vector2(86, 124), Vector2(60, 134)))
			badge.append_array(_cubic(Vector2(60, 134), Vector2(34, 124), Vector2(8, 104), Vector2(8, 70)))
			badge.append(Vector2(8, 20))
			return badge
	var heater := PackedVector2Array([Vector2(8, 8), Vector2(112, 8), Vector2(112, 62)])
	heater.append_array(_cubic(Vector2(112, 62), Vector2(112, 102), Vector2(84, 124), Vector2(60, 134)))
	heater.append_array(_cubic(Vector2(60, 134), Vector2(36, 124), Vector2(8, 102), Vector2(8, 62)))
	return heater

static func division_polygons(division: String) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	match division:
		"chevron":
			out.append(PackedVector2Array([Vector2(-10, 104), Vector2(60, 60), Vector2(130, 104), Vector2(130, 150), Vector2(-10, 150)]))
		"pale":
			out.append(_rect(Rect2(60, -10, 70, 160)))
		"stripes":
			for x in range(0, 130, 28):
				out.append(_rect(Rect2(x, -10, 14, 160)))
		"bend":
			out.append(PackedVector2Array([Vector2(-10, 30), Vector2(30, -10), Vector2(130, 90), Vector2(90, 130)]))
		"chief":
			out.append(_rect(Rect2(-10, -10, 140, 52)))
		"ring":
			out.append(_circle(Vector2(60, 69), 41))
	return out

## The emblem's fills and strokes; the tower's door is cut in the colour behind it.
static func emblem_shapes(emblem: String, division: String) -> Dictionary:
	var fills: Array = []
	var strokes: Array = []
	var behind := "band" if division == "ring" else "field"
	match emblem:
		"ball":
			var ring := _circle(Vector2(60, 66), 24)
			ring.append(ring[0])
			strokes.append({"points": ring, "width": 6.0})
			for seam in [[Vector2(40, 54), Vector2(56, 58), Vector2(70, 72), Vector2(72, 90)],
					[Vector2(60, 42), Vector2(56, 58), Vector2(62, 74), Vector2(80, 80)],
					[Vector2(38, 76), Vector2(52, 70), Vector2(70, 52), Vector2(82, 56)]]:
				var points := PackedVector2Array([seam[0]])
				points.append_array(_cubic(seam[0], seam[1], seam[2], seam[3]))
				strokes.append({"points": points, "width": 5.0})
		"tower":
			fills.append({"points": PackedVector2Array([Vector2(42, 92), Vector2(42, 56), Vector2(48, 56), Vector2(48, 48),
				Vector2(54, 48), Vector2(54, 56), Vector2(57, 56), Vector2(57, 48), Vector2(63, 48), Vector2(63, 56),
				Vector2(66, 56), Vector2(66, 48), Vector2(72, 48), Vector2(72, 56), Vector2(78, 56), Vector2(78, 92)])})
			var door := PackedVector2Array([Vector2(55, 92), Vector2(55, 77)])
			for i in range(CURVE_STEPS + 1):
				var angle := PI + PI * i / CURVE_STEPS
				door.append(Vector2(60, 77) + Vector2(cos(angle), sin(angle)) * 5.0)
			door.append(Vector2(65, 92))
			fills.append({"points": door, "colour": behind})
		"star":
			fills.append({"points": _star(Vector2(60, 66), 26.0, 11.0, 5)})
		"wave":
			for row in [[70.0, 1.0], [88.0, 0.6]]:
				var y: float = row[0]
				var points := PackedVector2Array([Vector2(30, y)])
				points.append_array(_cubic(Vector2(30, y), Vector2(42, y - 12), Vector2(50, y - 12), Vector2(60, y)))
				points.append_array(_cubic(Vector2(60, y), Vector2(70, y + 12), Vector2(78, y + 12), Vector2(90, y)))
				strokes.append({"points": points, "width": 8.0, "alpha": row[1]})
		"peak":
			fills.append({"points": PackedVector2Array([Vector2(28, 92), Vector2(52, 52), Vector2(62, 66), Vector2(72, 50), Vector2(94, 92)])})
		"bolt":
			fills.append({"points": PackedVector2Array([Vector2(66, 38), Vector2(44, 72), Vector2(58, 72), Vector2(52, 98),
				Vector2(78, 60), Vector2(63, 60)])})
		"sun":
			fills.append({"points": _circle(Vector2(60, 68), 12)})
			for i in range(8):
				var direction := Vector2.from_angle(TAU * i / 8.0)
				strokes.append({"points": PackedVector2Array([Vector2(60, 68) + direction * 17.0, Vector2(60, 68) + direction * 27.0]), "width": 5.0})
		"crown":
			fills.append({"points": PackedVector2Array([Vector2(36, 88), Vector2(36, 54), Vector2(48, 68), Vector2(60, 46),
				Vector2(72, 68), Vector2(84, 54), Vector2(84, 88)])})
	return {"fills": fills, "strokes": strokes}

## The cubic Bézier from p0 to p3, without p0.
static func _cubic(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(1, CURVE_STEPS + 1):
		points.append(p0.bezier_interpolate(p1, p2, p3, float(i) / CURVE_STEPS))
	return points

static func _circle(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(CIRCLE_STEPS):
		points.append(centre + Vector2.from_angle(TAU * i / CIRCLE_STEPS - PI / 2.0) * radius)
	return points

static func _rect(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])

static func _star(centre: Vector2, outer: float, inner: float, points_count: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(points_count * 2):
		var radius := outer if i % 2 == 0 else inner
		points.append(centre + Vector2.from_angle(PI * i / points_count - PI / 2.0) * radius)
	return points
