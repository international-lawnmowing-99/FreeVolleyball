class_name LiveLineupPanel
extends VBoxContainer

## R6.1: the live screen's lineup panel, laid out like the legacy match UI's team cards
## (`Scenes/MatchScene/MatchUI/TeamSubstitutionUI.tscn`, `NameCard.tscn`): the six on court
## in their rotation spots (front row 4-3-2 at the net, back row 5-6-1 behind), the liberos
## with a swap when two are designated, the bench, and the opponent's rotation in one line.
##
## It only reads the match (AGENTS.md rule 4). The one call it makes, the libero swap, is a
## MatchCommand handed to `send` (a Callable taking the command's dictionary and the message
## to show when it is accepted, returning "" or the reason it was refused).

const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
## Card colours, after the legacy name cards' (chocolate, purple when chosen, green when a
## substitution is allowed, red when it isn't), toned down to sit on the hub's dark theme.
const CARD := Color(0.42, 0.26, 0.14)
const CARD_CHOSEN := Color(0.45, 0.22, 0.55)
const CARD_LEGAL := Color(0.2, 0.45, 0.2)
const CARD_REFUSED := Color(0.45, 0.16, 0.16)
const CARD_OUT := Color(0.22, 0.24, 0.28)
const SUSPENDED := Color(0.95, 0.45, 0.4)
## Court positions as the manager sees them from behind their own end line: front row
## (at the net) 4, 3, 2; back row 5, 6, 1.
const COURT_LAYOUT: Array[int] = [4, 3, 2, 5, 6, 1]
const CARD_SIZE := Vector2(188, 66)

var sim: MatchSimulation
var slot: String = ""
var send: Callable
var _header: Label
var _court: GridContainer
var _liberos: HBoxContainer
var _bench: GridContainer
var _opponent: Label
## P6.2: the team's players suspended for this match (short names), set by the live screen
## from the career; a suspended player is in neither the six nor the bench, so without this
## line he would just be missing. Only the manager's own team's, as on the squad screen.
var absent: Array[String] = []
var _absent: Label
var _libero_choice: OptionButton
var _swap: Button

func _init() -> void:
	add_theme_constant_override("separation", 6)
	_header = _label("", 15, TEXT)
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_header)
	add_child(_label("Net", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_court = GridContainer.new()
	_court.columns = 3
	_court.add_theme_constant_override("h_separation", 6)
	_court.add_theme_constant_override("v_separation", 6)
	add_child(_court)
	add_child(_label("Liberos", 13, DIM))
	_liberos = HBoxContainer.new()
	_liberos.add_theme_constant_override("separation", 6)
	add_child(_liberos)
	var swap_row := HBoxContainer.new()
	swap_row.add_theme_constant_override("separation", 6)
	add_child(swap_row)
	_libero_choice = OptionButton.new()
	_libero_choice.custom_minimum_size = Vector2(200, 0)
	swap_row.add_child(_libero_choice)
	_swap = Button.new()
	_swap.text = "Swap libero"
	_swap.tooltip_text = "Make the other designated libero the acting one (not a substitution)"
	_swap.pressed.connect(swap_libero)
	swap_row.add_child(_swap)
	add_child(_label("Bench", 13, DIM))
	_bench = GridContainer.new()
	_bench.columns = 3
	_bench.add_theme_constant_override("h_separation", 6)
	_bench.add_theme_constant_override("v_separation", 6)
	add_child(_bench)
	_absent = _label("", 13, SUSPENDED)
	_absent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_absent.visible = false
	add_child(_absent)
	_opponent = _label("", 13, DIM)
	_opponent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_opponent)

func show_match(match_sim: MatchSimulation, team_slot: String) -> void:
	sim = match_sim
	slot = team_slot
	refresh()

func refresh() -> void:
	if sim == null:
		return
	var data := sim.match_data_for_slot(slot)
	var system := RoleResolver.system_for(data)
	_header.text = "%s   ·   %s   ·   system %s" % [data.team.team_name,
		"serving" if sim.serving_team == data.team else "receiving", system.display_name if system != null else "?"]
	_clear(_court)
	for position in COURT_LAYOUT:
		var athlete: AthleteData = data.court_players[position - 1] if position <= data.court_players.size() else null
		_court.add_child(card(sim, data, athlete, "P%d" % position, CARD))
	_clear(_liberos)
	for athlete in data.liberos:
		var note := "acting" if athlete == data.acting_libero else "second"
		if athlete == data.libero_on_court:
			note = "on court"
		_liberos.add_child(card(sim, data, athlete, note, CARD if data.is_available(athlete) else CARD_OUT))
	if data.liberos.is_empty():
		_liberos.add_child(_label("No libero designated.", 13, DIM))
	_libero_choice.clear()
	for athlete in data.liberos:
		if athlete == data.acting_libero or not data.is_available(athlete):
			continue
		_libero_choice.add_item(short_name(athlete))
		_libero_choice.set_item_metadata(_libero_choice.item_count - 1, MatchStatsRecorder.athlete_key(athlete))
	_libero_choice.visible = _libero_choice.item_count > 0
	_swap.visible = _libero_choice.item_count > 0
	_swap.disabled = sim.match_over
	_clear(_bench)
	for athlete in data.bench_players:
		if data.is_libero(athlete):
			continue
		var note := ""
		if athlete == data.libero_replaced:
			note = "libero in"
		var out := not data.is_available(athlete)
		if out:
			note = out_note(data, athlete)
		var bench_card := card(sim, data, athlete, note, CARD_OUT if out else CARD)
		if out:
			bench_card.tooltip_text += "\n" + out_reason(data, athlete)
		_bench.add_child(bench_card)
	_absent.text = "" if absent.is_empty() else "Suspended, not in the squad: %s" % ", ".join(absent)
	_absent.visible = not absent.is_empty()
	var other := sim.match_data_for_slot(MatchSimulation.other_slot(slot))
	var names := PackedStringArray()
	for i in range(other.court_players.size()):
		names.append("P%d %s" % [i + 1, short_name(other.court_players[i])])
	_opponent.text = "%s on court: %s" % [other.team.team_name, "  ".join(names)]

## P6.2: a bench card's note for a player removed in this match: "disqualified" (out for
## the match, and in a career suspended for later ones), "expelled" (out for this set) or
## "out" (injured, or exceptionally replaced).
static func out_note(data: TeamMatchData, athlete: AthleteData) -> String:
	var key := MatchStatsRecorder.athlete_key(athlete)
	if str(data.out_for_match.get(key, "")) == Sanctions.DISQUALIFICATION:
		return "disqualified"
	if data.out_for_set.has(key):
		return "expelled"
	return "out"

## Why the player can't come back, for the card's tooltip.
static func out_reason(data: TeamMatchData, athlete: AthleteData) -> String:
	var key := MatchStatsRecorder.athlete_key(athlete)
	if data.out_for_set.has(key):
		return "Out for the rest of this set (%s)" % str(data.out_for_set[key])
	return "Out for the rest of the match (%s)" % str(data.out_for_match.get(key, "removed"))

## Makes the chosen designated libero the acting one.
func swap_libero() -> void:
	if _libero_choice.selected < 0 or not send.is_valid():
		return
	send.call(MatchCommand.libero_change(slot, str(_libero_choice.get_item_metadata(_libero_choice.selected))).to_dict(),
		"Libero swapped for the next rally.")

## A name card like the legacy one: the spot or note, the name, the role the player has in
## the system, their overall rating and height, and how fresh their legs are (the jump
## capacity the match's condition tracker gives them, as the legacy tiredness bar showed).
## A Button, so the substitution panel can make it choosable.
static func card(match_sim: MatchSimulation, data: TeamMatchData, athlete: AthleteData, tag: String, colour: Color) -> Button:
	var button := Button.new()
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 13)
	if athlete == null:
		button.text = tag
		button.disabled = true
	else:
		var fresh := roundi(100.0 * match_sim.condition_tracker.jump_capacity(athlete)) if match_sim.condition_tracker != null else 100
		button.text = "%s  %s\n%s · %d · %d cm\nfresh %d%%" % [tag, short_name(athlete), role_name(data, athlete),
			roundi(athlete.overall()), roundi(athlete.height * 100.0), fresh]
		button.tooltip_text = "%s %s" % [athlete.first_name, athlete.last_name]
		button.set_meta("athlete_key", MatchStatsRecorder.athlete_key(athlete))
	paint(button, colour)
	return button

## Colours a card (every state, so it keeps its colour when hovered or pressed).
static func paint(button: Button, colour: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = colour.lightened(0.12) if state == "hover" or state == "hover_pressed" else colour
		box.set_corner_radius_all(4)
		box.content_margin_left = 6
		box.content_margin_right = 6
		box.content_margin_top = 3
		box.content_margin_bottom = 3
		if state == "focus":
			box.draw_center = false
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_disabled_color", Color(0.8, 0.8, 0.82))

## The name of the player's job: "Libero" for a designated libero, else their slot's role
## in the system (off court, the role they fit best). Reads the slot the match already gave them (`role_slots`) rather than
## asking RoleResolver to assign one, so looking never changes the match.
static func role_name(data: TeamMatchData, athlete: AthleteData) -> String:
	if data.is_libero(athlete):
		return "Libero"
	var slot_index := int(data.role_slots.get(athlete, -1))
	if slot_index < 0:
		# Off court there is no slot: the role they fit best, as the squad screen shows.
		return SquadView.best_role(athlete)
	var system := RoleResolver.system_for(data)
	var role: PlayerRoleDefinition = system.role_for_slot(slot_index) if system != null else null
	return role.display_name if role != null else "?"

static func short_name(athlete: AthleteData) -> String:
	return "%s. %s" % [athlete.first_name.left(1), athlete.last_name]

static func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

static func _label(text: String, font_size: int, colour: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
