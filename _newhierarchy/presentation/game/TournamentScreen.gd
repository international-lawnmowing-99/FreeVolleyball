class_name TournamentScreen
extends Control

## The tournament mode (G0, decision 58): generate a world, choose a format (the Olympics, the
## VNL, the Champions League, or a custom one: clubs or national teams, how many, pools, how
## many go through, the knockout's series), choose your team (any of the world's, your team
## from a career save, or none to just watch), and play it through. Other teams' matches are
## played with the quick model; each of yours waits to be watched live (GameMain shows it) or
## played at once. The results so far, and at the end the tables and the bracket, stay in view.
## It only asks TournamentMode to act (AGENTS.md rule 4).

signal watch(sim: MatchSimulation, human_slot: String)
signal cancelled

const BACKGROUND := Color(0.07, 0.08, 0.1)
const TEXT := Color(0.9, 0.92, 0.95)
const DIM := Color(0.6, 0.65, 0.72)
const HIGHLIGHT := Color(1.0, 0.82, 0.3)
## How many of the latest results the running view lists.
const RESULTS_SHOWN := 24

var world: SimulationWorldState
var nation_ids: Array[String] = []
var threaded: bool = false
var tournament: TournamentMode
## The player's match waiting to be played, or {}.
var waiting: Dictionary = {}
## The match being watched, while GameMain shows it.
var watching: MatchSimulation
var _gender: OptionButton
var _seed: SpinBox
var _generate: Button
var _status: Label
var _format: OptionButton
var _custom: HBoxContainer
var _custom_kind: OptionButton
var _teams: SpinBox
var _pools: SpinBox
var _advance: SpinBox
var _best_of: OptionButton
var _whose: OptionButton
var _nation: OptionButton
var _team: OptionButton
var _save: OptionButton
var _start: Button
var _setup: VBoxContainer
var _running: VBoxContainer
var _title: Label
var _report: RichTextLabel
var _play_on: Button
var _watch: Button
var _quick: Button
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
	var page := VBoxContainer.new()
	margin.add_child(page)
	_setup = VBoxContainer.new()
	_setup.add_theme_constant_override("separation", 14)
	page.add_child(_setup)
	_setup.add_child(_label("Tournament", 28, TEXT))
	var world_row := _row(_setup)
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
	_status = _label("Generate a world to take the teams from.", 14, DIM)
	_setup.add_child(_status)
	var format_row := _row(_setup)
	format_row.add_child(_label("Format", 16, DIM))
	_format = OptionButton.new()
	for preset in TournamentMode.PRESETS:
		_format.add_item(TournamentMode.PRESET_NAMES[preset])
		_format.set_item_metadata(_format.item_count - 1, preset)
	_format.item_selected.connect(func(_i: int) -> void: _format_changed())
	format_row.add_child(_format)
	_custom = _row(_setup)
	_custom_kind = OptionButton.new()
	_custom_kind.add_item("National teams")
	_custom_kind.add_item("Clubs")
	_custom_kind.item_selected.connect(func(_i: int) -> void: _fill_nations())
	_custom.add_child(_custom_kind)
	_teams = _spin(_custom, "Teams", TournamentMode.CUSTOM_MIN_TEAMS, TournamentMode.CUSTOM_MAX_TEAMS, 8)
	_pools = _spin(_custom, "Pools", 1, 8, 2)
	_advance = _spin(_custom, "Through per pool", 1, 8, 2)
	_custom.add_child(_label("Knockout", 16, DIM))
	_best_of = OptionButton.new()
	for games in [1, 3, 5]:
		_best_of.add_item("best of %d" % games if games > 1 else "one match")
		_best_of.set_item_metadata(_best_of.item_count - 1, games)
	_custom.add_child(_best_of)
	var team_row := _row(_setup)
	team_row.add_child(_label("Your team", 16, DIM))
	_whose = OptionButton.new()
	_whose.add_item("A team in this world")
	_whose.add_item("Your team from a career save")
	_whose.add_item("None: just watch")
	_whose.item_selected.connect(func(_i: int) -> void: _whose_changed())
	team_row.add_child(_whose)
	_nation = OptionButton.new()
	_nation.item_selected.connect(func(_i: int) -> void: _fill_teams())
	team_row.add_child(_nation)
	_team = OptionButton.new()
	team_row.add_child(_team)
	_save = OptionButton.new()
	for save in CareerSaves.list():
		_save.add_item("%s (%s)" % [save["club_name"], save["date"]])
		_save.set_item_metadata(_save.item_count - 1, save["name"])
	team_row.add_child(_save)
	var footer := _row(_setup)
	footer.alignment = BoxContainer.ALIGNMENT_END
	_button("Back", func() -> void: cancelled.emit(), footer)
	_start = _button("Start", start, footer)
	_start.disabled = true
	_running = VBoxContainer.new()
	_running.add_theme_constant_override("separation", 12)
	_running.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_running.visible = false
	page.add_child(_running)
	_title = _label("", 24, TEXT)
	_running.add_child(_title)
	var actions := _row(_running)
	_play_on = _button("Play on", play_on, actions)
	_watch = _button("Watch your match live", watch_waiting, actions)
	_quick = _button("Play it at once", play_waiting_now, actions)
	_button("Back to the title", func() -> void: cancelled.emit(), actions)
	_report = RichTextLabel.new()
	_report.bbcode_enabled = true
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_running.add_child(_report)
	_format_changed()
	_whose_changed()

func generate() -> void:
	if _thread != null:
		return
	_generate.disabled = true
	_status.text = "Generating the world…"
	var seed_value := int(_seed.value)
	var gender := _gender.get_selected_id()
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
	_start.disabled = false
	_status.text = "%d nations, %d clubs. Choose the format and your team." % [world.national_team_by_nation.size(), world.clubs.size()]
	_fill_nations()

func preset() -> String:
	return str(_format.get_item_metadata(maxi(_format.selected, 0)))

## The kind of team the chosen format takes.
func kind() -> String:
	match preset():
		"champions_league":
			return "club"
		"custom":
			return "club" if _custom_kind.selected == 1 else "national"
	return "national"

## Starts the tournament with the choices made; returns "" or why not.
func start() -> String:
	if world == null:
		return "Generate a world first."
	var options := {"kind": kind(), "teams": int(_teams.value), "pools": int(_pools.value), "advance": int(_advance.value),
		"best_of": int(_best_of.get_item_metadata(maxi(_best_of.selected, 0)))}
	var human := ""
	match _whose.selected:
		0:
			human = str(_team.get_item_metadata(_team.selected)) if _team.selected >= 0 else ""
		1:
			if _save.selected < 0:
				_status.text = "There's no career save to take a team from."
				return _status.text
			var loaded := CareerSaves.load_save(str(_save.get_item_metadata(_save.selected)))
			if loaded.is_empty():
				_status.text = "That save can't be read."
				return _status.text
			var loop: CareerLoop = loaded["loop"]
			options["save_team"] = OneOffGame.team_for(loop.world, "club:" + str(loaded["club"]))
			human = TournamentMode.SAVE_KEY
	tournament = TournamentMode.create(world, preset(), options, human, int(_seed.value))
	if tournament == null:
		_status.text = "There aren't enough teams for that format in this world."
		return _status.text
	_setup.visible = false
	_running.visible = true
	_title.text = tournament.name()
	waiting = {}
	refresh()
	return ""

## Plays everything up to your next match (or to the end).
func play_on() -> void:
	if tournament == null or not waiting.is_empty():
		return
	waiting = tournament.play_until_human()
	refresh()

## Your waiting match, to watch: GameMain shows it and calls match_finished() after.
func watch_waiting() -> void:
	if waiting.is_empty():
		return
	watching = tournament.make_match(waiting)
	watch.emit(watching, "a" if waiting["home"] == tournament.human_key else "b")

## Back from watching: the result goes in and the tournament goes on.
func match_finished() -> void:
	if watching == null or waiting.is_empty():
		return
	tournament.record_match(waiting, watching)
	watching = null
	waiting = {}
	refresh()

## Your waiting match played at once with the quick model.
func play_waiting_now() -> void:
	if waiting.is_empty():
		return
	tournament.play_quick(waiting)
	waiting = {}
	refresh()

func refresh() -> void:
	if tournament == null:
		return
	var finished := tournament.is_finished()
	_play_on.disabled = finished or not waiting.is_empty()
	_watch.visible = not waiting.is_empty()
	_quick.visible = not waiting.is_empty()
	_report.text = report_text(tournament, waiting)

## What the running view shows: your waiting match, then the champion and the tables and
## bracket at the end, or the latest results before.
static func report_text(running: TournamentMode, next: Dictionary) -> String:
	var lines: PackedStringArray = []
	var own := running.human_key
	var team_name := func(key: String) -> String:
		var shown := running.team_name(key)
		return "[b]%s[/b]" % shown if key == own and own != "" else shown
	if not next.is_empty():
		lines.append("[b]Your match:[/b] %s v %s" % [team_name.call(str(next["home"])), team_name.call(str(next["away"]))])
		lines.append("")
	if running.is_finished():
		lines.append("[b]Champions: %s[/b]" % team_name.call(str(running.outcome()["champion"])))
		var ranking: Array = running.outcome()["ranking"]
		if own != "" and ranking.has(own):
			lines.append("%s finished %d of %d." % [running.team_name(own), ranking.find(own) + 1, ranking.size()])
		lines.append("")
		for stage in running.summary():
			lines.append_array(CompetitionsView._stage_lines(stage, team_name))
		return "\n".join(lines)
	var results := running.results_so_far()
	if results.is_empty():
		lines.append("%d teams. Play on to start." % running.entrants.size())
	else:
		lines.append("Latest results:")
		for result in results.slice(maxi(results.size() - RESULTS_SHOWN, 0)):
			lines.append("  %s v %s  %s" % [team_name.call(str(result["home"])), team_name.call(str(result["away"])),
				CompetitionsView.score_text(result.get("sets", []))])
	return "\n".join(lines)

func _format_changed() -> void:
	_custom.visible = preset() == "custom"
	_fill_nations()

func _whose_changed() -> void:
	_nation.visible = _whose.selected == 0
	_team.visible = _whose.selected == 0
	_save.visible = _whose.selected == 1

func _fill_nations() -> void:
	_nation.clear()
	if world == null:
		return
	for nation_id in OneOffGame.nations(world, kind()):
		var nation := world.nations.get_nation(nation_id) if world.nations != null else null
		_nation.add_item(nation.name if nation != null else nation_id)
		_nation.set_item_metadata(_nation.item_count - 1, nation_id)
	_fill_teams()

func _fill_teams() -> void:
	_team.clear()
	if world == null or _nation.selected < 0:
		return
	for key in OneOffGame.keys(world, kind(), str(_nation.get_item_metadata(_nation.selected))):
		_team.add_item(OneOffGame.team_for(world, key).team_name)
		_team.set_item_metadata(_team.item_count - 1, key)

## Picks the team `key` as yours (tests and quick starts).
func choose_team(key: String) -> void:
	_whose.select(0)
	_whose_changed()
	var nation := OneOffGame.nation_of(world, key)
	for i in range(_nation.item_count):
		if str(_nation.get_item_metadata(i)) == nation:
			_nation.select(i)
	_fill_teams()
	for i in range(_team.item_count):
		if str(_team.get_item_metadata(i)) == key:
			_team.select(i)

## Chooses a format by its preset id (tests and quick starts).
func choose_format(preset_id: String) -> void:
	_format.select(TournamentMode.PRESETS.find(preset_id))
	_format_changed()

static func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row

static func _spin(parent: Control, title: String, low: int, high: int, value: int) -> SpinBox:
	parent.add_child(_label(title, 16, DIM))
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.value = value
	parent.add_child(spin)
	return spin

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
