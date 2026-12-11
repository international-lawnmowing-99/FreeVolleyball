extends SceneTree

## Run by system/template_editing_test.gd in a separate Godot process: drives the legacy
## system editor scene (M5i role mode, rotation exceptions, reset, template picker, G4.2's
## Positions tab),
## which needs a running scene tree. Prints EDITOR_CHECK_FAILED lines and exits non-zero
## on any failed check.

const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")
const EDITOR_SCENE := "res://Scenes/ManagementScene/Roles/SystemEditor.tscn"

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_role_mode_edits_the_role()
	_rotation_mode_makes_an_exception_and_resets_it()
	_template_picker_and_default_systems()
	_career_mode_hands_back_plain_data()
	_positions_tab_edits_through_checked_commands()
	print("EDITOR_PROBE_DONE")
	quit(0 if _failures == 0 else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		print("EDITOR_CHECK_FAILED: %s" % message)

func _editor() -> Node:
	var editor: Node = (load(EDITOR_SCENE) as PackedScene).instantiate()
	root.add_child(editor)
	editor.library = SystemLibrary.new()
	editor._new_system()
	return editor

func _role_mode_edits_the_role() -> void:
	var editor := _editor()
	editor.role_mode_toggle.button_pressed = true
	_check(editor.editing_role, "role mode is on")
	# Player A sets, blocks and defends: allowed together in role mode.
	for key in ["set", "block", "defend"]:
		editor.role_controls[0][key].button_pressed = true
	var draft: TeamSystem = editor.draft
	var role := draft.role_for_slot(0)
	_check(role.set_priority == Role.SetPriority.PRIMARY, "player A sets")
	_check(role.block_lane != Role.Lane.NONE and role.defensive_slot != Role.DefensiveSlot.NONE, "player A blocks and defends")
	_check(draft.exceptions.is_empty(), "no per-rotation exceptions in role mode")
	editor.queue_free()

func _rotation_mode_makes_an_exception_and_resets_it() -> void:
	var editor := _editor()
	editor._set_rotation(2)
	editor.role_controls[1]["receive"].button_pressed = true
	var draft: TeamSystem = editor.draft
	_check(draft.exceptions.size() == 1 and draft.exceptions[0].rotations == [2], "one exception, for rotation 2")
	_check(str(editor.role_cards[1].get_node("Body/PlayerName").text).ends_with("*"), "card marked as different here")
	_check(not editor.reset_buttons[1].disabled, "reset is available")
	editor._on_reset_rotation_pressed(1)
	_check(draft.exceptions.is_empty(), "reset removes the exception")
	_check(not editor.role_controls[1]["receive"].button_pressed, "the toggle follows")
	# Player F stands in position 1 in rotation 2: no block from the back row.
	editor.role_controls[5]["block"].button_pressed = true
	_check(not editor.role_controls[5]["block"].button_pressed, "back-row block refused")
	editor.queue_free()

func _template_picker_and_default_systems() -> void:
	var editor := _editor()
	editor._on_template_selected(4, 2)
	var draft: TeamSystem = editor.draft
	_check(draft.role_for_slot(2).id == RoleTemplates.MIDDLE_ID, "player C plays the middle template")
	_check(str(editor.role_cards[2].get_node("Body/PlayerName").text).contains(RoleTemplates.middle().display_name), "card shows the role")
	_check(editor.template_options[2].selected == 4, "picker shows the template")
	var defaults: Array = editor.default_systems.map(func(system): return system.id)
	_check(defaults.has(RoleTemplates.SIX_TWO_ID) and defaults.has(RoleTemplates.FOUR_TWO_ID), "6-2 and 4-2 offered: %s" % str(defaults))
	editor.queue_free()

## G4: opened on a career's playbook, the editor never writes a team or a file: a save
## comes back as plain data for the career to check.
func _career_mode_hands_back_plain_data() -> void:
	var editor: Node = (load(EDITOR_SCENE) as PackedScene).instantiate()
	root.add_child(editor)
	var ours := RoleTemplates.four_two_system()
	ours.id = "custom-1"
	ours.display_name = "Our 4-2"
	var playbook: Array[TeamSystem] = [ours]
	editor.open_for_playbook(playbook, "custom-1")
	_check(not editor.use_button.visible, "no Use button: the Tactics tab chooses")
	var saved: Array = []
	editor.system_saved.connect(func(data: Dictionary) -> void: saved.append(data))
	editor._edit_selected()
	editor.system_name.text = "Our 4-2, revised"
	editor._save_system()
	_check(saved.size() == 1, "one save handed back")
	if saved.size() == 1:
		_check(str(saved[0]["id"]) == "custom-1" and str(saved[0]["name"]) == "Our 4-2, revised", "the edited system, same id: %s" % str(saved[0]["name"]))
		_check(TeamSystem.problem_with(saved[0]) == "", "a system the career accepts")
	_check(editor.library.systems.size() == 1 and editor.library.systems[0].display_name == "Our 4-2", "the editor's copy isn't changed until the career answers")
	editor.set_playbook([TeamSystem.from_dict(saved[0])] as Array[TeamSystem], "custom-1")
	editor.show_saved("")
	_check(str(editor.status.text).begins_with("Saved"), "the career's answer shows")
	editor._new_system()
	editor._save_system()
	_check(saved.size() == 2 and str(saved[1]["id"]) != "custom-1", "a new system has its own id")
	editor.queue_free()

## G4.2: the Positions tab's numbers become SystemPositionEdits: a legal move changes the
## draft, an illegal one is refused with the sim's reason and changes nothing, and a save
## hands the formation back with the system.
func _positions_tab_edits_through_checked_commands() -> void:
	var editor := _editor()
	editor.editor_tabs.current_tab = editor.POSITIONS_TAB
	editor._set_rotation(2)
	var draft: TeamSystem = editor.draft
	var row: Dictionary = editor.formation_rows[4]
	row["x"].value = 2.5
	_check(draft.serving_spot(2, 4).is_equal_approx(Vector3(2.5, 0.0, 2.05)), "position 4 moved back in rotation 2: %s" % str(draft.serving_spot(2, 4)))
	_check(draft.serving_spot(1, 4).is_equal_approx(TeamSystem.default_serving_spot(4)), "rotation 1 untouched")
	_check(str(row["who"].text).ends_with("*"), "the moved player marked")
	var before := draft.to_dict()
	editor.formation_rows[5]["x"].value = 2.0  # position 5 in front of position 4: an overlap
	_check(draft.to_dict() == before, "an overlap changes nothing")
	_check(str(editor.status.text).begins_with("Not allowed") and str(editor.status.text).contains("rule 7.4.1"), "the reason shows: %s" % editor.status.text)
	_check(is_equal_approx(editor.formation_rows[5]["x"].value, 7.5), "the number goes back")
	editor.setter_target_x.value = 2.2
	_check(is_equal_approx(draft.setter_target().x, 2.2), "setter target moved")
	row["reset"].pressed.emit()
	_check(draft.serving_spot(2, 4).is_equal_approx(TeamSystem.default_serving_spot(4)), "reset puts the player back")
	editor.career_mode = true
	var saved: Array = []
	editor.system_saved.connect(func(data: Dictionary) -> void: saved.append(data))
	row["z"].value = 2.5
	editor._save_system()
	_check(saved.size() == 1 and saved[0].has("serving_formation") and saved[0].has("setter_target"), "the save carries the positions")
	if saved.size() == 1:
		_check(TeamSystem.problem_with(saved[0]) == "", "a system the career accepts")
	editor.queue_free()
