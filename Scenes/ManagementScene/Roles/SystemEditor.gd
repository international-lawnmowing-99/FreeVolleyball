extends Control
class_name SystemEditor

const SystemDefinition = preload("res://_newhierarchy/simulation/system/TeamSystem.gd")
const SystemCatalogue = preload("res://_newhierarchy/simulation/system/SystemLibrary.gd")
const Validator = preload("res://_newhierarchy/simulation/system/SystemValidator.gd")
const RoleDefinition = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const RoleException = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleException.gd")
const Phase = RoleException.Phase

const SYSTEM_LIBRARY_PATH := "user://systems.tres"
const ROTATION_POSITIONS := [
	Vector2(0.72, 0.76), Vector2(0.72, 0.25), Vector2(0.50, 0.16),
	Vector2(0.28, 0.25), Vector2(0.28, 0.76), Vector2(0.50, 0.84)
]
const TOUCH_NAMES := ["Pass", "Set", "Attack"]

## G4, career mode: the editor works on a copy of the manager's playbook and never writes
## a team, a career or `user://systems.tres` itself. Saving emits the system as plain data
## (`TeamSystem.to_dict()`), and the screen that opened the editor sends it to the career
## as a command, then shows the answer with `show_saved()`.
signal system_saved(data: Dictionary)
var career_mode := false
const ROLE_KEYS := ["receive", "set", "attack", "block", "defend"]

var team: TeamData
var career: SavedCareer
var library
var selected_system: TeamSystem
var draft: TeamSystem
var editing_original: TeamSystem
var default_systems: Array[TeamSystem] = []
var selected_rotation := 1
var editing := false
var role_cards: Array[PanelContainer] = []
var role_controls: Array[Dictionary] = []
var rotation_buttons: Array[Button] = []
var touch_options: Array[OptionButton] = []
## Role mode (M5i): the toggles edit each slot's role, in every rotation, instead of
## making an exception for the selected rotation.
var editing_role := false
var role_mode_toggle: CheckBox
var template_options: Array[OptionButton] = []
var reset_buttons: Array[Button] = []
const TEMPLATE_CHOICES := [
	["Custom role", ""],
	["Setter", RoleTemplates.SETTER_ID],
	["Outside hitter", RoleTemplates.OUTSIDE_ID],
	["Opposite", RoleTemplates.OPPOSITE_ID],
	["Middle blocker", RoleTemplates.MIDDLE_ID],
	["Libero", RoleTemplates.LIBERO_ID],
]

## G4.2: the Positions tab: the serving formation of the selected rotation and the setter
## target. Each change is a `SystemPositionEdit` the sim checks before it touches the draft.
const POSITIONS_TAB := 3
var formation_court: FormationCourt
var formation_rotation: OptionButton
## {court position: {"x": SpinBox, "z": SpinBox, "reset": Button, "who": Label}}
var formation_rows := {}
var setter_target_x: SpinBox
var setter_target_z: SpinBox

@onready var saved_system_list: ItemList = $Margin/Root/Content/Library/SavedSystems
@onready var default_system_list: ItemList = $Margin/Root/Content/Library/DefaultSystems
@onready var system_name: LineEdit = $Margin/Root/Content/Editor/SystemName
@onready var guide_text: TextEdit = $Margin/Root/Content/Editor/Tabs/Guide/GuideText
@onready var first_touch: OptionButton = $Margin/Root/Content/Editor/Tabs/PhaseGoal/Goals/FirstTouch
@onready var second_touch: OptionButton = $Margin/Root/Content/Editor/Tabs/PhaseGoal/Goals/SecondTouch
@onready var third_touch: OptionButton = $Margin/Root/Content/Editor/Tabs/PhaseGoal/Goals/ThirdTouch
@onready var status: Label = $Margin/Root/Header/Status
@onready var editor_tabs: TabContainer = $Margin/Root/Content/Editor/Tabs
@onready var edit_button: Button = $Margin/Root/Content/Library/Edit
@onready var save_button: Button = $Margin/Root/SaveBar/Save
@onready var save_copy_button: Button = $Margin/Root/SaveBar/SaveCopy
@onready var use_button: Button = $Margin/Root/Content/Library/Use
@onready var check_button: Button = $Margin/Root/ValidationBar/Check
@onready var validation_results: RichTextLabel = $Margin/Root/ValidationBar/Results

func _ready() -> void:
	rotation_buttons = [
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation1,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation2,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation3,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation4,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation5,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar/Rotation6
	]
	role_cards = [
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard1,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard2,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard3,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard4,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard5,
		$Margin/Root/Content/Editor/Tabs/PlayerRoles/Court/PlayerCard6
	]
	role_controls = []
	for index in range(6):
		var card := role_cards[index]
		var controls := {
			"receive": card.get_node("Body/Receive"),
			"set": card.get_node("Body/Set"),
			"attack": card.get_node("Body/Attack"),
			"block": card.get_node("Body/Block"),
			"defend": card.get_node("Body/Defend"),
			"backup_setter": card.get_node("Body/BackupSetter"),
			"preparation": card.get_node("Body/Preparation")
		}
		role_controls.append(controls)
		controls["preparation"].add_item("Prepare for next role")
		controls["preparation"].add_item("Chill")
		for key in ROLE_KEYS + ["backup_setter"]:
			controls[key].toggled.connect(_on_role_toggle.bind(index, key))
		controls["preparation"].item_selected.connect(_on_preparation_selected.bind(index))
		card.get_node("Body/PlayerName").text = ["Player A", "Player B", "Player C", "Player D", "Player E", "Player F"][index]
		_add_role_controls(card.get_node("Body"), index)
	for option in [first_touch, second_touch, third_touch]:
		option.add_item("Pass")
		option.add_item("Set")
		option.add_item("Attack")
		touch_options.append(option)
		option.item_selected.connect(_on_touch_goal_changed)
	for button in rotation_buttons:
		button.pressed.connect(_on_rotation_pressed.bind(button))
	role_mode_toggle = CheckBox.new()
	role_mode_toggle.name = "EditRoles"
	role_mode_toggle.text = "Edit roles (all rotations)"
	role_mode_toggle.tooltip_text = "On: changes apply to the player's role in every rotation. Off: changes apply to this rotation only."
	role_mode_toggle.toggled.connect(_on_role_mode_toggled)
	$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar.add_child(role_mode_toggle)
	_build_positions_tab()
	editor_tabs.tab_changed.connect(_on_tab_changed)
	saved_system_list.item_selected.connect(_on_saved_system_selected)
	default_system_list.item_selected.connect(_on_default_system_selected)
	$Margin/Root/Header/Close.pressed.connect(hide)
	$Margin/Root/Content/Library/New.pressed.connect(_new_system)
	edit_button.pressed.connect(_edit_selected)
	$Margin/Root/Content/Library/Load.pressed.connect(_load_library)
	$Margin/Root/Content/Library/SaveLibrary.pressed.connect(_save_library)
	use_button.pressed.connect(_use_selected)
	save_button.pressed.connect(_save_system)
	save_copy_button.pressed.connect(_save_system_copy)
	check_button.pressed.connect(_check_system)
	_load_library()
	_load_default_systems()
	_set_editing(false)
	call_deferred("_refresh_rotation")

func _on_tab_changed(tab_index: int) -> void:
	if tab_index == 2:
		call_deferred("_refresh_rotation")
	elif tab_index == POSITIONS_TAB:
		_refresh_positions()

func configure_for_team(new_team: TeamData, new_career: SavedCareer = null) -> void:
	team = new_team
	career = new_career
	selected_system = team.active_system if team != null else null
	if selected_system != null and not library.systems.has(selected_system):
		library.systems.append(selected_system)
	_refresh_system_lists()
	_set_editing(false)
	if selected_system != null:
		_refresh_controls_from_system(selected_system)

## Opens the editor on the career's playbook (G4): `playbook` holds copies of the
## manager's systems; the built-in systems are listed beside them as starting points.
func open_for_playbook(playbook: Array[TeamSystem], select_id: String = "") -> void:
	career_mode = true
	team = null
	career = null
	set_playbook(playbook, select_id)
	for path in ["Margin/Root/Content/Library/Load", "Margin/Root/Content/Library/SaveLibrary", "Margin/Root/Content/Library/Use"]:
		get_node(path).visible = false
	$Margin/Root/Content/Library/SavedHeading.text = "Your playbook"
	# Opened over the career hub: hide the screen beneath and keep its clicks.
	$Backdrop.color.a = 1.0
	$Backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	show()

## Replaces the listed playbook (after the career accepted a save) and selects `select_id`.
func set_playbook(playbook: Array[TeamSystem], select_id: String = "") -> void:
	library = SystemCatalogue.new()
	selected_system = null
	for system in playbook:
		library.systems.append(system)
		if system.id == select_id:
			selected_system = system
	draft = null
	editing_original = null
	_refresh_system_lists()
	_set_editing(false)
	if selected_system != null:
		_refresh_controls_from_system(selected_system)

## The career's answer to a save: "" when the system is in the playbook.
func show_saved(problem: String) -> void:
	status.text = "Saved to your playbook." if problem == "" else "Not saved: %s" % problem

func open_for_team(new_team: TeamData, new_career: SavedCareer = null) -> void:
	configure_for_team(new_team, new_career)
	show()

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not editor_tabs or not (editor_tabs.current_tab in [2, POSITIONS_TAB]):
		return
	if event.is_pressed() and event.keycode in [KEY_LEFT, KEY_A]:
		_set_rotation(selected_rotation - 1 if selected_rotation > 1 else 6)
		get_viewport().set_input_as_handled()
	elif event.is_pressed() and event.keycode in [KEY_RIGHT, KEY_D]:
		_set_rotation(selected_rotation + 1 if selected_rotation < 6 else 1)
		get_viewport().set_input_as_handled()

func _new_system() -> void:
	draft = SystemDefinition.new()
	draft.display_name = "New system"
	draft.ensure_id()
	draft.initialise_default_roles()
	selected_system = null
	editing_original = null
	_set_editing(true)
	_refresh_draft_controls()
	status.text = "New System draft"

func _edit_selected() -> void:
	if selected_system == null:
		return
	editing_original = selected_system
	draft = selected_system.duplicate_system() if default_systems.has(selected_system) else selected_system.duplicate(true)
	draft.initialise_default_roles()
	_set_editing(true)
	_refresh_draft_controls()
	status.text = "Editing a copy; the saved System is unchanged."

func _use_selected() -> void:
	if team == null or selected_system == null:
		return
	team.active_system = selected_system.duplicate_system()
	team.team_strategy.active_system = team.active_system
	if career != null:
		career.SaveGame()
	status.text = "System selected for this team."

func _save_system() -> void:
	if draft == null:
		return
	_write_controls_to_draft()
	if career_mode:
		system_saved.emit(draft.to_dict())
		return
	library.add_or_replace(draft)
	selected_system = draft
	if team != null and team.active_system != null and editing_original != null and team.active_system.id == editing_original.id:
		team.active_system = draft
		team.team_strategy.active_system = team.active_system
		if career != null:
			career.SaveGame()
	_save_library()
	_set_editing(false)
	editing_original = null
	_refresh_system_lists()
	status.text = "System saved."

func _save_system_copy() -> void:
	if draft == null:
		return
	_write_controls_to_draft()
	draft = draft.duplicate_system()
	editing_original = null
	_save_system()
	if not career_mode:
		status.text = "System saved as a copy."

func _load_library() -> void:
	if career_mode:
		return
	if ResourceLoader.exists(SYSTEM_LIBRARY_PATH):
		var loaded = ResourceLoader.load(SYSTEM_LIBRARY_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
		if loaded is SystemCatalogue:
			library = loaded
	if library == null:
		library = SystemCatalogue.new()
	_refresh_system_lists()

func _save_library() -> void:
	if career_mode:
		return
	if library == null:
		library = SystemCatalogue.new()
	ResourceSaver.save(library, SYSTEM_LIBRARY_PATH)

func _load_default_systems() -> void:
	default_systems.clear()
	var blank := SystemDefinition.new()
	blank.id = "default-blank-system"
	blank.display_name = "Blank System"
	blank.guide_text = "A neutral starting point with no player responsibilities selected."
	blank.initialise_default_roles()
	default_systems.append(blank)
	default_systems.append_array(RoleTemplates.systems())
	default_system_list.clear()
	for system in default_systems:
		default_system_list.add_item(system.display_name)

func _refresh_system_lists() -> void:
	if saved_system_list == null or default_system_list == null or library == null:
		return
	saved_system_list.clear()
	for system in library.systems:
		if system != null:
			saved_system_list.add_item(system.display_name)
			if system == selected_system:
				saved_system_list.select(saved_system_list.item_count - 1)
	if selected_system != null and saved_system_list.get_selected_items().is_empty() and not default_system_list.get_selected_items().is_empty():
		_status_for_selected()

func _on_saved_system_selected(index: int) -> void:
	if library == null or index < 0 or index >= library.systems.size():
		return
	selected_system = library.systems[index]
	default_system_list.deselect_all()
	draft = null
	editing_original = null
	_set_editing(false)
	_refresh_controls_from_system(selected_system)
	_status_for_selected()

func _on_default_system_selected(index: int) -> void:
	if index < 0 or index >= default_systems.size():
		return
	selected_system = default_systems[index]
	saved_system_list.deselect_all()
	draft = null
	editing_original = null
	_set_editing(false)
	_refresh_controls_from_system(selected_system)
	_status_for_selected()

func _status_for_selected() -> void:
	status.text = "Selected System. Choose Edit to make a draft."

func _set_editing(enabled: bool) -> void:
	editing = enabled
	system_name.editable = enabled
	guide_text.editable = enabled
	for option in touch_options:
		option.disabled = not enabled
	for controls in role_controls:
		for key in ROLE_KEYS + ["backup_setter", "preparation"]:
			controls[key].disabled = not enabled
	edit_button.disabled = selected_system == null or enabled
	save_button.disabled = not enabled
	save_copy_button.disabled = not enabled
	check_button.disabled = not enabled
	if role_mode_toggle != null:
		role_mode_toggle.disabled = not enabled
	_refresh_positions()
	$Margin/Root/Content/Editor/Tabs/PlayerRoles/RotationBar.mouse_filter = Control.MOUSE_FILTER_IGNORE if not enabled else Control.MOUSE_FILTER_STOP
	_refresh_constraints()
	_refresh_phase_constraints()
	if not enabled:
		validation_results.clear()

func _refresh_draft_controls() -> void:
	if draft == null:
		return
	_refresh_controls_from_system(draft)
	_refresh_constraints()
	_refresh_phase_constraints()

func _refresh_controls_from_system(system: TeamSystem) -> void:
	if system == null:
		return
	var controls: Array[Control] = [system_name, guide_text, first_touch, second_touch, third_touch]
	for role_control_set in role_controls:
		for key in ROLE_KEYS + ["backup_setter", "preparation"]:
			controls.append(role_control_set[key])
	for control in controls:
		control.set_block_signals(true)
	system_name.text = system.display_name
	guide_text.text = system.guide_text
	first_touch.select(system.first_touch)
	second_touch.select(system.second_touch)
	third_touch.select(system.third_touch)
	for index in range(6):
		for key in ROLE_KEYS + ["backup_setter"]:
			role_controls[index][key].button_pressed = _get_role_value(system, index, key)
		var receive := _current(system, index, Phase.RECEIVE)
		var prepares := int(receive.receive_preparation) != RoleDefinition.Preparation.NONE
		role_controls[index]["preparation"].select(0 if prepares else 1)
		_refresh_card_role(system, index)
	for control in controls:
		control.set_block_signals(false)
	_refresh_constraints()
	_refresh_phase_constraints()
	_refresh_positions()

func _write_controls_to_draft() -> void:
	if draft == null:
		return
	draft.display_name = system_name.text
	draft.guide_text = guide_text.text
	draft.first_touch = first_touch.selected
	draft.second_touch = second_touch.selected
	draft.third_touch = third_touch.selected
	# In role mode a change edits the slot's role (every rotation); otherwise it becomes
	# an exception for that slot in the selected rotation.
	for index in range(6):
		for key in ROLE_KEYS + ["backup_setter"]:
			_set_role_value(draft, index, key, role_controls[index][key].button_pressed)
		_set_preparation(draft, index, role_controls[index]["preparation"].selected == 0)

func _on_touch_goal_changed(_index: int) -> void:
	if draft == null:
		return
	var first := first_touch.selected
	if first == SystemDefinition.TouchGoal.PASS:
		second_touch.select(SystemDefinition.TouchGoal.SET)
		third_touch.select(SystemDefinition.TouchGoal.ATTACK)
	elif first == SystemDefinition.TouchGoal.SET:
		second_touch.select(SystemDefinition.TouchGoal.ATTACK)
		third_touch.select(SystemDefinition.TouchGoal.ATTACK)
	elif first == SystemDefinition.TouchGoal.ATTACK:
		second_touch.select(SystemDefinition.TouchGoal.ATTACK)
		third_touch.select(SystemDefinition.TouchGoal.ATTACK)
	_refresh_phase_constraints()
	_write_controls_to_draft()

func _refresh_phase_constraints() -> void:
	if draft == null:
		first_touch.disabled = not editing
		second_touch.disabled = true
		third_touch.disabled = true
		return
	first_touch.disabled = not editing
	second_touch.disabled = true
	third_touch.disabled = true
	match first_touch.selected:
		SystemDefinition.TouchGoal.PASS:
			second_touch.select(SystemDefinition.TouchGoal.SET)
			third_touch.select(SystemDefinition.TouchGoal.ATTACK)
		SystemDefinition.TouchGoal.SET:
			second_touch.select(SystemDefinition.TouchGoal.ATTACK)
			third_touch.select(SystemDefinition.TouchGoal.ATTACK)
		SystemDefinition.TouchGoal.ATTACK:
			second_touch.select(SystemDefinition.TouchGoal.ATTACK)
			third_touch.select(SystemDefinition.TouchGoal.ATTACK)

## Unusual combinations are allowed (a setter who blocks, two setters in a 6-2); the
## validators give advice. The one hard rule here: in a single rotation, a back-court
## player can't be given a block.
func _on_role_toggle(pressed: bool, index: int, key: String) -> void:
	if draft == null:
		_refresh_constraints()
		return
	if pressed and _is_locked(index, key):
		role_controls[index][key].button_pressed = false
		_reject(role_controls[index][key], _lock_message(index, key))
		return
	_write_controls_to_draft()
	_refresh_controls_from_system(draft)

func _on_preparation_selected(_index: int, _player_index: int) -> void:
	_write_controls_to_draft()

## Which phase the editor reads a responsibility in: blocking and back-court defence
## happen while the other team attacks; the rest belong to our own side-out.
func _phase_for(key: String) -> int:
	return Phase.DEFENCE if key in ["block", "defend"] else Phase.RECEIVE

## What the controls show and change: the slot's role itself in role mode (all
## rotations), else that slot in the selected rotation (an exception).
func _current(system: TeamSystem, index: int, phase: int) -> Dictionary:
	if editing_role:
		return system.role_for_slot(index).behaviours()
	return system.instructions_for(index, selected_rotation, phase)

func _apply(system: TeamSystem, index: int, changes: Dictionary) -> void:
	if changes.is_empty():
		return
	if editing_role:
		system.set_role_changes(index, changes)
	else:
		system.set_rotation_changes(index, selected_rotation, changes)

func _set_role_value(system: TeamSystem, index: int, key: String, value: bool) -> void:
	_apply(system, index, RoleDefinition.responsibility_changes(_current(system, index, _phase_for(key)), key, value))

func _get_role_value(system: TeamSystem, index: int, key: String) -> bool:
	if system == null:
		return false
	return RoleDefinition.has_responsibility(_current(system, index, _phase_for(key)), key)

## "Prepare for next role" sends a non-receiver to the setting window if they set,
## otherwise to their attack approach; "Chill" leaves them where they are.
func _set_preparation(system: TeamSystem, index: int, prepare: bool) -> void:
	var current := _current(system, index, Phase.RECEIVE)
	var preparation := RoleDefinition.Preparation.NONE
	if prepare:
		preparation = RoleDefinition.Preparation.SET_SECOND_BALL if RoleDefinition.has_responsibility(current, "set") else RoleDefinition.Preparation.ATTACK
	if int(current.receive_preparation) != preparation and (not prepare or int(current.receive_preparation) == RoleDefinition.Preparation.NONE):
		_apply(system, index, {"receive_preparation": preparation})

## A template picker and a "this rotation only" reset button under each card's toggles.
func _add_role_controls(body: Control, index: int) -> void:
	var picker := OptionButton.new()
	picker.name = "Template"
	picker.tooltip_text = "Start this player's role from a built-in template."
	for choice in TEMPLATE_CHOICES:
		picker.add_item(choice[0])
	picker.item_selected.connect(_on_template_selected.bind(index))
	body.add_child(picker)
	template_options.append(picker)
	var reset := Button.new()
	reset.name = "ResetRotation"
	reset.text = "Reset this rotation"
	reset.tooltip_text = "Remove this rotation's changes, so the player plays their role here."
	reset.pressed.connect(_on_reset_rotation_pressed.bind(index))
	body.add_child(reset)
	reset_buttons.append(reset)

## The card's title, template choice and reset button for the slot's role. A "*" marks a
## rotation where the player differs from their role.
func _refresh_card_role(system: TeamSystem, index: int) -> void:
	var role := system.role_for_slot(index)
	var differs := not editing_role and not system.overridden_fields(index, selected_rotation, Phase.ALL).is_empty()
	role_cards[index].get_node("Body/PlayerName").text = "%s: %s%s" % [TeamSystem.slot_name(index), role.display_name, " *" if differs else ""]
	if index < template_options.size():
		var picker := template_options[index]
		picker.set_block_signals(true)
		picker.select(0)
		for choice_index in range(TEMPLATE_CHOICES.size()):
			if TEMPLATE_CHOICES[choice_index][1] == role.id and role.id != "":
				picker.select(choice_index)
		picker.set_block_signals(false)

func _on_role_mode_toggled(enabled: bool) -> void:
	editing_role = enabled
	var system: TeamSystem = draft if draft != null else selected_system
	if system != null:
		_refresh_controls_from_system(system)

func _on_template_selected(choice_index: int, index: int) -> void:
	if draft == null or choice_index <= 0:
		return
	draft.use_template(index, TEMPLATE_CHOICES[choice_index][1])
	_refresh_controls_from_system(draft)
	status.text = "%s now plays the %s template." % [TeamSystem.slot_name(index), TEMPLATE_CHOICES[choice_index][0]]

func _on_reset_rotation_pressed(index: int) -> void:
	if draft == null:
		return
	draft.clear_rotation_changes(index, selected_rotation)
	_refresh_controls_from_system(draft)

func _is_locked(index: int, key: String) -> bool:
	if editing_role:
		return false
	var physical_position := ((index + selected_rotation - 1) % 6) + 1
	return key == "block" and not _is_front_court(physical_position)

func _lock_message(_index: int, key: String) -> String:
	if key == "block":
		return "Block is only available to front-court players in this rotation."
	return "This responsibility is locked."

func _refresh_constraints() -> void:
	for player_index in range(role_controls.size()):
		var controls: Dictionary = role_controls[player_index]
		var physical_position := ((player_index + selected_rotation - 1) % 6) + 1
		for key in ROLE_KEYS + ["backup_setter", "preparation"]:
			controls[key].disabled = not editing
		controls["backup_setter"].visible = not controls["set"].button_pressed
		controls["preparation"].visible = not controls["receive"].button_pressed
		var block_locked := not editing_role and not _is_front_court(physical_position)
		controls["block"].modulate = Color(0.55, 0.55, 0.55, 1.0) if block_locked else Color.WHITE
		controls["block"].tooltip_text = _lock_message(0, "block") if block_locked else ""
		if player_index < template_options.size():
			template_options[player_index].disabled = not editing
			reset_buttons[player_index].disabled = not editing or editing_role or draft == null \
				or draft.overridden_fields(player_index, selected_rotation, Phase.ALL).is_empty()

func _is_front_court(physical_position: int) -> bool:
	return physical_position >= 2 and physical_position <= 4

func _reject(control: Control, message: String) -> void:
	control.tooltip_text = message
	control.grab_focus()
	status.text = message

func _check_system() -> void:
	if draft == null:
		return
	_write_controls_to_draft()
	var findings := Validator.validate(draft)
	validation_results.clear()
	if findings.is_empty():
		validation_results.append_text("[color=#a6e3a1]No advice for this System. Unusual systems are allowed.[/color]")
		return
	for finding in findings:
		validation_results.append_text("[color=#ffd36c][b]Rotation %d - %s[/b][/color] %s\n" % [finding.rotation, finding.area, finding.message])

func _on_rotation_pressed(button: Button) -> void:
	_set_rotation(rotation_buttons.find(button) + 1)

func _set_rotation(new_rotation: int) -> void:
	selected_rotation = wrapi(new_rotation - 1, 0, 6) + 1
	if draft != null:
		_refresh_controls_from_system(draft)
	elif selected_system != null:
		_refresh_controls_from_system(selected_system)
	_refresh_rotation()

func _refresh_rotation() -> void:
	_refresh_positions()
	for index in range(rotation_buttons.size()):
		rotation_buttons[index].button_pressed = index + 1 == selected_rotation
	for index in range(role_cards.size()):
		var physical := ((index + selected_rotation - 1) % 6)
		var normalized: Vector2 = ROTATION_POSITIONS[physical]
		var court := role_cards[index].get_parent()
		role_cards[index].position = Vector2(normalized.x * court.size.x - role_cards[index].size.x * 0.5, normalized.y * court.size.y - role_cards[index].size.y * 0.5)

## G4.2: the Positions tab. Built here rather than in the scene, as a working placeholder
## (decision 2): a rotation choice, a plan of the court and a row of numbers per player.
func _build_positions_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Positions"
	editor_tabs.add_child(tab)
	var heading := Label.new()
	heading.text = "Positions"
	heading.add_theme_font_size_override("font_size", 22)
	tab.add_child(heading)
	var explanation := Label.new()
	explanation.text = "Serving formation: where your players stand as your server hits, in metres from the net and across the court (+ is your left). They must stay in rotation order (rule 7.4); the server stands behind the end line. Check warns about a formation that screens the serve (rule 12.5)."
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(explanation)
	var bar := HBoxContainer.new()
	tab.add_child(bar)
	var rotation_label := Label.new()
	rotation_label.text = "Rotation"
	bar.add_child(rotation_label)
	formation_rotation = OptionButton.new()
	formation_rotation.name = "FormationRotation"
	for rotation in range(1, 7):
		formation_rotation.add_item("Rotation %d" % rotation)
	formation_rotation.item_selected.connect(func(index: int) -> void: _set_rotation(index + 1))
	bar.add_child(formation_rotation)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(body)
	formation_court = FormationCourt.new()
	formation_court.custom_minimum_size = Vector2(300, 330)
	body.add_child(formation_court)
	var grid := GridContainer.new()
	grid.name = "FormationGrid"
	grid.columns = 4
	body.add_child(grid)
	for title in ["Player", "From net (m)", "Across (m)", ""]:
		var label := Label.new()
		label.text = title
		grid.add_child(label)
	for position in TeamSystem.SERVING_POSITIONS:
		var who := Label.new()
		grid.add_child(who)
		var x := _spot_spin(TeamSystem.SERVING_SPOT_LIMITS.position.x, TeamSystem.SERVING_SPOT_LIMITS.end.x)
		x.value_changed.connect(_on_serving_spot_changed.bind(position))
		grid.add_child(x)
		var z := _spot_spin(TeamSystem.SERVING_SPOT_LIMITS.position.y, TeamSystem.SERVING_SPOT_LIMITS.end.y)
		z.value_changed.connect(_on_serving_spot_changed.bind(position))
		grid.add_child(z)
		var reset := Button.new()
		reset.text = "Default"
		reset.tooltip_text = "Put this player back on the usual spot for the serve."
		reset.pressed.connect(_on_serving_spot_reset.bind(position))
		grid.add_child(reset)
		formation_rows[position] = {"x": x, "z": z, "reset": reset, "who": who}
	var target_label := Label.new()
	target_label.text = "Setter target (all rotations)"
	target_label.tooltip_text = "Where the setter sets from, and the team passes to."
	grid.add_child(target_label)
	setter_target_x = _spot_spin(TeamSystem.SETTER_TARGET_LIMITS.position.x, TeamSystem.SETTER_TARGET_LIMITS.end.x)
	setter_target_x.value_changed.connect(_on_setter_target_changed)
	grid.add_child(setter_target_x)
	setter_target_z = _spot_spin(TeamSystem.SETTER_TARGET_LIMITS.position.y, TeamSystem.SETTER_TARGET_LIMITS.end.y)
	setter_target_z.value_changed.connect(_on_setter_target_changed)
	grid.add_child(setter_target_z)
	grid.add_child(Control.new())

func _spot_spin(low: float, high: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	# 0.05 m: every default spot is a whole number of steps, so showing it changes nothing.
	spin.step = 0.05
	spin.custom_minimum_size = Vector2(110, 0)
	return spin

## Shows the shown system's formation for the selected rotation and the setter target.
func _refresh_positions() -> void:
	if formation_court == null:
		return
	var system: TeamSystem = draft if draft != null else selected_system
	formation_rotation.set_block_signals(true)
	formation_rotation.select(selected_rotation - 1)
	formation_rotation.set_block_signals(false)
	for position in formation_rows:
		var row: Dictionary = formation_rows[position]
		var spot := system.serving_spot(selected_rotation, position) if system != null else TeamSystem.default_serving_spot(position)
		var moved := system != null and not spot.is_equal_approx(TeamSystem.default_serving_spot(position))
		row["who"].text = "%d: %s%s" % [position, TeamSystem.slot_name(posmod(position - selected_rotation, 6)), " *" if moved else ""]
		for axis in ["x", "z"]:
			var spin: SpinBox = row[axis]
			spin.set_block_signals(true)
			spin.value = spot.x if axis == "x" else spot.z
			spin.editable = editing and draft != null
			spin.set_block_signals(false)
		row["reset"].disabled = not editing or draft == null or not moved
	var target := system.setter_target() if system != null else RoleTacticalSystem.new().setter_target
	for spin in [setter_target_x, setter_target_z]:
		spin.set_block_signals(true)
		spin.value = target.x if spin == setter_target_x else target.z
		spin.editable = editing and draft != null
		spin.set_block_signals(false)
	formation_court.show_formation(system, selected_rotation)

func _on_serving_spot_changed(_value: float, position: int) -> void:
	var row: Dictionary = formation_rows[position]
	_try_edit(SystemPositionEdit.serving_spot(selected_rotation, position, Vector3(row["x"].value, 0.0, row["z"].value)))

func _on_serving_spot_reset(position: int) -> void:
	_try_edit(SystemPositionEdit.reset_serving_spot(selected_rotation, position))

func _on_setter_target_changed(_value: float) -> void:
	_try_edit(SystemPositionEdit.setter_target(Vector3(setter_target_x.value, 0.0, setter_target_z.value)))

## Applies an edit to the draft if the sim allows it; otherwise says why and shows the
## draft as it was.
func _try_edit(edit: SystemPositionEdit) -> String:
	if draft == null:
		return "no draft"
	var problem := edit.apply_to(draft)
	status.text = "Not allowed: %s." % problem if problem != "" else "Positions changed. Save to keep them."
	_refresh_positions()
	return problem

## A plan of one half court for the Positions tab: the net at the top, the team's left on
## the left, each serving-formation spot and the server.
class FormationCourt extends Control:
	var spots := {}
	var shown_rotation := 1
	var server := Vector3.ZERO

	func show_formation(system: TeamSystem, at_rotation: int) -> void:
		shown_rotation = at_rotation
		spots = system.serving_spots(at_rotation) if system != null else {}
		var anchor: Vector3 = CourtCoordinateSystem.ROTATION_ANCHORS[1]
		server = Vector3(9.9, 0.0, clampf(anchor.z, -3.6, 3.6))
		queue_redraw()

	func _to_screen(spot: Vector3, area: Rect2) -> Vector2:
		return area.position + Vector2((4.5 - spot.z) / 9.0 * area.size.x, spot.x / 10.5 * area.size.y)

	func _draw() -> void:
		# Metres to pixels the same both ways: 9 m across, 10.5 m from the net (the server).
		var pixels := minf((size.x - 20.0) / 9.0, (size.y - 20.0) / 10.5)
		var area := Rect2(Vector2(10, 10), Vector2(9.0, 10.5) * pixels)
		var court := Rect2(area.position, Vector2(area.size.x, area.size.y * 9.0 / 10.5))
		draw_rect(court, Color("195b3a"), true)
		draw_rect(court, Color("dcebe2"), false, 2.0)
		draw_line(court.position, Vector2(court.end.x, court.position.y), Color.WHITE, 4.0)
		var attack_y := area.position.y + 3.0 / 10.5 * area.size.y
		draw_line(Vector2(court.position.x, attack_y), Vector2(court.end.x, attack_y), Color(1, 1, 1, 0.55), 1.5)
		var font := ThemeDB.fallback_font
		draw_string(font, court.position + Vector2(6, 18), "NET", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		for position in spots:
			var point := _to_screen(spots[position], area)
			var front := CourtCoordinateSystem.is_front_court(int(position))
			draw_circle(point, 9.0, Color("ffd36c") if front else Color("8ecae6"))
			draw_string(font, point + Vector2(-14, 24), "%d %s" % [position, char(65 + posmod(int(position) - shown_rotation, 6))],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
		var serve_point := _to_screen(server, area)
		draw_circle(serve_point, 9.0, Color("f28482"))
		draw_string(font, serve_point + Vector2(12, 4), "1 %s serves" % char(65 + posmod(1 - shown_rotation, 6)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
