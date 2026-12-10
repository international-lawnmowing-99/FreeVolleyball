class_name TacticsView
extends VBoxContainer

## The tactics screen (G4, first part): the manager's playing preferences for the club, as
## sliders and choices. "Apply" sends them to the career as one command (seam 1); the
## career checks them and the team plays them from the next match.
##
## G4: the system is any built-in or one of the manager's own (their playbook, which goes
## with them between jobs). "Edit systems…" opens the role and system editor
## (Scenes/ManagementScene/Roles) on a copy of the playbook; each save there comes back as
## plain data and goes to the career as a `save_system` command, and Delete sends
## `delete_system`. The system for a single match is part of the match plan (Squad tab).
##
## G4.3: "Against" keeps a system for one opponent as a standing order on the manager, sent
## as an `opponent_system` command; the club plays it whenever that opponent's match day
## comes, unless the match plan picks another.

const EDITOR_SCENE := "res://Scenes/ManagementScene/Roles/SystemEditor.tscn"

const LABELS := {
	"set_distribution": "Set distribution (spread … feed the best)",
	"front_court_sets": "Front-court sets", "back_court_sets": "Back-row (pipe) sets",
	"middle_sets": "Middle sets", "outside_sets": "Outside sets", "block_commit": "Block commitment (read … commit)",
	"dog_shot": "Dog shot (attack easy serves on the first touch)",
	"setter_chase": "Setter chases bad passes (on their feet … dives)",
}

var loop: CareerLoop
var club_id: String = ""
var _sliders: Dictionary = {}
var _values: Dictionary = {}
var _system: OptionButton
var _libero: OptionButton
var _double_sub: CheckBox
var _status: Label
var _delete_system: Button
var _opponent: OptionButton
var _opponent_system: OptionButton
var _orders: Label
## The system editor, made the first time it opens.
var editor: Control

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	add_child(grid)
	for key in CareerCommands.TACTIC_RANGES:
		var bounds: Array = CareerCommands.TACTIC_RANGES[key]
		grid.add_child(_text(LABELS[key]))
		var slider := HSlider.new()
		slider.min_value = float(bounds[0])
		slider.max_value = float(bounds[1])
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(320, 24)
		grid.add_child(slider)
		var value := _text("")
		grid.add_child(value)
		slider.value_changed.connect(func(v: float) -> void: value.text = "%.2f" % v)
		_sliders[key] = slider
		_values[key] = value
	grid.add_child(_text("System"))
	_system = OptionButton.new()
	_system.item_selected.connect(func(_i: int) -> void: _refresh_delete())
	grid.add_child(_system)
	var system_buttons := HBoxContainer.new()
	var edit := Button.new()
	edit.text = "Edit systems…"
	edit.tooltip_text = "Design your own systems, starting from a built-in one"
	edit.pressed.connect(open_editor)
	system_buttons.add_child(edit)
	_delete_system = Button.new()
	_delete_system.text = "Delete"
	_delete_system.tooltip_text = "Remove the selected system from your playbook"
	_delete_system.pressed.connect(delete_selected_system)
	system_buttons.add_child(_delete_system)
	grid.add_child(system_buttons)
	grid.add_child(_text("Libero use"))
	_libero = _options(LiberoPlan.STYLES)
	grid.add_child(_libero)
	grid.add_child(_text(""))
	grid.add_child(_text("Setter–opposite double sub"))
	_double_sub = CheckBox.new()
	grid.add_child(_double_sub)
	grid.add_child(_text(""))
	var apply := Button.new()
	apply.text = "Apply"
	apply.custom_minimum_size = Vector2(140, 36)
	apply.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	apply.pressed.connect(apply_tactics)
	add_child(apply)
	_status = _text("")
	add_child(_status)
	add_child(HSeparator.new())
	var against := HBoxContainer.new()
	against.add_theme_constant_override("separation", 8)
	against.add_child(_text("Against"))
	_opponent = OptionButton.new()
	_opponent.custom_minimum_size = Vector2(260, 0)
	_opponent.item_selected.connect(func(_i: int) -> void: _show_opponent_system())
	against.add_child(_opponent)
	against.add_child(_text("play"))
	_opponent_system = OptionButton.new()
	_opponent_system.custom_minimum_size = Vector2(200, 0)
	against.add_child(_opponent_system)
	var keep := Button.new()
	keep.text = "Keep"
	keep.tooltip_text = "Play this system whenever you meet them (unless a match plan picks another)"
	keep.pressed.connect(keep_opponent_system)
	against.add_child(keep)
	add_child(against)
	_orders = _text("")
	_orders.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_orders)

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	var manager := loop._manager_for(club_id)
	if manager == null:
		return
	for key in _sliders:
		(_sliders[key] as HSlider).value = float(manager.get(key))
		(_values[key] as Label).text = "%.2f" % float(manager.get(key))
	_show_systems(manager, manager.preferred_system)
	_select(_libero, manager.libero_style)
	_double_sub.button_pressed = manager.setter_opposite_double_sub
	_show_opponents(manager)

## The command the screen would send now.
func command() -> Dictionary:
	var values := {}
	for key in _sliders:
		values[key] = (_sliders[key] as HSlider).value
	values["preferred_system"] = selected_system_id()
	values["libero_style"] = _libero.get_item_text(_libero.selected)
	values["setter_opposite_double_sub"] = _double_sub.button_pressed
	return {"type": "tactics", "club": club_id, "values": values}

func apply_tactics() -> void:
	if loop == null:
		return
	var problem := loop.submit(command())
	_status.text = "Applied: the team plays this way from the next match." if problem == "" else problem

## The system chosen in the list, by id.
func selected_system_id() -> String:
	return str(_system.get_item_metadata(_system.selected)) if _system.selected >= 0 else "five_one"

func _show_systems(manager: ManagerData, select_id: String) -> void:
	_system.clear()
	for choice in manager.system_choices():
		_system.add_item(str(choice[1]))
		_system.set_item_metadata(_system.item_count - 1, choice[0])
		if choice[0] == select_id:
			_system.select(_system.item_count - 1)
	_refresh_delete()

func _refresh_delete() -> void:
	var manager := loop._manager_for(club_id) if loop != null else null
	_delete_system.disabled = manager == null or manager.playbook_entry(selected_system_id()) == null

## The manager's playbook as systems for the editor (copies: the editor never holds the
## career's data).
func playbook() -> Array[TeamSystem]:
	var systems: Array[TeamSystem] = []
	var manager := loop._manager_for(club_id) if loop != null else null
	if manager != null:
		for entry in manager.systems:
			systems.append(TeamSystem.from_dict(entry))
	return systems

func open_editor() -> void:
	if loop == null:
		return
	if editor == null:
		# Its own layer, above the whole hub, for drawing and for input.
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		editor = (load(EDITOR_SCENE) as PackedScene).instantiate()
		layer.add_child(editor)
		editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		editor.system_saved.connect(save_system)
	editor.open_for_playbook(playbook(), selected_system_id())

## A system saved in the editor, sent to the career. The editor lists the playbook again
## with the saved system selected, and so does this screen's choice.
func save_system(data: Dictionary) -> String:
	var manager := loop._manager_for(club_id)
	var before: Array = manager.systems.map(func(entry: Dictionary) -> String: return str(entry["id"]))
	var problem := loop.submit({"type": "save_system", "club": club_id, "system": data})
	var saved_id := str(data.get("id", ""))
	for entry in manager.systems:
		if not before.has(str(entry["id"])):
			saved_id = str(entry["id"])
	if editor != null:
		if problem == "":
			editor.set_playbook(playbook(), saved_id)
		editor.show_saved(problem)
	_show_systems(manager, selected_system_id())
	_show_opponents(manager)
	_status.text = "Saved to your playbook. Choose it here and Apply to play it." if problem == "" else problem
	return problem

## G4.3: the clubs to keep a system for: the next match day's opponent, the club's league,
## then any other club with an order already.
func opponents() -> Array[String]:
	var ids: Array[String] = []
	var data := loop.match_day()
	if not data.is_empty() and (data["home"] == club_id or data["away"] == club_id):
		ids.append(str(data["away"] if data["home"] == club_id else data["home"]))
	for league in loop.world.leagues_by_nation.get(loop._nation_of(club_id), []):
		if league.clubs.any(func(club: ClubData) -> bool: return club.id == club_id):
			for club in league.clubs:
				if club.id != club_id and not ids.has(club.id):
					ids.append(club.id)
	var manager := loop._manager_for(club_id)
	for opponent in manager.standing_orders.get(ManagerData.OPPONENT_SYSTEMS, {}):
		if not ids.has(str(opponent)):
			ids.append(str(opponent))
	return ids

func _show_opponents(manager: ManagerData) -> void:
	var before := selected_opponent()
	_opponent.clear()
	for opponent in opponents():
		_opponent.add_item(loop._name(opponent))
		_opponent.set_item_metadata(_opponent.item_count - 1, opponent)
		if opponent == before:
			_opponent.select(_opponent.item_count - 1)
	_opponent_system.clear()
	_opponent_system.add_item("Usual system")
	_opponent_system.set_item_metadata(0, "")
	for choice in manager.system_choices():
		_opponent_system.add_item(str(choice[1]))
		_opponent_system.set_item_metadata(_opponent_system.item_count - 1, choice[0])
	_show_opponent_system()
	var lines: Array[String] = []
	var orders: Dictionary = manager.standing_orders.get(ManagerData.OPPONENT_SYSTEMS, {})
	for opponent in orders:
		var system_name := str(orders[opponent])
		for choice in manager.system_choices():
			if choice[0] == system_name:
				system_name = str(choice[1])
		lines.append("%s: %s" % [loop._name(str(opponent)), system_name])
	_orders.text = "Kept for opponents: " + ("none" if lines.is_empty() else "; ".join(lines))

## The opponent chosen, by club id ("" when there is none).
func selected_opponent() -> String:
	return str(_opponent.get_item_metadata(_opponent.selected)) if _opponent.selected >= 0 else ""

func _show_opponent_system() -> void:
	var manager := loop._manager_for(club_id) if loop != null else null
	if manager == null:
		return
	var kept := manager.system_against(selected_opponent())
	for i in range(_opponent_system.item_count):
		if str(_opponent_system.get_item_metadata(i)) == kept:
			_opponent_system.select(i)

## The standing order the screen would send now.
func opponent_command() -> Dictionary:
	var system_id := str(_opponent_system.get_item_metadata(_opponent_system.selected)) if _opponent_system.selected >= 0 else ""
	return CareerCommands.opponent_system(club_id, selected_opponent(), system_id)

func keep_opponent_system() -> void:
	var manager := loop._manager_for(club_id) if loop != null else null
	if manager == null:
		return
	var problem := loop.submit(opponent_command())
	_show_opponents(manager)
	if problem != "":
		_orders.text = "%s\n%s" % [problem, _orders.text]

func delete_selected_system() -> void:
	var manager := loop._manager_for(club_id) if loop != null else null
	if manager == null:
		return
	var problem := loop.submit({"type": "delete_system", "club": club_id, "system_id": selected_system_id()})
	_show_systems(manager, manager.preferred_system)
	_show_opponents(manager)
	_status.text = "Deleted." if problem == "" else problem

static func _options(items: Array) -> OptionButton:
	var options := OptionButton.new()
	for item in items:
		options.add_item(str(item))
	return options

static func _select(options: OptionButton, text: String) -> void:
	for i in range(options.item_count):
		if options.get_item_text(i) == text:
			options.select(i)

static func _text(value: String) -> Label:
	var label := Label.new()
	label.text = value
	return label
