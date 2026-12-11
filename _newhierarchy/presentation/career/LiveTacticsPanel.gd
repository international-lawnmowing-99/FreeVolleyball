class_name LiveTacticsPanel
extends VBoxContainer

## R6.1: the live screen's tactics panel, after the legacy `TeamTacticsUI` (its Serve,
## Receive, Set, Attack and Block pages): the system the team plays (chosen before the
## match, so shown, not changed), then a page per phase with every in-match tactic the
## match takes (`MatchCommand.TACTIC_RANGES`, the serve weights, the receive priorities),
## each at the match's current value. "Apply" sends one TACTIC_CHANGE per setting moved;
## they hold for the rest of the match on its own strategy copy, so the club's saved
## tactics stay as they are. Calls go to `send` (see LiveLineupPanel), and the outcome to `say`.

const DIM := LiveLineupPanel.DIM
const TEXT := LiveLineupPanel.TEXT
## The pages, in the legacy order, and the tactic keys on each ("receive" is the receive
## priorities, one per player on court).
const PAGES := {
	"Serve": ["serve_target:target_weakest_receiver", "serve_target:target_libero", "serve_target:target_strongest_receiver",
		"serve_target:target_middle_attacker", "serve_target:target_deep_middle", "serve_target:target_short_zone",
		"serve_target:target_seam", "serve_type:underarm", "serve_type:float", "serve_type:jump",
		"serve_aggression:safety", "serve_aggression:moderate", "serve_aggression:aggressive"],
	"Receive": ["receive"],
	"Set": ["set_distribution_preference", "prefer_front_court_sets", "prefer_back_court_sets", "prefer_middle_sets",
		"prefer_outside_sets", "setter_chase"],
	"Attack": ["dog_shot_rate"],
	"Block": ["block_commit_tendency"],
}
## What each tactic is called on screen.
const TACTIC_NAMES := {
	"block_commit_tendency": "Block commitment", "set_distribution_preference": "Feed the best hitter",
	"prefer_front_court_sets": "Front-court sets", "prefer_back_court_sets": "Back-row sets",
	"prefer_middle_sets": "Middle sets", "prefer_outside_sets": "Outside sets", "dog_shot_rate": "Dog shot", "setter_chase": "Setter chases",
	# G4.1: the serve editor (MatchCommand.SERVE_WEIGHT_GROUPS): how often each choice is made.
	"serve_target:target_weakest_receiver": "Serve at: weakest receiver", "serve_target:target_libero": "Serve at: the libero",
	"serve_target:target_strongest_receiver": "Serve at: strongest receiver", "serve_target:target_middle_attacker": "Serve at: middle attacker",
	"serve_target:target_deep_middle": "Serve at: deep middle", "serve_target:target_short_zone": "Serve at: short",
	"serve_target:target_seam": "Serve at: the seams", "serve_type:underarm": "Serve: underarm", "serve_type:float": "Serve: float",
	"serve_type:jump": "Serve: jump", "serve_aggression:safety": "Serve: safe", "serve_aggression:moderate": "Serve: moderate",
	"serve_aggression:aggressive": "Serve: aggressive",
}
## G4.1: the receive priorities (PlayerRoleDefinition.ReceivePriority order).
const RECEIVE_PRIORITY_NAMES: Array[String] = ["Doesn't receive", "Secondary receiver", "Primary receiver"]

var sim: MatchSimulation
var slot: String = ""
var send: Callable
## Shows a line in the screen's status (the outcome of an Apply).
var say: Callable
var pages: TabContainer
var _system: Label
## Tactic key -> its slider, and the value it showed when last read from the match.
var sliders: Dictionary = {}
var _shown: Dictionary = {}
var _value_labels: Dictionary = {}
var _receive_rows: VBoxContainer
## Athlete key -> its receive-priority choice, and the priority last read from the match.
var receive_choices: Dictionary = {}
var _receive_shown: Dictionary = {}
var _apply_buttons: Array[Button] = []

func _init() -> void:
	add_theme_constant_override("separation", 6)
	_system = LiveLineupPanel._label("", 14, TEXT)
	_system.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_system)
	pages = TabContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(pages)
	for page_name in PAGES:
		var page := VBoxContainer.new()
		page.name = page_name
		page.add_theme_constant_override("separation", 4)
		pages.add_child(page)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 2)
		page.add_child(rows)
		for key in PAGES[page_name]:
			if key == "receive":
				_receive_rows = rows
				continue
			rows.add_child(_slider_row(key))
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 6)
		page.add_child(buttons)
		var apply := Button.new()
		apply.text = "Apply"
		apply.tooltip_text = "Change the settings moved on this page for the rest of the match"
		apply.pressed.connect(apply_page.bind(page_name))
		buttons.add_child(apply)
		_apply_buttons.append(apply)
		var reset := Button.new()
		reset.text = "Reset"
		reset.tooltip_text = "Back to the match's current settings"
		reset.pressed.connect(func() -> void:
			_read_sliders(true)
			_read_receivers(true))
		buttons.add_child(reset)
	if _receive_rows != null:
		_receive_rows.get_parent().move_child(_receive_rows, 0)

func show_match(match_sim: MatchSimulation, team_slot: String) -> void:
	sim = match_sim
	slot = team_slot
	_shown.clear()
	receive_choices.clear()
	_receive_shown.clear()
	refresh()

## Re-reads the match. A setting the manager has moved but not applied keeps its place.
func refresh() -> void:
	if sim == null:
		return
	var data := sim.match_data_for_slot(slot)
	var system := RoleResolver.system_for(data)
	_system.text = "System: %s (set before the match; edit systems on the Tactics tab between matches)" % (
		system.display_name if system != null else "?")
	_read_sliders(false)
	_read_receivers(false)
	for button in _apply_buttons:
		button.disabled = sim.match_over

## Sends a TACTIC_CHANGE for every setting on the page that differs from the match's (or
## from a change already called for the next rally).
func apply_page(page_name: String) -> void:
	if sim == null or not send.is_valid():
		return
	var data := sim.match_data_for_slot(slot)
	# Read every change first: each accepted call refreshes the panel.
	var calls: Array[MatchCommand] = []
	for key in PAGES[page_name]:
		if key == "receive":
			for athlete_key in receive_choices:
				var choice: OptionButton = receive_choices[athlete_key]
				var athlete := data.find_athlete(athlete_key)
				if athlete != null and choice.selected != int(_receive_shown.get(athlete_key, -1)):
					calls.append(MatchCommand.tactic_change(slot, MatchCommand.RECEIVE_PRIORITY + ":" + athlete_key,
						choice.selected, "manager"))
			continue
		var slider: HSlider = sliders[key]
		if not is_equal_approx(slider.value, current_value(key)):
			calls.append(MatchCommand.tactic_change(slot, key, slider.value, "manager"))
	var changed := 0
	var problems := PackedStringArray()
	for command in calls:
		var problem: String = send.call(command.to_dict(), "")
		if problem == "":
			changed += 1
		else:
			problems.append(problem)
	_report(changed, problems)

## A tactic's value as the next rally will play it: a change already called for it, or the
## match's own.
func current_value(key: String) -> float:
	var called: Variant = _called(key)
	return float(called) if called != null else tactic_value(sim.match_data_for_slot(slot).strategy, key)

## The value of the last TACTIC_CHANGE called for `key` and not yet applied, or null.
func _called(key: String) -> Variant:
	var value: Variant = null
	for command in sim.command_queue.pending:
		if command.team_slot == slot and command.type == MatchCommand.Type.TACTIC_CHANGE and command.tactic_key == key:
			value = command.tactic_value
	return value

## Points the slider of `key` at `value` (as if the manager moved it).
func set_slider(key: String, value: float) -> void:
	(sliders[key] as HSlider).value = value

func _report(changed: int, problems: PackedStringArray) -> void:
	var text := "Nothing to change." if changed == 0 and problems.is_empty() else \
		"%d setting%s changed for the rest of the match." % [changed, "" if changed == 1 else "s"]
	if not problems.is_empty():
		text += " Refused: " + "; ".join(problems)
	if say.is_valid():
		say.call(text)

func _slider_row(key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var name_label := LiveLineupPanel._label(str(TACTIC_NAMES.get(key, key.capitalize())), 13, DIM)
	name_label.custom_minimum_size = Vector2(190, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	var bounds: Vector2 = MatchCommand.tactic_range(key)
	slider.min_value = bounds.x
	slider.max_value = bounds.y
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label := LiveLineupPanel._label("", 13, TEXT)
	value_label.custom_minimum_size = Vector2(44, 0)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = "%.2f" % value
		var moved := _shown.has(key) and not is_equal_approx(value, float(_shown[key]))
		value_label.add_theme_color_override("font_color", LiveMatchView.HIGHLIGHT if moved else TEXT))
	sliders[key] = slider
	_value_labels[key] = value_label
	return row

## Sets each slider to the match's value, unless the manager has moved it (or `all`).
func _read_sliders(all: bool) -> void:
	if sim == null:
		return
	for key in sliders:
		var slider: HSlider = sliders[key]
		var current := current_value(key)
		var untouched := not _shown.has(key) or is_equal_approx(slider.value, float(_shown[key]))
		_shown[key] = current
		if all or untouched:
			slider.value = current
		slider.value_changed.emit(slider.value)

## One row per player on court with their part in serve receive now. A choice the manager
## changed but didn't apply is kept while the player stays on court.
func _read_receivers(all: bool) -> void:
	if sim == null or _receive_rows == null:
		return
	var data := sim.match_data_for_slot(slot)
	var kept := {}
	for athlete_key in receive_choices:
		var choice: OptionButton = receive_choices[athlete_key]
		if not all and choice.selected != int(_receive_shown.get(athlete_key, -1)):
			kept[athlete_key] = choice.selected
	LiveLineupPanel._clear(_receive_rows)
	receive_choices.clear()
	_receive_shown.clear()
	for i in range(data.court_players.size()):
		var athlete: AthleteData = data.court_players[i]
		var athlete_key := MatchStatsRecorder.athlete_key(athlete)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_label := LiveLineupPanel._label("P%d  %s (%s)" % [i + 1, LiveLineupPanel.short_name(athlete),
			LiveLineupPanel.role_name(data, athlete)], 13, DIM)
		name_label.custom_minimum_size = Vector2(250, 0)
		row.add_child(name_label)
		var choice := OptionButton.new()
		for priority_name in RECEIVE_PRIORITY_NAMES:
			choice.add_item(priority_name)
		var current := receive_priority(data, athlete)
		var called: Variant = _called(MatchCommand.RECEIVE_PRIORITY + ":" + athlete_key)
		if called != null:
			current = int(called)
		choice.select(int(kept.get(athlete_key, current)))
		row.add_child(choice)
		_receive_rows.add_child(row)
		receive_choices[athlete_key] = choice
		_receive_shown[athlete_key] = current

## A player's part in serve receive in the match now: the manager's in-match choice if any,
## else what their role asks in this rotation.
static func receive_priority(data: TeamMatchData, athlete: AthleteData) -> int:
	return int(RoleResolver.behaviours_for(data, athlete, PlayerRoleException.Phase.RECEIVE).receive_priority)

## A tactic's value in a match's strategy; a serve weight is the one set, or the default.
static func tactic_value(strategy: TeamStrategy, key: String) -> float:
	if not key.contains(":"):
		return float(strategy.get(key))
	var group := key.get_slice(":", 0)
	var name := key.get_slice(":", 1)
	var configured: Dictionary = strategy.serving_strategies
	match group:
		"serve_type":
			configured = strategy.serving_strategies.get("serve_types", {})
		"serve_aggression":
			configured = strategy.serving_strategies.get("aggression", {})
	return float(configured.get(name, (MatchCommand.SERVE_WEIGHT_GROUPS[group] as Dictionary)[name]))
