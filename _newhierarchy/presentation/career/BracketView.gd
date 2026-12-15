class_name BracketView
extends Control

## A drawn knockout bracket (G6.1): a column per round, a box per tie with both teams (the
## winner bright, the chosen nation's teams in colour) and its games' scores, and a line from
## each winner to their next tie. Ties are placed level with the ties that fed them, so a
## bracket in any order (or with byes) still reads. It only draws what it is given.
##
## `rounds`: Array of rounds, each an Array of ties {"home", "away", "games": [String],
## "winner": "" until decided}; `round_names` one per round; `third_place` a tie or {}.

const BOX_WIDTH := 230.0
const ROW_HEIGHT := 22.0
const BOX_GAP := 14.0
const COLUMN_GAP := 44.0
const HEADER := 26.0
const PADDING := 8.0
const FONT_SIZE := 13
## Colours from the theme's tokens (U1, docs/ui-design.md §7.2):
## the browsed nation's teams in `info`; a decided tie's winner stays bright and the loser dims.
static var BACKGROUND := ThemeTokens.color(&"surface.1")
static var BORDER := ThemeTokens.color(&"line")
static var TEXT := ThemeTokens.color(&"text.primary")
static var DIM := ThemeTokens.color(&"text.secondary")
static var WINNER := ThemeTokens.color(&"text.primary")
static var OWN := ThemeTokens.color(&"info")
static var LINE := ThemeTokens.color(&"text.disabled")

var rounds: Array = []
var round_names: Array = []
var third_place: Dictionary = {}
## Team id -> shown name (plain text).
var team_name: Callable = func(team: String) -> String: return team
## Team ids drawn in OWN (the browsed nation's teams).
var highlight: Dictionary = {}
## Each tie's box centre, [round][tie] -> Vector2, worked out by layout().
var centres: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Sets the bracket and works out where everything goes.
func show_bracket(bracket_rounds: Array, names: Array, bronze: Dictionary = {}) -> void:
	rounds = bracket_rounds
	round_names = names
	third_place = bronze
	layout()
	queue_redraw()

func _box_height() -> float:
	return ROW_HEIGHT * 2.0

## Column x and each tie's centre: the first round evenly spaced; a later tie level with the
## mean of the ties its teams came from (evenly spaced where none did, as after a bye).
func layout() -> void:
	centres = []
	var step := _box_height() + BOX_GAP
	for index in range(rounds.size()):
		var column: Array = rounds[index]
		var placed: Array = []
		for tie_index in range(column.size()):
			var tie: Dictionary = column[tie_index]
			var fed: Array = []
			if index > 0:
				for feeder_index in range((rounds[index - 1] as Array).size()):
					var feeder: Dictionary = rounds[index - 1][feeder_index]
					var winner := str(feeder.get("winner", ""))
					if winner != "" and (winner == str(tie["home"]) or winner == str(tie["away"])):
						fed.append((centres[index - 1][feeder_index] as Vector2).y)
			var y := HEADER + step * (tie_index + 0.5)
			if not fed.is_empty():
				y = fed.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / fed.size()
			placed.append(Vector2(PADDING + index * (BOX_WIDTH + COLUMN_GAP) + BOX_WIDTH * 0.5, y))
		# Keep a column's boxes apart, in order, where feeders put two close together.
		for tie_index in range(1, placed.size()):
			if (placed[tie_index] as Vector2).y < (placed[tie_index - 1] as Vector2).y + step:
				placed[tie_index] = Vector2((placed[tie_index] as Vector2).x, (placed[tie_index - 1] as Vector2).y + step)
		centres.append(placed)
	var bottom := HEADER
	for column in centres:
		for centre in column:
			bottom = maxf(bottom, (centre as Vector2).y + _box_height() * 0.5)
	if not third_place.is_empty():
		bottom += HEADER + _box_height() + BOX_GAP
	custom_minimum_size = Vector2(PADDING * 2.0 + rounds.size() * (BOX_WIDTH + COLUMN_GAP), bottom + PADDING)

func _draw() -> void:
	var font := get_theme_default_font()
	for index in range(rounds.size()):
		var x := PADDING + index * (BOX_WIDTH + COLUMN_GAP)
		var title := str(round_names[index]) if index < round_names.size() else "Round %d" % (index + 1)
		draw_string(font, Vector2(x, HEADER - 8.0), title, HORIZONTAL_ALIGNMENT_LEFT, BOX_WIDTH, FONT_SIZE, DIM)
		for tie_index in range((rounds[index] as Array).size()):
			var centre: Vector2 = centres[index][tie_index]
			_draw_tie(font, rounds[index][tie_index], centre)
			if index + 1 < rounds.size():
				_draw_link(rounds[index][tie_index], centre, index + 1)
	if not third_place.is_empty() and not centres.is_empty():
		var last: Array = centres.back()
		var x := PADDING + (rounds.size() - 1) * (BOX_WIDTH + COLUMN_GAP) + BOX_WIDTH * 0.5
		var y: float = ((last[0] as Vector2).y if not last.is_empty() else HEADER) + _box_height() + HEADER + BOX_GAP
		draw_string(font, Vector2(x - BOX_WIDTH * 0.5, y - _box_height() * 0.5 - 8.0), "Third place",
			HORIZONTAL_ALIGNMENT_LEFT, BOX_WIDTH, FONT_SIZE, DIM)
		_draw_tie(font, third_place, Vector2(x, y))

func _draw_tie(font: Font, tie: Dictionary, centre: Vector2) -> void:
	var box := Rect2(centre.x - BOX_WIDTH * 0.5, centre.y - _box_height() * 0.5, BOX_WIDTH, _box_height())
	var winner := str(tie.get("winner", ""))
	var games: Array = tie.get("games", [])
	var score_width := 72.0
	draw_rect(box, BACKGROUND)
	draw_rect(box, BORDER, false, 1.0)
	# The names in two rows; the games' scores (a series' each game) in a column of their own.
	draw_line(Vector2(box.position.x, centre.y), Vector2(box.end.x - score_width, centre.y), BORDER, 1.0)
	draw_line(Vector2(box.end.x - score_width, box.position.y), Vector2(box.end.x - score_width, box.end.y), BORDER, 1.0)
	for row in range(2):
		var team := str(tie["home"] if row == 0 else tie["away"])
		var baseline := box.position.y + ROW_HEIGHT * row + ROW_HEIGHT * 0.5 + FONT_SIZE * 0.35
		var colour := WINNER if team == winner else (TEXT if winner == "" else DIM)
		if highlight.has(team):
			colour = OWN if team != winner else WINNER
		draw_string(font, Vector2(box.position.x + 6.0, baseline), str(team_name.call(team)), HORIZONTAL_ALIGNMENT_LEFT,
			BOX_WIDTH - score_width - 10.0, FONT_SIZE, colour)
		if row == 0 and not games.is_empty():
			draw_string(font, Vector2(box.end.x - score_width + 4.0, centre.y + FONT_SIZE * 0.35), ", ".join(games),
				HORIZONTAL_ALIGNMENT_CENTER, score_width - 8.0, FONT_SIZE - 1, TEXT)

## A line from a decided tie to the next-round tie its winner plays in.
func _draw_link(tie: Dictionary, from: Vector2, next_round: int) -> void:
	var winner := str(tie.get("winner", ""))
	if winner == "":
		return
	for tie_index in range((rounds[next_round] as Array).size()):
		var next: Dictionary = rounds[next_round][tie_index]
		if winner != str(next["home"]) and winner != str(next["away"]):
			continue
		var to: Vector2 = centres[next_round][tie_index]
		var start := Vector2(from.x + BOX_WIDTH * 0.5, from.y)
		var end := Vector2(to.x - BOX_WIDTH * 0.5, to.y)
		var middle := start.x + COLUMN_GAP * 0.5
		draw_polyline(PackedVector2Array([start, Vector2(middle, start.y), Vector2(middle, end.y), end]), LINE, 1.5)
		return
