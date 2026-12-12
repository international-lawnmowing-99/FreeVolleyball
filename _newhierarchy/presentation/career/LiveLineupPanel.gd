class_name LiveLineupPanel
extends VBoxContainer

## R6.1: the live screen's lineup panel, laid out like the legacy match UI's team cards
## (`Scenes/MatchScene/MatchUI/TeamSubstitutionUI.tscn`, `NameCard.tscn`): the six on court
## in their rotation spots (front row 4-3-2 at the net, back row 5-6-1 behind), the liberos
## with a swap when two are designated, the bench, and the opponent's rotation in one line.
##
## R6.2: between sets (and before the first), the next set's starting six in their rotation
## spots, filled with the six that started the last set: pick anyone for a spot, rotate the
## six, and "Start the set with these" calls SET_LINEUP. The command queue's own `validate()`
## says straight away why a six would be refused. The libero swap works between sets too.
##
## It only reads the match (AGENTS.md rule 4). Its calls, the libero swap and the next set's
## six, are MatchCommands handed to `send` (a Callable taking the command's dictionary and the message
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
## R6.2: the next set's six. Court position (1–6) -> the OptionButton choosing who stands there.
var next_choices: Dictionary = {}
var _next_set: VBoxContainer
var _next_title: Label
var _next_grid: GridContainer
var _next_verdict: Label
var _use_lineup: Button
## The match and set the editor was last filled for, so a refresh keeps the manager's picks.
var _next_filled_for: String = ""

func _init() -> void:
	add_theme_constant_override("separation", 6)
	_header = _label("", 15, TEXT)
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_header)
	_build_next_set()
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
	_refresh_next_set()

func _build_next_set() -> void:
	_next_set = VBoxContainer.new()
	_next_set.add_theme_constant_override("separation", 6)
	_next_set.visible = false
	add_child(_next_set)
	_next_title = _label("", 15, LiveMatchView.HIGHLIGHT)
	_next_set.add_child(_next_title)
	_next_set.add_child(_label("Net", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_next_grid = GridContainer.new()
	_next_grid.columns = 3
	_next_grid.add_theme_constant_override("h_separation", 6)
	_next_grid.add_theme_constant_override("v_separation", 6)
	_next_set.add_child(_next_grid)
	for position in COURT_LAYOUT:
		var spot := VBoxContainer.new()
		spot.add_child(_label("P%d%s" % [position, "  (serves first if you serve)" if position == 1 else ""], 12, DIM))
		var choice := OptionButton.new()
		choice.custom_minimum_size = Vector2(CARD_SIZE.x, 0)
		choice.clip_text = true
		choice.item_selected.connect(func(_index: int) -> void: _check_next_six())
		spot.add_child(choice)
		next_choices[position] = choice
		_next_grid.add_child(spot)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_next_set.add_child(row)
	var back := Button.new()
	back.text = "Rotate back"
	back.tooltip_text = "Everyone one spot back (P1 to P2, P6 to P1)"
	back.pressed.connect(rotate_next_six.bind(-1))
	row.add_child(back)
	var forward := Button.new()
	forward.text = "Rotate on"
	forward.tooltip_text = "Everyone one spot on, as at a side-out (P2 to P1, P1 to P6)"
	forward.pressed.connect(rotate_next_six.bind(1))
	row.add_child(forward)
	_use_lineup = Button.new()
	_use_lineup.text = "Start the set with these"
	_use_lineup.pressed.connect(use_next_six)
	row.add_child(_use_lineup)
	_next_verdict = _label("", 13, TEXT)
	_next_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_set.add_child(_next_verdict)

## Shows the editor between sets only, filled once a break (the six already called for the
## set, else the six that started the last one), so a refresh keeps the manager's picks.
func _refresh_next_set() -> void:
	var between := sim.command_queue.at_set_break and not sim.match_over
	_next_set.visible = between
	if not between:
		return
	var set_number := sim.current_set_number()
	var filled_for := "%d:%d" % [sim.get_instance_id(), set_number]
	_next_title.text = "Starting six for set %d" % set_number
	if filled_for == _next_filled_for:
		_check_next_six()
		return
	_next_filled_for = filled_for
	var data := sim.match_data_for_slot(slot)
	var six: Array[String] = []
	for athlete in sim.set_start_six(slot):
		six.append(MatchStatsRecorder.athlete_key(athlete))
	for command in sim.command_queue.pending:
		if command.team_slot == slot and command.type == MatchCommand.Type.SET_LINEUP:
			six = command.lineup.duplicate()
	# Anyone who may stand in the six next set (a player expelled for a set may come back).
	var squad := data.eligible_players(false)
	for position in next_choices:
		var choice: OptionButton = next_choices[position]
		choice.clear()
		for athlete in squad:
			choice.add_item("%s · %s" % [short_name(athlete), role_name(data, athlete)])
			choice.set_item_metadata(choice.item_count - 1, MatchStatsRecorder.athlete_key(athlete))
		_select_key(choice, six[position - 1] if position - 1 < six.size() else "")
	_check_next_six()

## The six chosen, position 1 first, as athlete keys.
func next_six() -> Array[String]:
	var six: Array[String] = []
	for position in range(1, 7):
		var choice: OptionButton = next_choices[position]
		six.append(str(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else "")
	return six

## Sets the six chosen (athlete keys, position 1 first).
func choose_next_six(six: Array[String]) -> void:
	for position in range(1, 7):
		_select_key(next_choices[position], six[position - 1] if position - 1 < six.size() else "")
	_check_next_six()

## Moves everyone `steps` spots on (1: as at a side-out, P2 to P1) or back (-1).
func rotate_next_six(steps: int) -> void:
	var six := next_six()
	var turned: Array[String] = []
	for i in range(6):
		turned.append(six[posmod(i + steps, 6)])
	choose_next_six(turned)

## Why the match would refuse the chosen six now, or "": the command queue's own check.
func next_six_problem() -> String:
	if sim == null:
		return "no match"
	return sim.command_queue.validate(sim, MatchCommand.set_lineup(slot, next_six()))

## Calls the chosen six for the next set.
func use_next_six() -> void:
	if not send.is_valid():
		return
	var six := next_six()
	var names := PackedStringArray()
	var data := sim.match_data_for_slot(slot)
	for i in range(6):
		var athlete := data.find_athlete(six[i])
		names.append("P%d %s" % [i + 1, short_name(athlete) if athlete != null else six[i]])
	send.call(MatchCommand.set_lineup(slot, six, "manager").to_dict(),
		"Set %d starts with %s." % [sim.current_set_number(), "  ".join(names)])
	_check_next_six()

func _check_next_six() -> void:
	if sim == null:
		return
	var problem := next_six_problem()
	_use_lineup.disabled = problem != ""
	var called := sim.command_queue.pending.any(func(c: MatchCommand) -> bool:
		return c.team_slot == slot and c.type == MatchCommand.Type.SET_LINEUP and c.lineup == next_six())
	if problem != "":
		_next_verdict.text = "Can't start with these: " + problem
	elif called:
		_next_verdict.text = "Called: the set starts with these six."
	else:
		_next_verdict.text = "Pick anyone for a spot, or rotate the six. Unless you call a new six, the last set's starting six start again."

static func _select_key(choice: OptionButton, key: String) -> void:
	choice.select(-1)
	for i in range(choice.item_count):
		if str(choice.get_item_metadata(i)) == key:
			choice.select(i)
			return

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
