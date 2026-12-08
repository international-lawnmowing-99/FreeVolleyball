class_name OneOffScreen
extends Control

## The one-off game (G0, decision 58): generate a world (in the background), choose clubs or
## national teams, pick each side by nation and team or at random (every nation as likely,
## OneOffGame.random_key), compare the two teams' evaluations, choose the side to coach (or
## just watch), and play. GameMain then shows the match live. It only reads the world and
## asks OneOffGame for the match (AGENTS.md rule 4).

signal play(sim: MatchSimulation, human_slot: String)
signal cancelled

const BACKGROUND := Color(0.07, 0.08, 0.1)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)

var world: SimulationWorldState
## Nations to generate (empty for every nation); tests use a few.
var nation_ids: Array[String] = []
## Whether the world is generated on a thread (the game) or at once (tests).
var threaded: bool = false
var rng := RandomNumberGenerator.new()
var _gender: OptionButton
var _seed: SpinBox
var _generate: Button
var _status: Label
var _kind: OptionButton
var _sides: Array = []  # per side: {"nation": OptionButton, "team": OptionButton, "evaluation": Label}
var _coach: OptionButton
var _play: Button
var _thread: Thread

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	column.add_child(_label("One-off game", 28, TEXT))
	var world_row := HBoxContainer.new()
	world_row.add_theme_constant_override("separation", 12)
	column.add_child(world_row)
	world_row.add_child(_label("Volleyball", 16, DIM))
	_gender = OptionButton.new()
	_gender.add_item("Men's", RulesProfile.Gender.MEN)
	_gender.add_item("Women's", RulesProfile.Gender.WOMEN)
	world_row.add_child(_gender)
	world_row.add_child(_label("World seed", 16, DIM))
	_seed = SpinBox.new()
	_seed.max_value = 999999
	_seed.value = 1
	world_row.add_child(_seed)
	_generate = _button("Generate the world", generate, world_row)
	_status = _label("Generate a world to pick the teams from.", 14, DIM)
	column.add_child(_status)
	var kind_row := HBoxContainer.new()
	kind_row.add_theme_constant_override("separation", 12)
	column.add_child(kind_row)
	kind_row.add_child(_label("Teams", 16, DIM))
	_kind = OptionButton.new()
	_kind.add_item("Clubs")
	_kind.add_item("National teams")
	_kind.item_selected.connect(func(_index: int) -> void: _fill_nations())
	kind_row.add_child(_kind)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 40)
	column.add_child(sides)
	for title in ["Home", "Away"]:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(420, 0)
		box.add_theme_constant_override("separation", 8)
		sides.add_child(box)
		box.add_child(_label(title, 18, HIGHLIGHT))
		var index := _sides.size()
		var nation := OptionButton.new()
		nation.item_selected.connect(func(_i: int) -> void: _fill_teams(index))
		box.add_child(nation)
		var team := OptionButton.new()
		team.item_selected.connect(func(_i: int) -> void: _show_evaluation(index))
		box.add_child(team)
		_button("Random", func() -> void: pick_random(index), box)
		var evaluation := _label("", 14, TEXT)
		box.add_child(evaluation)
		_sides.append({"nation": nation, "team": team, "evaluation": evaluation})
	var coach_row := HBoxContainer.new()
	coach_row.add_theme_constant_override("separation", 12)
	column.add_child(coach_row)
	coach_row.add_child(_label("You coach", 16, DIM))
	_coach = OptionButton.new()
	_coach.add_item("Home")
	_coach.add_item("Away")
	_coach.add_item("Neither: just watch")
	coach_row.add_child(_coach)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_button("Back", func() -> void: cancelled.emit(), footer)
	_play = _button("Play", start, footer)
	_play.disabled = true

func generate() -> void:
	if _thread != null:
		return
	_generate.disabled = true
	_status.text = "Generating the world…"
	var seed_value := int(_seed.value)
	var gender := _gender.get_selected_id()
	rng.seed = seed_value
	if not threaded:
		_world_ready(NewCareerScreen.make_world(seed_value, gender, nation_ids, WorldGenerationSettings.DEFAULT_SCALE))
		return
	_thread = Thread.new()
	_thread.start(func() -> SimulationWorldState:
		return NewCareerScreen.make_world(seed_value, gender, nation_ids, WorldGenerationSettings.DEFAULT_SCALE))

func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		var generated: SimulationWorldState = _thread.wait_to_finish()
		_thread = null
		_world_ready(generated)

func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

func _world_ready(generated: SimulationWorldState) -> void:
	world = generated
	_generate.disabled = false
	_status.text = "%d nations, %d clubs. Pick two teams, or let chance pick them." % [world.national_team_by_nation.size(), world.clubs.size()]
	_fill_nations()
	pick_random(0)
	pick_random(1)

func kind() -> String:
	return "national" if _kind.selected == 1 else "club"

## The key of the team chosen on a side ("" for none).
func key_of(index: int) -> String:
	var team: OptionButton = _sides[index]["team"]
	return str(team.get_item_metadata(team.selected)) if team.selected >= 0 else ""

## Picks a random team for a side (every nation as likely), never the other side's.
func pick_random(index: int) -> void:
	if world == null:
		return
	var key := OneOffGame.random_key(world, kind(), rng, key_of(1 - index))
	select(index, key)

## Shows `key` on a side: its nation, then the team.
func select(index: int, key: String) -> void:
	var nation := OneOffGame.nation_of(world, key)
	var nations: OptionButton = _sides[index]["nation"]
	for i in range(nations.item_count):
		if str(nations.get_item_metadata(i)) == nation:
			nations.select(i)
	_fill_teams(index)
	var teams: OptionButton = _sides[index]["team"]
	for i in range(teams.item_count):
		if str(teams.get_item_metadata(i)) == key:
			teams.select(i)
	_show_evaluation(index)

func start() -> void:
	var home := key_of(0)
	var away := key_of(1)
	if world == null or home == "" or away == "" or home == away:
		_status.text = "Pick two different teams."
		return
	var human_slot: String = ["a", "b", ""][_coach.selected]
	var sim := OneOffGame.make_match(world, home, away, rng.randi(), human_slot)
	if sim == null:
		_status.text = "Those two can't play each other."
		return
	play.emit(sim, human_slot)

func _fill_nations() -> void:
	if world == null:
		return
	for index in range(_sides.size()):
		var nations: OptionButton = _sides[index]["nation"]
		nations.clear()
		for nation_id in OneOffGame.nations(world, kind()):
			var nation := world.nations.get_nation(nation_id) if world.nations != null else null
			nations.add_item(nation.name if nation != null else nation_id)
			nations.set_item_metadata(nations.item_count - 1, nation_id)
		_fill_teams(index)

func _fill_teams(index: int) -> void:
	var nations: OptionButton = _sides[index]["nation"]
	var teams: OptionButton = _sides[index]["team"]
	teams.clear()
	if nations.selected >= 0:
		for key in OneOffGame.keys(world, kind(), str(nations.get_item_metadata(nations.selected))):
			teams.add_item(OneOffGame.team_for(world, key).team_name)
			teams.set_item_metadata(teams.item_count - 1, key)
	_show_evaluation(index)

func _show_evaluation(index: int) -> void:
	var key := key_of(index)
	var label: Label = _sides[index]["evaluation"]
	_play.disabled = world == null or key_of(0) == "" or key_of(1) == "" or key_of(0) == key_of(1)
	if key == "":
		label.text = ""
		return
	label.text = evaluation_text(OneOffGame.evaluate(OneOffGame.team_for(world, key)))

## A team's evaluation as lines for the screen.
static func evaluation_text(evaluation: Dictionary) -> String:
	return "Starting six: overall %.1f\nServe %.0f   reception %.0f   setting %.0f\nAttack %.0f   block %.0f   height %.2f m\nBest player: %s (%.1f)" % [
		evaluation["overall"], evaluation["serve"], evaluation["reception"], evaluation["set"], evaluation["spike"],
		evaluation["block"], evaluation["height"], evaluation["best"], evaluation["best_overall"]]

static func _button(text: String, action: Callable, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 40)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label
