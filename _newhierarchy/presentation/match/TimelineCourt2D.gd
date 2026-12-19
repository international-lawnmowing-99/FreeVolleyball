class_name TimelineCourt2D
extends Control

## A top-down 2D court that draws one instant of a match (R2): the court and net, every
## player (team colour, liberos in yellow, a tick for facing, the actor of the current
## event ringed), the ball over its ground position with its height, and the ground track of the flight
## it is on. It draws only what MatchPlaybackController.state_at() gives it (AGENTS.md
## rule 4), so it can be driven by any clock: the 2D player, a seek, a test.
##
## Unlike the old debug minimap, the court keeps its real proportions (18 m by 9 m), with
## the net drawn vertically: world +X to the right, world +Z down the screen (the view from
## above, Y towards the viewer).
##
## U12: with `broadcast` on (the live screen's default), the same state is drawn from the
## broadcast camera behind one end line instead (BroadcastCourtPainter, BroadcastCamera). The
## top-down view stays for the replay tools and the debug harness.

const COURT_LENGTH := CourtGeometry.HALF_LENGTH * 2.0
const COURT_WIDTH := CourtGeometry.HALF_WIDTH * 2.0
## Free zone drawn around the court, in metres (end lines, sidelines).
const END_MARGIN := 4.0
const SIDE_MARGIN := 3.0
const VIEW_LENGTH := COURT_LENGTH + 2.0 * END_MARGIN
const VIEW_WIDTH := COURT_WIDTH + 2.0 * SIDE_MARGIN
const PLAYER_RADIUS := 0.38
const BALL_RADIUS := 0.21

const FLOOR_COLOUR := Color(0.13, 0.33, 0.5)
const COURT_COLOUR := Color(0.85, 0.48, 0.22)
## UI colours from the theme's tokens (U1): the court's lines and the net, the names and the
## actor's ring. The floor, the court, the teams, the libero and the ball keep their own
## colours until U7's team colours.
static var LINE_COLOUR := ThemeTokens.color(&"text.primary")
static var NET_COLOUR := ThemeTokens.color(&"surface.0")
static var LABEL_COLOUR := ThemeTokens.color(&"text.primary")
static var RING_COLOUR := ThemeTokens.color(&"focus")
const TEAM_COLOURS := {"a": Color(0.13, 0.62, 0.95), "b": Color(0.92, 0.3, 0.27)}

## U7: the two sides' colours in the match on screen ({"a": Color, "b": Color}), from their
## clubs (ClubTokens.match_colours, so close colours are already told apart). The match view
## sets it when it shows a match and clears it when it goes; empty: TEAM_COLOURS.
static var match_colours: Dictionary = {}

## A team's colour by its slot ("a", "b"): the one source for every match graphic (the court,
## the scorebug, the match log), so a team keeps its colour whichever end it plays from.
static func team_colour(slot: String, fallback: Color = Color.GRAY) -> Color:
	return match_colours.get(slot, TEAM_COLOURS.get(slot, fallback))
const LIBERO_COLOUR := Color(0.98, 0.86, 0.2)
const BALL_COLOUR := Color(1.0, 0.95, 0.55)
const TRACK_COLOUR := Color(1.0, 1.0, 1.0, 0.55)

## The court the match is played on (F8.1, from the timeline). The view is always sized
## for the standard court, so a smaller court is drawn smaller at the same scale.
var court: CourtGeometry = CourtGeometry.standard()
## The state being drawn (MatchPlaybackController.state_at()).
var state: Dictionary = {}
## The event whose ball is in flight, if any, to draw its ground track and landing spot.
var flight: TimelineEvent = null
## {"a": name, "b": name}.
var team_names: Dictionary = {}
## Athlete keys of the liberos (from the timeline's lineup events).
var libero_keys: Dictionary = {}
var show_names: bool = true
## U12: draw from the broadcast camera (BroadcastCourtPainter) rather than from above.
var broadcast: bool = false
## U12, broadcast only: the net's height for the match (RulesProfile.net_height, by gender),
## each athlete key's number on their disc, the block in the air ({"time", "team", "height"}
## or empty) and whether every player is named (otherwise only the one on the ball).
var net_height: float = RulesProfile.DEFAULT_NET_HEIGHT
var numbers: Dictionary = {}
var block: Dictionary = {}
var show_all_names: bool = false

func _ready() -> void:
	clip_contents = true
	if custom_minimum_size == Vector2.ZERO:
		# A minimum only (it expands): low enough for the hub's live tab in a 720 px window (U0).
		custom_minimum_size = Vector2(520, 260)

func show_state(new_state: Dictionary, flight_event: TimelineEvent = null) -> void:
	state = new_state
	flight = flight_event
	queue_redraw()

## Metres to pixels for a canvas of `canvas_size` (the whole view fits, aspect kept).
static func pixels_per_metre(canvas_size: Vector2) -> float:
	return minf(canvas_size.x / VIEW_LENGTH, canvas_size.y / VIEW_WIDTH)

## Where a world position lands on a canvas of `canvas_size`: the net's centre in the
## middle, +X to the right, +Z down. Height (Y) is ignored.
static func world_to_canvas(world: Vector3, canvas_size: Vector2) -> Vector2:
	var scale := pixels_per_metre(canvas_size)
	return canvas_size * 0.5 + Vector2(world.x, world.z) * scale

## Which end each team is on, from where its players stand: {"a": -1.0 or +1.0, …}.
static func sides_of(players: Dictionary) -> Dictionary:
	var sums := {}
	for key in players:
		var player: Dictionary = players[key]
		var slot := str(player.get("team", ""))
		sums[slot] = float(sums.get(slot, 0.0)) + (player["position"] as Vector3).x
	var sides := {}
	for slot in sums:
		sides[slot] = -1.0 if float(sums[slot]) < 0.0 else 1.0
	return sides

func _draw() -> void:
	if broadcast:
		BroadcastCourtPainter.paint(self)
		return
	var scale := pixels_per_metre(size)
	draw_rect(Rect2(Vector2.ZERO, size), FLOOR_COLOUR.darkened(0.35))
	var view_origin := _to_canvas(Vector3(-VIEW_LENGTH / 2.0, 0.0, -VIEW_WIDTH / 2.0))
	draw_rect(Rect2(view_origin, Vector2(VIEW_LENGTH, VIEW_WIDTH) * scale), FLOOR_COLOUR)
	_draw_court(scale)
	var players: Dictionary = state.get("players", {})
	_draw_team_names(players, scale)
	_draw_track(scale)
	var event: TimelineEvent = state.get("event")
	var actor := event.actor if event != null else ""
	var keys := players.keys()
	keys.sort()
	for key in keys:
		_draw_player(str(key), players[key], scale, str(key) == actor)
	_draw_ball(scale)

func _draw_court(scale: float) -> void:
	var lines := court_lines(court)
	var court_rect: Rect2 = lines["court"]
	var corner := _to_canvas(Vector3(court_rect.position.x, 0.0, court_rect.position.y))
	var court_area := Rect2(corner, court_rect.size * scale)
	draw_rect(court_area, COURT_COLOUR)
	var width := maxf(scale * 0.05, 1.0)
	draw_rect(court_area, LINE_COLOUR, false, width)
	for x in lines["attack_lines"]:
		draw_line(_to_canvas(Vector3(x, 0.0, -court.half_width)), _to_canvas(Vector3(x, 0.0, court.half_width)),
			LINE_COLOUR, width)
	# The net runs past the sidelines to its posts; antennae stand on the sidelines.
	var post := court.half_width + 1.0
	draw_line(_to_canvas(Vector3(0.0, 0.0, -post)), _to_canvas(Vector3(0.0, 0.0, post)), NET_COLOUR, maxf(scale * 0.12, 2.0))
	for z in lines["antennae"]:
		draw_circle(_to_canvas(Vector3(0.0, 0.0, z)), maxf(scale * 0.1, 2.0), Color(0.95, 0.2, 0.2))

## The lines to draw for `court`, in world metres on the floor (x along the court, the
## Rect2's y across it): {"court": Rect2, "attack_lines": [x, x], "antennae": [z, z]}.
static func court_lines(for_court: CourtGeometry) -> Dictionary:
	return {
		"court": Rect2(-for_court.half_length, -for_court.half_width, for_court.half_length * 2.0, for_court.half_width * 2.0),
		"attack_lines": [-for_court.attack_line, for_court.attack_line],
		"antennae": [-for_court.half_width, for_court.half_width],
	}

func _draw_team_names(players: Dictionary, scale: float) -> void:
	var font := get_theme_default_font()
	var font_size := int(clampf(scale * 0.55, 10.0, 22.0))
	for slot in sides_of(players):
		var side: float = sides_of(players)[slot]
		var text := str(team_names.get(slot, slot))
		var anchor := _to_canvas(Vector3(side * (COURT_LENGTH / 2.0 + END_MARGIN / 2.0), 0.0, -COURT_WIDTH / 2.0 - SIDE_MARGIN / 2.0))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, anchor + Vector2(-width / 2.0, font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, ClubTokens.glow(team_colour(slot, Color.WHITE)))

func _draw_player(key: String, player: Dictionary, scale: float, is_actor: bool) -> void:
	var slot := str(player.get("team", ""))
	var colour := team_colour(slot)
	var centre := _to_canvas(player["position"])
	var radius := PLAYER_RADIUS * scale
	if libero_keys.has(key):
		# U1: a libero is a square, not only another colour (docs/ui-design.md principle 5).
		var half := radius * 0.9
		var square := Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(square, LIBERO_COLOUR)
		draw_rect(square.grow(-half * 0.4), colour)
		draw_rect(square, colour.darkened(0.5), false, maxf(scale * 0.04, 1.0))
	else:
		draw_circle(centre, radius, colour)
		draw_arc(centre, radius, 0.0, TAU, 24, colour.darkened(0.5), maxf(scale * 0.04, 1.0))
	if is_actor:
		draw_arc(centre, radius * 1.45, 0.0, TAU, 32, RING_COLOUR, maxf(scale * 0.07, 1.5))
	# Facing: yaw 0 is +X, positive towards +Z (atan2(z, x)), which is down the screen.
	var facing := float(player.get("facing", 0.0))
	draw_line(centre, centre + Vector2(cos(facing), sin(facing)) * radius * 1.3, Color.WHITE, maxf(scale * 0.05, 1.0))
	if show_names:
		var font := get_theme_default_font()
		var font_size := int(clampf(scale * 0.38, 8.0, 15.0))
		var text := _short(str(player.get("name", key)))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, centre + Vector2(-width / 2.0, radius + font_size), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, LABEL_COLOUR)

func _draw_track(scale: float) -> void:
	if flight == null or flight.ball.is_empty():
		return
	var duration := float(flight.ball.get("duration", 0.0))
	if duration <= 0.0:
		return
	var points := PackedVector2Array()
	var steps := 24
	for i in range(steps + 1):
		points.append(_to_canvas(flight.ball_position_after(duration * i / steps)))
	for i in range(0, steps, 2):
		draw_line(points[i], points[i + 1], TRACK_COLOUR, maxf(scale * 0.04, 1.0))
	var end := points[points.size() - 1]
	var arm := scale * 0.25
	draw_line(end + Vector2(-arm, -arm), end + Vector2(arm, arm), TRACK_COLOUR, maxf(scale * 0.05, 1.0))
	draw_line(end + Vector2(-arm, arm), end + Vector2(arm, -arm), TRACK_COLOUR, maxf(scale * 0.05, 1.0))

func _draw_ball(scale: float) -> void:
	var ball: Variant = state.get("ball")
	if not ball is Vector3:
		return
	var at: Vector3 = ball
	# Drawn over its ground position, so it lines up with the players and the track (R2b);
	# the height shows as size (up to 2.2 times at 6 m) and in the label, and a faint
	# ring at the floor-level size keeps the ground spot readable when the ball is high.
	var centre := _to_canvas(at)
	var lift := clampf(at.y / 6.0, 0.0, 1.0)
	var radius := BALL_RADIUS * scale * (1.0 + 1.2 * lift)
	draw_circle(centre, radius, BALL_COLOUR)
	draw_arc(centre, BALL_RADIUS * scale, 0.0, TAU, 16, Color(0, 0, 0, 0.45), maxf(scale * 0.02, 1.0))
	draw_arc(centre, radius, 0.0, TAU, 20, Color(0.3, 0.25, 0.1), maxf(scale * 0.03, 1.0))
	var font := get_theme_default_font()
	var font_size := int(clampf(scale * 0.33, 8.0, 13.0))
	draw_string(font, centre + Vector2(radius + 2.0, -radius), "%.1f m" % at.y, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, BALL_COLOUR)

func _to_canvas(world: Vector3) -> Vector2:
	return world_to_canvas(world, size)

## "Ana Silva" → "A. Silva"; a debug prefix stays in front: "[10] Ana Silva" → "10 A. Silva".
static func _short(full_name: String) -> String:
	var prefix := ""
	var name := full_name.strip_edges()
	if name.begins_with("[") and name.find("]") > 0:
		prefix = name.substr(1, name.find("]") - 1) + " "
		name = name.substr(name.find("]") + 1).strip_edges()
	var parts := name.split(" ", false)
	if parts.size() < 2:
		return prefix + name
	return "%s%s. %s" % [prefix, parts[0].left(1), parts[parts.size() - 1]]
