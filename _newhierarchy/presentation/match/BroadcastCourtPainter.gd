class_name BroadcastCourtPainter
extends RefCounted

## Draws a TimelineCourt2D's state from the broadcast camera (U12, docs/ui-design.md §6.11 "The
## broadcast court"; BroadcastCamera): the floor, the free zone and the lines in perspective,
## the net standing at the rule height with its posts and antennae, each player as a floor mark
## (a soft shadow), a column in the team's colour and a numbered disc at head height, blockers
## in the air at their jump height, and the ball with its shadow and its flight. Everything is
## drawn far to near, so a nearer player covers a farther one and the net stands between the
## halves. It only draws what the court view holds (AGENTS.md rule 4).

## Height of the numbered disc above a player's feet, in metres (about head height).
const DISC_HEIGHT := 1.6
const DISC_RADIUS := 0.31
const COLUMN_WIDTH := 0.3
const SHADOW_RADIUS := 0.38
## The ball is drawn larger than life (0.21 m) so it reads at broadcast distance.
const BALL_DRAWN_RADIUS := 0.17
## The free zone drawn past the end lines and sidelines, in metres.
const FREE_END := 5.0
const FREE_SIDE := 3.5
## How far past the sidelines the net's posts stand, and how far the antennae rise over the tape.
const POST_OUT := 1.0
const ANTENNA_RISE := 0.8
## A block jump, as drawn: blockers within this distance of the net rise and fall over this
## many seconds either side of the block, their discs reaching the block's contact less this.
const BLOCK_ZONE := 1.3
const BLOCK_AIR := 0.45
const HANDS_ABOVE_DISC := 0.4

const ARENA_COLOUR := Color("#0A1120")
const SHADOW_COLOUR := Color(0, 0, 0, 0.3)
const NET_TAPE_COLOUR := Color("#F7F7F2")
const NET_MESH_COLOUR := Color(0.94, 0.94, 0.92, 0.28)
const NET_FILL_COLOUR := Color(0.04, 0.06, 0.09, 0.3)
const POST_COLOUR := Color("#2A3340")
const ANTENNA_RED := Color("#E5534B")
const BALL_EDGE := Color("#C78A00")
const LABEL_OUTLINE := Color("#060A12")

## Paints `view` (the court control) on itself, from its `state`, `flight`, `court` and the
## broadcast fields it holds (`net_height`, `numbers`, `block`).
static func paint(view: TimelineCourt2D) -> void:
	var camera := BroadcastCamera.for_court(view.court)
	camera.fit(Rect2(Vector2.ZERO, view.size).grow(-maxf(view.size.y * 0.04, 6.0)), [], view.court)
	view.draw_rect(Rect2(Vector2.ZERO, view.size), ARENA_COLOUR)
	_draw_floor(view, camera)
	var players: Dictionary = view.state.get("players", {})
	var event: TimelineEvent = view.state.get("event")
	var actor := event.actor if event != null else ""
	var lifted := {}
	for key in players:
		lifted[key] = lifted_position(players[key], view.block, float(view.state.get("time", 0.0)))
	# Floor marks first: they are on the floor, under everything standing on it.
	for key in players:
		var feet: Vector3 = players[key]["position"]
		_floor_ellipse(view, camera, Vector3(feet.x, 0.0, feet.z), SHADOW_RADIUS * 1.2, SHADOW_COLOUR, true)
		if str(key) == actor:
			_floor_ellipse(view, camera, Vector3(feet.x, 0.0, feet.z), SHADOW_RADIUS * 2.0, TimelineCourt2D.RING_COLOUR, false, 2.5)
			_floor_ellipse(view, camera, Vector3(feet.x, 0.0, feet.z), SHADOW_RADIUS * 2.8, Color(TimelineCourt2D.RING_COLOUR, 0.45), false, 1.5)
	var ball: Variant = view.state.get("ball")
	if ball is Vector3:
		_floor_ellipse(view, camera, Vector3((ball as Vector3).x, 0.0, (ball as Vector3).z), 0.16, Color(0, 0, 0, 0.4), true)
	_draw_landing(view, camera)
	# Then everything that stands up, far to near.
	var items: Array = []
	for key in players:
		var feet: Vector3 = players[key]["position"]
		items.append({"depth": camera.depth(Vector3(feet.x, 0.0, feet.z)), "kind": "player", "key": str(key)})
	items.append({"depth": camera.depth(Vector3.ZERO), "kind": "net"})
	items.append({"depth": camera.depth(Vector3.ZERO) - 0.001, "kind": "track"})
	if ball is Vector3:
		items.append({"depth": camera.depth(ball as Vector3), "kind": "ball"})
	items.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["depth"]) > float(q["depth"]))
	for item in items:
		match str(item["kind"]):
			"player":
				var key := str(item["key"])
				_draw_player(view, camera, key, players[key], lifted[key], key == actor)
			"net":
				_draw_net(view, camera)
			"track":
				_draw_track(view, camera)
			"ball":
				_draw_ball(view, camera, ball)

## Where a player is drawn: their recorded position, lifted into a block jump while a block at
## the net is in the air near `t` (`block`: {"time", "team", "height"} from the timeline's block
## event, or empty). The record keeps blockers' feet on the floor; the jump is the drawing's.
static func lifted_position(player: Dictionary, block: Dictionary, t: float) -> Vector3:
	var at: Vector3 = player["position"]
	if block.is_empty() or str(player.get("team", "")) != str(block.get("team", "")) or absf(at.x) > BLOCK_ZONE:
		return at
	var from_peak := (t - float(block["time"])) / BLOCK_AIR
	if absf(from_peak) >= 1.0:
		return at
	var peak := maxf(float(block.get("height", 0.0)) - HANDS_ABOVE_DISC - DISC_HEIGHT, 0.0)
	return Vector3(at.x, maxf(at.y, clampf(peak, 0.3, 1.1) * (1.0 - from_peak * from_peak)), at.z)

static func _draw_floor(view: TimelineCourt2D, camera: BroadcastCamera) -> void:
	var court := view.court
	var hl := court.half_length
	var hw := court.half_width
	view.draw_colored_polygon(_floor_quad(camera, hl + FREE_END, hw + FREE_SIDE), TimelineCourt2D.FLOOR_COLOUR)
	# The court, with a soft pool of light at its centre.
	var corners := _floor_quad(camera, hl, hw)
	var middle := camera.to_screen(Vector3.ZERO)
	var lit := TimelineCourt2D.COURT_COLOUR.lightened(0.12)
	var edge := TimelineCourt2D.COURT_COLOUR.darkened(0.12)
	for i in range(4):
		view.draw_polygon(PackedVector2Array([middle, corners[i], corners[(i + 1) % 4]]), PackedColorArray([lit, edge, edge]))
	var lines: Array = [[Vector3(-hl, 0, -hw), Vector3(hl, 0, -hw)], [Vector3(-hl, 0, hw), Vector3(hl, 0, hw)],
		[Vector3(-hl, 0, -hw), Vector3(-hl, 0, hw)], [Vector3(hl, 0, -hw), Vector3(hl, 0, hw)], [Vector3(0, 0, -hw), Vector3(0, 0, hw)]]
	for x in [-court.attack_line, court.attack_line]:
		lines.append([Vector3(x, 0, -hw), Vector3(x, 0, hw)])
	for segment in lines:
		var a: Vector3 = segment[0]
		var b: Vector3 = segment[1]
		var width := maxf(0.06 * camera.pixels_per_metre((a + b) * 0.5), 1.5)
		view.draw_line(camera.to_screen(a), camera.to_screen(b), TimelineCourt2D.LINE_COLOUR, width, true)

static func _floor_quad(camera: BroadcastCamera, x: float, z: float) -> PackedVector2Array:
	return PackedVector2Array([camera.to_screen(Vector3(-x, 0, -z)), camera.to_screen(Vector3(-x, 0, z)),
		camera.to_screen(Vector3(x, 0, z)), camera.to_screen(Vector3(x, 0, -z))])

## A circle of `radius` metres on the floor around `centre`, in perspective.
static func _floor_ellipse(view: TimelineCourt2D, camera: BroadcastCamera, centre: Vector3, radius: float, colour: Color,
		filled: bool, width: float = 1.0) -> void:
	var points := PackedVector2Array()
	for i in range(24):
		var angle := TAU * i / 24.0
		points.append(camera.to_screen(centre + Vector3(cos(angle), 0.0, sin(angle)) * radius))
	if filled:
		view.draw_colored_polygon(points, colour)
	else:
		points.append(points[0])
		view.draw_polyline(points, colour, width, true)

static func _draw_player(view: TimelineCourt2D, camera: BroadcastCamera, key: String, player: Dictionary, at: Vector3, is_actor: bool) -> void:
	var slot := str(player.get("team", ""))
	var colour := TimelineCourt2D.team_colour(slot)
	var floor_point := camera.to_screen(Vector3(at.x, 0.0, at.z))
	var feet := camera.to_screen(at)
	var head := camera.to_screen(at + Vector3(0.0, DISC_HEIGHT, 0.0))
	var scale := camera.pixels_per_metre(at)
	if at.y > 0.05:
		# In the air: a faint line down to the floor mark, so the jump reads as height.
		view.draw_line(floor_point, feet, Color(colour, 0.35), maxf(scale * 0.04, 1.0))
	view.draw_line(feet, head, Color(colour, 0.55), maxf(scale * COLUMN_WIDTH, 2.0))
	var radius := maxf(scale * DISC_RADIUS, 5.0)
	var is_libero := view.libero_keys.has(key)
	var ring := TimelineCourt2D.LIBERO_COLOUR if is_libero else Color.WHITE
	if is_libero:
		# A libero's disc is a square (shape, not only colour; principle 5).
		var square := Rect2(head - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
		view.draw_rect(square, colour)
		view.draw_rect(square, ring, false, maxf(radius * 0.18, 1.5))
	else:
		view.draw_circle(head, radius, colour)
		view.draw_arc(head, radius, 0.0, TAU, 28, ring, maxf(radius * 0.14, 1.5), true)
	var font := view.get_theme_default_font()
	var number := str(view.numbers.get(key, ""))
	if number != "":
		var size := int(maxf(radius * 1.1, 8.0))
		var width := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var ink := Color.BLACK if colour.get_luminance() > 0.5 else Color.WHITE
		view.draw_string(font, head + Vector2(-width / 2.0, size * 0.36), number, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	if is_actor or view.show_all_names:
		var label := TimelineCourt2D._short(str(player.get("name", key)))
		var size := int(clampf(radius * 0.9, 11.0, 16.0))
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var spot := head + Vector2(-width / 2.0, -radius - size * 0.5)
		view.draw_string_outline(font, spot, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, LABEL_OUTLINE)
		view.draw_string(font, spot, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, TimelineCourt2D.LABEL_COLOUR)

## The net across x = 0: posts outside the sidelines, the mesh a metre deep under the tape at the
## rule height (the save's gender, RulesProfile.net_height), and the antennae over the sidelines.
static func _draw_net(view: TimelineCourt2D, camera: BroadcastCamera) -> void:
	var top := view.net_height
	var bottom := maxf(top - 1.0, 0.0)
	var post := view.court.half_width + POST_OUT
	for z in [-post, post]:
		var foot := camera.to_screen(Vector3(0, 0, z))
		view.draw_line(foot, camera.to_screen(Vector3(0, top + 0.15, z)), POST_COLOUR, maxf(camera.pixels_per_metre(Vector3(0, 0, z)) * 0.14, 3.0))
	var band := PackedVector2Array([camera.to_screen(Vector3(0, top, -post)), camera.to_screen(Vector3(0, top, post)),
		camera.to_screen(Vector3(0, bottom, post)), camera.to_screen(Vector3(0, bottom, -post))])
	view.draw_colored_polygon(band, NET_FILL_COLOUR)
	# The diamond mesh, the game's signature texture (decision 97).
	var step := 0.25
	var depth := top - bottom
	var z := -post - depth
	while z < post + depth:
		for direction in [1.0, -1.0]:
			var a := Vector3(0, top, z)
			var b := Vector3(0, bottom, z + direction * depth)
			var clipped := _clip_to_net(a, b, post)
			if not clipped.is_empty():
				view.draw_line(camera.to_screen(clipped[0]), camera.to_screen(clipped[1]), NET_MESH_COLOUR, 1.0, true)
		z += step
	var scale := camera.pixels_per_metre(Vector3.ZERO)
	view.draw_line(band[0], band[1], NET_TAPE_COLOUR, maxf(scale * 0.07, 3.0), true)
	view.draw_line(band[3], band[2], Color(NET_TAPE_COLOUR, 0.8), maxf(scale * 0.03, 1.5), true)
	for side in [-1.0, 1.0]:
		var antenna_z: float = side * view.court.half_width
		var rise := bottom
		var stripe := 0.1
		var red := true
		while rise < top + ANTENNA_RISE - 0.001:
			var next := minf(rise + stripe, top + ANTENNA_RISE)
			view.draw_line(camera.to_screen(Vector3(0, rise, antenna_z)), camera.to_screen(Vector3(0, next, antenna_z)),
				ANTENNA_RED if red else Color.WHITE, maxf(scale * 0.05, 2.0))
			red = not red
			rise = next

## The part of the mesh line from `a` (on the tape) to `b` (on the bottom) inside the posts.
static func _clip_to_net(a: Vector3, b: Vector3, post: float) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var dz := b.z - a.z
	if absf(dz) < 0.0001:
		return [a, b] if absf(a.z) <= post else []
	for bound in [-post, post]:
		var t: float = (bound - a.z) / dz
		var entering: bool = (dz > 0.0) == (bound < 0.0)
		if entering:
			t0 = maxf(t0, t)
		else:
			t1 = minf(t1, t)
	if t0 >= t1:
		return []
	return [a.lerp(b, t0), a.lerp(b, t1)]

static func _draw_track(view: TimelineCourt2D, camera: BroadcastCamera) -> void:
	var flight := view.flight
	if flight == null or flight.ball.is_empty():
		return
	var duration := float(flight.ball.get("duration", 0.0))
	if duration <= 0.0:
		return
	var steps := 30
	for i in range(0, steps, 2):
		var a := camera.to_screen(flight.ball_position_after(duration * i / steps))
		var b := camera.to_screen(flight.ball_position_after(duration * (i + 1) / steps))
		view.draw_line(a, b, TimelineCourt2D.TRACK_COLOUR, 2.0, true)

## Where the flight in the air comes down: rings on the floor.
static func _draw_landing(view: TimelineCourt2D, camera: BroadcastCamera) -> void:
	var flight := view.flight
	if flight == null or flight.ball.is_empty() or float(flight.ball.get("duration", 0.0)) <= 0.0:
		return
	var end := flight.ball_position_after(float(flight.ball["duration"]))
	if end.y > 0.6:
		return
	var spot := Vector3(end.x, 0.0, end.z)
	for ring in [[0.45, 0.9, 2.5], [0.85, 0.5, 1.5], [1.3, 0.25, 1.5]]:
		_floor_ellipse(view, camera, spot, ring[0], Color(1, 1, 1, ring[1]), false, ring[2])

static func _draw_ball(view: TimelineCourt2D, camera: BroadcastCamera, at: Vector3) -> void:
	var centre := camera.to_screen(at)
	var radius := maxf(camera.pixels_per_metre(at) * BALL_DRAWN_RADIUS, 4.0)
	view.draw_circle(centre, radius, TimelineCourt2D.BALL_COLOUR)
	view.draw_arc(centre, radius, 0.0, TAU, 20, BALL_EDGE, maxf(radius * 0.2, 1.2), true)
