extends SceneTree

## U0's layout probe (docs/ui-design.md §11.5), run by tests/presentation/layout_test.gd in a
## process of its own: controls lay out only inside the tree, with frames. It shows the title,
## settings, new-career and hub screens (every tab), the hub's live match day and a one-off live match with each side panel, at
## U0's four window sizes in base px (LayoutCheck), and prints a `LAYOUT <what> at <size>` line
## per check, a `PROBLEM ...` line per control out of place (or a screen wider than an
## Expanded or Wide window), `SIGNAL_OK` once UiLayout's
## class signal has been checked, and `LAYOUT_DONE` at the end.
## By hand: godot --headless -s res://_newhierarchy/tests/framework/layout_probe.gd

const LayoutCheck = preload("res://_newhierarchy/tests/framework/LayoutCheck.gd")
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
## Frames to let containers settle after a change.
const SETTLE_FRAMES := 3

var _holder: Control
## [{what, setup: Callable}], each checked at every size.
var _steps: Array = []
var _step := 0
var _size := 0
var _wait := 0

func _initialize() -> void:
	_holder = Control.new()
	root.add_child(_holder)
	var game := GameMain.new()
	game.settings = GameSettings.new()
	var world := NewCareerScreen.make_world(45, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 45)
	loop.continue_to_next_stop()
	var sim := MatchSimulation.new(_team("Alpha", 31), _team("Bravo", 131), 31, null, MatchFixtures.short_rules())
	sim.record_detail = false
	_steps.append({"what": "title", "setup": func() -> void:
		_mount(game)
		game.show_title()})
	_steps.append({"what": "settings", "setup": func() -> void: game.show_settings()})
	_steps.append({"what": "new career", "setup": func() -> void:
		var screen := NewCareerScreen.new()
		screen.nation_ids.assign(["VAT"])
		game._show(screen)
		screen.generate_now()})
	_steps.append({"what": "career start", "setup": func() -> void: game.show_career_start(loop, club.id)})
	_steps.append({"what": "hub", "setup": func() -> void:
		var hub := CareerHub.new()
		game.hub = hub
		game._show(hub)
		hub.show_career(loop, club.id)})
	for tab in range(1, 5):
		_steps.append({"what": "hub tab %d" % tab, "setup": func() -> void: game.hub._tabs.current_tab = tab})
	_steps.append({"what": "hub live", "setup": func() -> void:
		var live_loop := CareerLoop.new()
		live_loop.start(NewCareerScreen.make_world(46, RulesProfile.Gender.MEN, ["VAT"] as Array[String]), [club.id], 2026, 46)
		live_loop.advance_to_match_day()
		var hub := CareerHub.new()
		game.hub = hub
		game._show(hub)
		hub.show_career(live_loop, club.id)
		hub.watch_live()
		for _i in range(3):
			hub.live.next_rally()
		hub.live.open_panel("Substitutions")})
	_steps.append({"what": "live", "setup": func() -> void:
		game.show_live(sim, "a", func() -> void: pass)
		for _i in range(3):
			game.live.next_rally()})
	for panel in ["Lineup", "Substitutions", "Tactics"]:
		_steps.append({"what": "live %s" % panel, "setup": func() -> void: game.live.open_panel(panel)})

func _mount(screen: Control) -> void:
	_holder.add_child(screen)

func _process(_delta: float) -> bool:
	if _step == 0 and _size == 0 and _wait == 0:
		_check_signal()
	if _step >= _steps.size():
		print("LAYOUT_DONE")
		return true
	if _size == 0 and _wait == 0:
		(_steps[_step]["setup"] as Callable).call()
	if _wait == 0:
		var window: Vector2i = LayoutCheck.WINDOW_SIZES[_size]
		_holder.size = LayoutCheck.base_size(window)
		for child in _holder.get_children():
			(child as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wait += 1
	if _wait < SETTLE_FRAMES:
		return false
	_wait = 0
	var window: Vector2i = LayoutCheck.WINDOW_SIZES[_size]
	print("LAYOUT %s at %dx%d" % [_steps[_step]["what"], window.x, window.y])
	for problem in LayoutCheck.problems(_holder):
		print("PROBLEM %s at %dx%d: %s" % [_steps[_step]["what"], window.x, window.y, problem])
	# U0.1: the game's frame scrolls a screen larger than the window; from Expanded up, a
	# screen must fit the window's width (only a phone's narrower window may scroll sideways).
	var frame: ScreenFrame = _holder.get_child(0).frame if _holder.get_child_count() > 0 else null
	if frame != null and frame.get_child_count() > 0 and UiLayout.class_for_width(_holder.size.x) >= UiLayout.LayoutClass.EXPANDED:
		var needed := (frame.get_child(0) as Control).get_combined_minimum_size().x
		if needed > _holder.size.x + LayoutCheck.TOLERANCE:
			print("PROBLEM %s at %dx%d: the screen needs %d px of width" % [_steps[_step]["what"], window.x, window.y, needed])
	_size += 1
	if _size >= LayoutCheck.WINDOW_SIZES.size():
		_size = 0
		_step += 1
	return false

## UiLayout's watcher fires once per class crossed (a SubViewport stands in for the window).
func _check_signal() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var watcher := UiLayout.watch(viewport)
	var seen: Array = [watcher.current]
	watcher.layout_class_changed.connect(func(c: int) -> void: seen.append(c))
	for width in [1700, 1750, 500]:
		viewport.size = Vector2i(width, 720)
	var expected := [UiLayout.LayoutClass.EXPANDED, UiLayout.LayoutClass.WIDE, UiLayout.LayoutClass.COMPACT]
	if seen == expected:
		print("SIGNAL_OK")
	else:
		print("PROBLEM layout class signal: saw %s, expected %s" % [seen, expected])
	viewport.queue_free()

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
