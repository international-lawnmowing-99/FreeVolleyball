extends SceneTree

## Screenshots of the game's own screens (G1). Needs a display (in the cloud, xvfb-run -a):
##
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=title --screenshot=/tmp/title.png
## Any of them at another window size (U0; e.g. 1280x800 for a Steam Deck, 844x390 for a phone
## in landscape): --size=WxH
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=new --nations=ITA,VAT --screenshot=/tmp/new.png
## G1 (d): the page after the new-career screen (the last nation's strongest club, Hard):
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=start --nations=ITA,VAT --screenshot=/tmp/start.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=settings --screenshot=/tmp/settings.png
## G0's modes: the one-off game's screen, a one-off match 8 rallies in, a tournament's setup,
## and a tournament played to its end:
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=one_off --nations=ITA,BRA,POL --screenshot=/tmp/one_off.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=one_off_live --nations=ITA,BRA --screenshot=/tmp/one_off_live.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=tournament --screenshot=/tmp/tournament.png
##   godot -s res://_newhierarchy/tools/game/screens.gd -- --screen=tournament_done --nations=ITA,BRA,POL,USA,JPN,FRA,ARG,SRB,TUR,IRI,CUB,CAN --screenshot=/tmp/tournament_done.png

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
	UiLayout.size_window(root, UiLayout.size_arg(Vector2i(1280, 820)))
	var game: GameMain = load("res://_newhierarchy/presentation/game/GameMain.tscn").instantiate()
	root.add_child(game)
	if which == "new":
		# After the game's own _ready has shown the title screen.
		game.ready.connect(func() -> void:
			game.show_new_career()
			var start: NewCareerScreen = game.screen
			start.nation_ids.assign(nations)
			start.generate_now(), CONNECT_DEFERRED)
	elif which == "start":
		game.ready.connect(func() -> void:
			game.show_new_career()
			var start: NewCareerScreen = game.screen
			start.threaded = false
			start.nation_ids.assign(nations)
			start.generate_now()
			start.choose(start.world.leagues_by_nation[nations[-1]][0].clubs[0].id)
			start.choose_difficulty(Difficulty.Level.HARD)
			start.start(), CONNECT_DEFERRED)
	elif which == "settings":
		game.ready.connect(func() -> void: game.show_settings(), CONNECT_DEFERRED)
	elif which in ["one_off", "one_off_live"]:
		game.ready.connect(func() -> void:
			game.show_one_off()
			game.one_off.threaded = false
			game.one_off.nation_ids.assign(nations)
			game.one_off.generate()
			if which == "one_off_live":
				game.one_off.start()
				for _i in range(8):
					game.live.next_rally()
				game.live.player.controller.pause()
				game.live.player.controller.seek(game.live.player.controller.end_time() - 1.0)
				game.live.player.refresh(), CONNECT_DEFERRED)
	elif which in ["tournament", "tournament_done"]:
		game.ready.connect(func() -> void:
			game.show_tournament()
			var screen: TournamentScreen = game.tournament
			screen.threaded = false
			screen.nation_ids.assign(nations)
			screen.generate()
			if which == "tournament_done":
				screen.choose_format("olympics")
				screen.choose_team("national:" + nations[0])
				screen.start()
				while not screen.tournament.is_finished():
					screen.play_on()
					screen.play_waiting_now(), CONNECT_DEFERRED)

func _process(_delta: float) -> bool:
	if _screenshot.is_empty():
		return false
	_frames += 1
	if _frames < 6:
		return false
	# U10: wait for the screen's staggered entrances to settle (at most about 4 s).
	if UiKit.entrances_running > 0 and _frames < 240:
		return false
	root.get_texture().get_image().save_png(_screenshot)
	print("saved ", _screenshot)
	return true
