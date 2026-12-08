extends SceneTree

## Opens the sim's debug harness (presentation/debug/SimulationScene.tscn, R3), generates the
## world, plays some points and, with --screenshot, saves the view part-way through the last
## rally and quits. Needs a display (in the cloud, wrap it in xvfb-run -a):
##
##   xvfb-run -a godot -s res://_newhierarchy/tools/debug/sim_scene.gd -- --points=5 --screenshot=/tmp/sim.png

var _screenshot := ""
var _frames := 0
var _scene: Node
var _points := 3

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--points="):
			_points = int(arg.trim_prefix("--points="))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	_scene = load("res://_newhierarchy/presentation/debug/SimulationScene.tscn").instantiate()
	root.add_child(_scene)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		# The scene is ready now: press its buttons.
		_scene.call("_on_generate_world_button_pressed")
		_scene.sim.echo_to_console = false
		for _i in range(_points):
			_scene.call("_on_play_point_button_pressed")
	if _screenshot == "":
		return false
	# Let the replay of the last rally run for a moment so the ball is in the air.
	if _frames == 90:
		var image := root.get_texture().get_image()
		image.save_png(_screenshot)
		print("saved ", _screenshot)
		return true
	return false
