class_name NewCareerScreen
extends Control

## Starting a career (G1): choose men's or women's volleyball and generate the world (in
## the background, so the screen stays responsive), then a nation and a club from its
## leagues, shown with each club's tier and squad strength, then start. Only the club game
## for now; the national-team modes need E6's job market.

signal started(loop: CareerLoop, club_id: String)
signal cancelled

const BACKGROUND := Color(0.07, 0.08, 0.1)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
const START_YEAR := 2026
## World sizes: [name, WorldGenerationSettings.scale]. A bigger world has more clubs and
## fuller leagues, and takes longer to generate and to play each year end.
const WORLD_SIZES := [["Small (quick to start)", 0.1], ["Standard", 0.3], ["Full (slow)", 1.0]]
const DEFAULT_WORLD_SIZE := 1

## The world being generated or picked from.
var world: SimulationWorldState
## Nations to generate (empty for every nation); tests and quick starts use a few.
var nation_ids: Array[String] = []
var seed_value: int = 0
var _gender: OptionButton
## G3's option: every player's ratings visible (off: scouting).
var _all_visible: CheckBox
## G1 (e): Easy, Normal or Hard (Difficulty.Level as the item ids).
var _difficulty: OptionButton
var _size: OptionButton
var _seed: SpinBox
var _generate: Button
var _status: Label
var _nation: OptionButton
var _clubs: Tree
var _start: Button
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
	column.add_child(_label("New career", 28, TEXT))
	var world_row := HBoxContainer.new()
	world_row.add_theme_constant_override("separation", 12)
	column.add_child(world_row)
	world_row.add_child(_label("Volleyball", 16, DIM))
	_gender = OptionButton.new()
	_gender.add_item("Men's", RulesProfile.Gender.MEN)
	_gender.add_item("Women's", RulesProfile.Gender.WOMEN)
	world_row.add_child(_gender)
	world_row.add_child(_label("World", 16, DIM))
	_size = OptionButton.new()
	for entry in WORLD_SIZES:
		_size.add_item(str(entry[0]))
	_size.select(DEFAULT_WORLD_SIZE)
	world_row.add_child(_size)
	world_row.add_child(_label("World seed", 16, DIM))
	_seed = SpinBox.new()
	_seed.min_value = 1
	_seed.max_value = 999999
	_seed.value = 1 + int(Time.get_unix_time_from_system()) % 999999
	world_row.add_child(_seed)
	_generate = _button("Generate world", generate, world_row)
	_all_visible = CheckBox.new()
	_all_visible.text = "Show every player's ratings"
	_all_visible.tooltip_text = "Off: you know other clubs' players from what your staff count in the matches they watch"
	world_row.add_child(_all_visible)
	_status = _label("Generate a world to choose your club.", 15, HIGHLIGHT)
	column.add_child(_status)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 12)
	column.add_child(pick_row)
	pick_row.add_child(_label("Nation", 16, DIM))
	_nation = OptionButton.new()
	_nation.custom_minimum_size = Vector2(320, 0)
	_nation.item_selected.connect(func(_index: int) -> void: _show_clubs())
	pick_row.add_child(_nation)
	pick_row.add_child(_label("Difficulty", 16, DIM))
	_difficulty = OptionButton.new()
	for level in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		_difficulty.add_item(Difficulty.name_of(level), level)
	_difficulty.select(_difficulty.get_item_index(Difficulty.Level.NORMAL))
	_difficulty.tooltip_text = "Your club's starting money and how patient the board is with you. Matches play the same."
	pick_row.add_child(_difficulty)
	_clubs = Tree.new()
	_clubs.columns = 4
	_clubs.hide_root = true
	_clubs.column_titles_visible = true
	for column_index in range(4):
		_clubs.set_column_title(column_index, ["Club", "League", "Squad strength", "Budget"][column_index])
	_clubs.set_column_expand(0, true)
	_clubs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clubs.item_selected.connect(func() -> void: _start.disabled = false)
	column.add_child(_clubs)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_button("Back", func() -> void: cancelled.emit(), footer)
	_start = _button("Start career", start, footer)
	_start.disabled = true

## Generates the world on a thread; the nation list fills in when it is done.
func generate() -> void:
	if _thread != null:
		return
	_generate.disabled = true
	_start.disabled = true
	_status.text = "Generating the world… (a few seconds; longer for a bigger world)"
	seed_value = int(_seed.value)
	var gender := _gender.get_selected_id()
	var scale := float(WORLD_SIZES[_size.selected][1])
	_thread = Thread.new()
	_thread.start(func() -> SimulationWorldState: return make_world(seed_value, gender, nation_ids, scale))

## The world for a new career (no scene tree, so it can run on a thread).
static func make_world(world_seed: int, gender: int, nations: Array[String],
		scale: float = WorldGenerationSettings.DEFAULT_SCALE) -> SimulationWorldState:
	var settings := WorldGenerationSettings.new()
	settings.nation_ids.assign(nations)
	settings.scale = scale
	settings.gender = gender as RulesProfile.Gender
	var generated := SimulationWorldState.new()
	generated.generation_settings = settings
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	SimulationDirector.new().generate_game_world(generated, rng)
	return generated

## Generates the world on this thread (tests; the button uses `generate`).
func generate_now() -> void:
	seed_value = int(_seed.value)
	_world_ready(make_world(seed_value, _gender.get_selected_id(), nation_ids, float(WORLD_SIZES[_size.selected][1])))

func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		var generated: SimulationWorldState = _thread.wait_to_finish()
		_thread = null
		if not _starting.is_empty():
			var started_loop: CareerLoop = _starting[0]
			var started_club := str(_starting[1])
			_starting = []
			started.emit(started_loop, started_club)
			return
		_world_ready(generated)

func _world_ready(generated: SimulationWorldState) -> void:
	world = generated
	_generate.disabled = false
	_status.text = "%d nations, %d clubs. Choose your nation and club." % [world.leagues_by_nation.size(), world.clubs.size()]
	_nation.clear()
	var named: Array = []
	for nation_id in world.leagues_by_nation:
		var nation := world.nations.get_nation(nation_id) if world.nations != null else null
		named.append([nation.name if nation != null else nation_id, nation_id])
	named.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	for pair in named:
		_nation.add_item(str(pair[0]))
		_nation.set_item_metadata(_nation.item_count - 1, pair[1])
	if _nation.item_count > 0:
		_nation.select(0)
	_show_clubs()

## The chosen nation's clubs, league by league, strongest squads first.
func _show_clubs() -> void:
	_clubs.clear()
	_start.disabled = true
	if world == null or _nation.selected < 0:
		return
	var root := _clubs.create_item()
	for league in world.leagues_by_nation.get(str(_nation.get_item_metadata(_nation.selected)), []):
		var clubs: Array = league.clubs.duplicate()
		clubs.sort_custom(func(a: ClubData, b: ClubData) -> bool: return squad_strength(a) > squad_strength(b))
		for club in clubs:
			var item := _clubs.create_item(root)
			item.set_text(0, club.name)
			item.set_text(1, league.format.display_name)
			item.set_text(2, "%.1f" % squad_strength(club))
			item.set_text(3, "%.0f" % club.budget)
			item.set_metadata(0, club.id)

## The mean overall of a club's best twelve.
static func squad_strength(club: ClubData) -> float:
	var ratings: Array = (club.team.court_players + club.team.bench_players).map(func(a: AthleteData) -> float: return a.overall())
	ratings.sort()
	ratings.reverse()
	var best: Array = ratings.slice(0, 12)
	return best.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / maxf(best.size(), 1.0)

## Selects a difficulty (Difficulty.Level; tests and quick starts).
func choose_difficulty(level: int) -> void:
	_difficulty.select(_difficulty.get_item_index(level))

## Selects a club by id (tests and quick starts).
func choose(club_id: String) -> bool:
	var club: ClubData = null
	for each in world.clubs:
		if each.id == club_id:
			club = each
	if club == null:
		return false
	for index in range(_nation.item_count):
		if str(_nation.get_item_metadata(index)) == club.nation_id:
			_nation.select(index)
	_show_clubs()
	var item := _clubs.get_root().get_first_child()
	while item != null:
		if str(item.get_metadata(0)) == club_id:
			item.select(0)
			return true
		item = item.get_next()
	return false

## Starts the career at the chosen club: the calendar from 1 July, its matches played in
## full detail so they can be watched. Setting the season up takes a few seconds in a big
## world, so the game does it on a thread (`threaded`); tests do it right away.
func start() -> void:
	var item := _clubs.get_selected()
	if world == null or item == null or _thread != null:
		return
	var club_id := str(item.get_metadata(0))
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = true
	loop.scouting.ratings_visible = _all_visible.button_pressed
	loop.difficulty = _difficulty.get_selected_id()
	if not threaded:
		loop.start(world, [club_id], START_YEAR, seed_value)
		started.emit(loop, club_id)
		return
	_start.disabled = true
	_generate.disabled = true
	_status.text = "Setting up your first season…"
	_starting = [loop, club_id]
	_thread = Thread.new()
	var chosen_world := world
	var career_seed := seed_value
	_thread.start(func() -> SimulationWorldState:
		loop.start(chosen_world, [club_id], START_YEAR, career_seed)
		return null)

## Whether generating and starting run on threads (the game) or right away (tests).
var threaded: bool = false
## [loop, club id] while a career is being set up on the thread.
var _starting: Array = []

func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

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
