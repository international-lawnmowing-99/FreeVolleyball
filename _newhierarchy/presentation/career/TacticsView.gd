class_name TacticsView
extends VBoxContainer

## The tactics screen (G4, first part): the manager's playing preferences for the club, as
## sliders and choices. "Apply" sends them to the career as one command (seam 1); the
## career checks them and the team plays them from the next match. The role and system
## editor (Scenes/ManagementScene/Roles) comes into this screen later.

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

func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	add_child(grid)
	for key in CareerLoop.TACTIC_RANGES:
		var bounds: Array = CareerLoop.TACTIC_RANGES[key]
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
	_system = _options(["five_one", "six_two"])
	grid.add_child(_system)
	grid.add_child(_text(""))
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

func show_career(career: CareerLoop, human_club: String) -> void:
	loop = career
	club_id = human_club
	var manager := loop._manager_for(club_id)
	if manager == null:
		return
	for key in _sliders:
		(_sliders[key] as HSlider).value = float(manager.get(key))
		(_values[key] as Label).text = "%.2f" % float(manager.get(key))
	_select(_system, manager.preferred_system)
	_select(_libero, manager.libero_style)
	_double_sub.button_pressed = manager.setter_opposite_double_sub

## The command the screen would send now.
func command() -> Dictionary:
	var values := {}
	for key in _sliders:
		values[key] = (_sliders[key] as HSlider).value
	values["preferred_system"] = _system.get_item_text(_system.selected)
	values["libero_style"] = _libero.get_item_text(_libero.selected)
	values["setter_opposite_double_sub"] = _double_sub.button_pressed
	return {"type": "tactics", "club": club_id, "values": values}

func apply_tactics() -> void:
	if loop == null:
		return
	var problem := loop.submit(command())
	_status.text = "Applied: the team plays this way from the next match." if problem == "" else problem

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
