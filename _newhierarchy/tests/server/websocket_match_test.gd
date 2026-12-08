extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N2: two headless clients play a match over WebSocket on localhost. One drops out mid-
## match; the AI covers its seat; it reconnects with its session token, gets the events it
## missed and takes its seat back.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_match_over_websocket_survives_a_reconnect"]

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

var _transport: WebSocketServerTransport
var _clients: Array = []

func test_a_match_over_websocket_survives_a_reconnect() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed, MatchFixtures.short_rules(2, 9, 5))
	_transport = WebSocketServerTransport.new(server)
	var port := 41000 + OS.get_process_id() % 20000
	check_eq(_transport.listen(port), OK, "listening on %d" % port)
	var url := "ws://127.0.0.1:%d" % port
	var home := WebSocketMatchClient.new(url)
	var away := WebSocketMatchClient.new(url)
	_clients = [home, away]
	home.connect_to_server()
	away.connect_to_server()
	check(_pump_until(func() -> bool: return home.token != "" and away.token != ""), "both welcomed with a token")
	home.send("create_room", {"seed": 33})
	check(_pump_until(func() -> bool: return home.room != ""), "a room")
	away.room = home.room
	home.send("join", {"slot": "a"})
	away.send("join", {"slot": "b"})
	check(_pump_until(func() -> bool: return home.slot == "a" and away.slot == "b"), "both seated")
	var room: MatchRoom = server.rooms[home.room]
	# Play a few points, then the away client drops out.
	_play_until(home, func() -> bool: return room.sim.rally_number >= 6)
	var answered_before := away.answers_sent
	check(answered_before > 0, "the away client was answering its decisions (%d)" % answered_before)
	away.disconnect_from_server()
	check(_pump_until(func() -> bool: return _transport.connections() == 1), "the server sees it go")
	var rally_when_left := room.sim.rally_number
	_play_until(home, func() -> bool: return room.sim.rally_number >= rally_when_left + 5 or room.sim.match_over)
	check(room.sim.rally_number >= rally_when_left + 3, "the match went on under AI cover")
	check(not room.sim.match_over, "and isn't over yet")
	var missed := room.sim.timeline.size() - away.timeline.size()
	check(missed > 0, "the away client missed events (%d)" % missed)
	# Back with its token: the missed events arrive and the seat is theirs again.
	away.connect_to_server()
	check(_pump_until(func() -> bool: return away.timeline.size() == room.sim.timeline.size()), "caught up")
	_play_until(home, func() -> bool: return room.sim.match_over and home.finished and away.finished)
	check(room.sim.match_over, "the match finishes")
	check(away.answers_sent > answered_before, "the away client answered again after coming back")
	check_eq(away.timeline.content_hash(), room.sim.timeline.content_hash(), "its timeline is the server's")
	check_eq(home.timeline.content_hash(), room.sim.timeline.content_hash(), "so is the home client's")
	check(home.errors.is_empty() and away.errors.is_empty(), "no errors (%s / %s)" % [str(home.errors), str(away.errors)])
	_transport.stop()

func _pump() -> void:
	_transport.poll()
	for client in _clients:
		client.poll()
	OS.delay_msec(1)

func _pump_until(done: Callable, limit_ms: int = 5000) -> bool:
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		_pump()
		if done.call():
			return true
	return false

## The home client asks the server to play on, a few times a second (well under the rate
## limit), until `done`.
func _play_until(home: WebSocketMatchClient, done: Callable, limit_ms: int = 60000) -> void:
	var deadline := Time.get_ticks_msec() + limit_ms
	var last_advance := 0
	while Time.get_ticks_msec() < deadline and not done.call():
		if Time.get_ticks_msec() - last_advance >= 25:
			home.send("advance")
			last_advance = Time.get_ticks_msec()
		_pump()
