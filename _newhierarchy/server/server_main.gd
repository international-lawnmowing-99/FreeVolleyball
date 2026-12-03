extends SceneTree

## The dedicated server's entry script (N1, N2). With `--listen=PORT` it serves rooms over
## WebSocket (plain ws:// on 127.0.0.1 unless `--bind=` says otherwise; put TLS in front
## for web clients) until stopped. Without it, it plays a head-to-head match between two
## in-process loopback clients through the message layer and prints the result:
##
##   godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910
##   godot --headless -s res://_newhierarchy/server/server_main.gd -- --seed=7
##
## An export preset for a headless server build is left for the user's machine: the
## repository's export_presets.cfg is still in Godot 3's format with local paths.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gus", "Hal"]

var _transport: WebSocketServerTransport

func _initialize() -> void:
	var seed_value := 7
	var listen_port := 0
	var bind := "127.0.0.1"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--listen="):
			listen_port = int(arg.trim_prefix("--listen="))
		elif arg.begins_with("--bind="):
			bind = arg.trim_prefix("--bind=")
	if listen_port > 0:
		_transport = WebSocketServerTransport.new(RoomManager.new(teams_for_seed))
		var error := _transport.listen(listen_port, bind)
		print("FreeVolleyball server: %s on ws://%s:%d (protocol %d)" % [
			"listening" if error == OK else error_string(error), bind, listen_port, ServerMessages.PROTOCOL_VERSION])
		if error != OK:
			quit(1)
		return
	var started := Time.get_ticks_msec()
	var result := play_loopback_match(seed_value)
	print("room %s: sets %d-%d, %d events streamed to each client, %d messages, %.1f s" % [
		result["room"], result["sets"][0], result["sets"][1], result["events"], result["messages"],
		(Time.get_ticks_msec() - started) / 1000.0])
	quit(0)

func _process(_delta: float) -> bool:
	if _transport != null:
		_transport.poll()
	return false

## Two generated squads for a room's seed.
static func teams_for_seed(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var home := TeamData.new()
	home.team_name = "Home"
	home.populate_squad(rng, NAMES, NAMES)
	var away := TeamData.new()
	away.team_name = "Away"
	away.populate_squad(rng, NAMES, NAMES)
	return [home, away]

## Hosts one room, seats two loopback clients and plays it out; `setup`, if given, is
## called with both clients after the first rally. Returns a summary with both clients and
## the room's match.
static func play_loopback_match(seed_value: int, rules: RulesProfile = null, setup: Callable = Callable()) -> Dictionary:
	var server := RoomManager.new(teams_for_seed, rules)
	var home := LoopbackClient.new("home", server)
	var away := LoopbackClient.new("away", server)
	var clients := [home, away]
	var messages := 0
	for client in clients:
		client.send("hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION})
	home.send("create_room", {"seed": seed_value})
	messages += LoopbackClient.deliver(clients, home.take_outbox() + away.take_outbox())
	away.room = home.room
	home.send("join", {"slot": "a"})
	away.send("join", {"slot": "b"})
	messages += LoopbackClient.deliver(clients, home.take_outbox() + away.take_outbox())
	var guard := 0
	while not home.finished and guard < 5000:
		home.send("advance")
		messages += LoopbackClient.deliver(clients, home.take_outbox() + away.take_outbox())
		guard += 1
		if guard == 1 and setup.is_valid():
			# After the first rally, when between-rally commands are open.
			setup.call(home, away)
	var room: MatchRoom = server.rooms[home.room]
	return {"room": home.room, "sets": [int(room.sim.score.sets_won[room.sim.team_a]), int(room.sim.score.sets_won[room.sim.team_b])],
		"events": home.timeline.size(), "messages": messages, "home": home, "away": away, "sim": room.sim}
