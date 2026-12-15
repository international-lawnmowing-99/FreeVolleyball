extends SceneTree

## Screenshots of the head-to-head screens (N4), with a server and an opponent in this
## process: the game opens Head-to-head from its title screen, connects to the server on
## localhost and, past the lobby, makes a match that a bot client joins. Needs a display (in
## the cloud, xvfb-run -a):
##
##   godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=lobby --screenshot=/tmp/h2h_lobby.png
## Any of them at another window size (U0; e.g. 1280x800 for a Steam Deck, 844x390 for a phone
## in landscape): --size=WxH
##   godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=waiting --screenshot=/tmp/h2h_waiting.png
##   godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=match --rallies=6 --screenshot=/tmp/h2h_match.png
##   godot -s res://_newhierarchy/tools/game/head_to_head.gd -- --screen=result --screenshot=/tmp/h2h_result.png
##
## The match plays the short test format (two sets to 7) so the result comes quickly.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

var _screenshot := ""
var _which := "lobby"
var _rallies := 6
var _transport: WebSocketServerTransport
var _server: RoomManager
var _game: GameMain
var _bot := HeadToHeadSession.new()
var _step := "start"
var _frames := 0
var _started := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screen="):
			_which = arg.trim_prefix("--screen=")
		elif arg.begins_with("--rallies="):
			_rallies = int(arg.trim_prefix("--rallies="))
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	var rules := RulesProfile.fivb_men()
	rules.sets_to_win = 2
	rules.points_per_set = 7
	rules.points_deciding_set = 5
	rules.deciding_set_switch_at = 3
	_server = RoomManager.new(ServerMain.teams_for_seed, rules, AccountStore.new())
	_transport = WebSocketServerTransport.new(_server)
	_transport.listen(0)
	UiLayout.size_window(root, UiLayout.size_arg(Vector2i(1400, 900)))
	_game = load("res://_newhierarchy/presentation/game/GameMain.tscn").instantiate()
	root.add_child(_game)
	_started = Time.get_ticks_msec()

func _process(_delta: float) -> bool:
	_transport.poll()
	_bot.poll()
	if Time.get_ticks_msec() - _started > 120000:
		printerr("gave up at step ", _step)
		return true
	var screen: HeadToHeadScreen = _game.screen as HeadToHeadScreen
	match _step:
		"shoot":
			return _shoot()
		"start":
			if _game.screen != null:
				_game.show_head_to_head()
				screen = _game.screen
				screen.url_edit.text = "ws://127.0.0.1:%d" % _transport.port
				screen.connect_pressed()
				_bot.connect_to(screen.url_edit.text)
				_step = "lobby"
		"lobby":
			if screen.shown_phase == HeadToHeadSession.Phase.LOBBY and _bot.phase == HeadToHeadSession.Phase.LOBBY:
				screen.name_edit.text = "coach_ana"
				screen.password_edit.text = "volleyball"
				if _which == "lobby":
					return _shoot()
				screen.create_pressed()
				_step = "waiting"
		"waiting":
			if screen.shown_phase == HeadToHeadSession.Phase.WAITING:
				if _which == "waiting":
					return _shoot()
				_bot.join_match(screen.session.room_code)
				screen.match_view.auto.button_pressed = true
				_step = "match"
		"match":
			if _bot.phase == HeadToHeadSession.Phase.MATCH and _bot.seconds_left() >= 0.0:
				_bot.say_ready()
			var view := screen.match_view
			var timeline := screen.session.timeline()
			if _which == "match" and timeline.size() > 0 and timeline.events.back().rally >= _rallies:
				view.auto.button_pressed = false
				view.player.controller.pause()
				view.player.controller.seek(view.player.controller.end_time() - 1.0)
				view.player.refresh()
				view.refresh()
				return _shoot()
			if _which != "match" and view.player.controller.playing:
				view.catch_up()
			if screen.shown_phase == HeadToHeadSession.Phase.RESULT:
				return _shoot()
	return false

## Waits a few frames for the page to draw, then saves it.
func _shoot() -> bool:
	_step = "shoot"
	_frames += 1
	if _frames < 6 or _screenshot == "":
		return _screenshot == ""
	root.get_texture().get_image().save_png(_screenshot)
	print("saved ", _screenshot)
	return true
