extends SceneTree

## Screenshots of the game's own screens (G1). Needs a display (in the cloud, xvfb-run -a):
##
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=title --screenshot=/tmp/title.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=new --nations=ITA,VAT --screenshot=/tmp/new.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=settings --screenshot=/tmp/settings.png

var _screenshot := ""
var _frames := 0

func _initialize() -> void:
	var which := "title"
	var nations: Array[String] = ["ITA", "VAT"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screen="):
			which = arg.trim_prefix("--screen=")
		elif arg.begins_with("--nations="):
			nations.assign(arg.trim_prefix("--nations=").split(","))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	root.size = Vector2i(1280, 820)
	var game: GameMain = load("res://_newhierarchy/presentation/game/GameMain.tscn").instantiate()
	root.add_child(game)
	if which == "new":
		# After the game's own _ready has shown the title screen.
		game.ready.connect(func() -> void:
			game.show_new_career()
			var start: NewCareerScreen = game.screen
			start.nation_ids.assign(nations)
			start.generate_now(), CONNECT_DEFERRED)
	elif which == "settings":
		game.ready.connect(func() -> void: game.show_settings(), CONNECT_DEFERRED)

func _process(_delta: float) -> bool:
	if _screenshot.is_empty():
		return false
	_frames += 1
	if _frames < 6:
		return false
	root.get_texture().get_image().save_png(_screenshot)
	print("saved ", _screenshot)
	return true
