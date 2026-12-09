extends SceneTree

## Plays a seeded match and opens it in the 2D timeline player (R2). Needs a display
## (not --headless). With --screenshot it saves the view at a moment and quits, for a
## look without watching:
##
##   godot -s res://_newhierarchy/tools/replay/view_match.gd -- --seed=7
##   godot -s res://_newhierarchy/tools/replay/view_match.gd -- --seed=7 --rallies=10 --speed=2
##   godot -s res://_newhierarchy/tools/replay/view_match.gd -- --seed=7 --rallies=3 --at=12.5 --screenshot=/tmp/court.png
##
## --open-steps opens every step of the match log (R2c) beside the court.

const FIRST_NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]
const LAST_NAMES: Array[String] = ["Silva", "Costa", "Moreau", "Ruiz", "Novak", "Berg", "Rossi", "Sato", "Okafor", "Lund"]

var _screenshot := ""
var _open_steps := false
var _at := -1.0
var _frames := 0
var _player: TimelinePlayer2D

func _initialize() -> void:
	var seed_value := 7
	var rallies := 0
	var speed_index := TimelinePlayer2D.DEFAULT_SPEED_INDEX
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--rallies="):
			rallies = int(arg.trim_prefix("--rallies="))
		elif arg.begins_with("--speed="):
			speed_index = maxi(TimelinePlayer2D.SPEEDS.find(float(arg.trim_prefix("--speed="))), 0)
		elif arg == "--open-steps":
			_open_steps = true
		elif arg.begins_with("--at="):
			_at = float(arg.trim_prefix("--at="))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "Alpha"
	team_a.populate_squad(rng, FIRST_NAMES, LAST_NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "Bravo"
	team_b.populate_squad(rng, FIRST_NAMES, LAST_NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	while not sim.match_over and (rallies <= 0 or sim.rally_number < rallies):
		sim.play_point()
	root.size = Vector2i(1600, 900)
	root.title = "FreeVolleyball replay: Alpha v Bravo, seed %d" % seed_value
	var background := ColorRect.new()
	background.color = Color(0.07, 0.08, 0.1)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	root.add_child(margin)
	_player = TimelinePlayer2D.new()
	margin.add_child(_player)
	_player.set_timeline(sim.timeline)
	_player.set_speed_index(speed_index)
	if _open_steps:
		_player.match_log.set_steps_open(true)
	if _at >= 0.0:
		_player.controller.seek(_at)
		_player.refresh()
	elif _screenshot.is_empty():
		_player.play_pause()

func _process(_delta: float) -> bool:
	if _screenshot.is_empty():
		return false
	_frames += 1
	if _frames < 5:
		return false
	var image := root.get_texture().get_image()
	image.save_png(_screenshot)
	print("saved ", _screenshot)
	return true
