extends SceneTree

## The dedicated server's entry script (N1, N2). With `--listen=PORT` it serves rooms over
## WebSocket (plain ws:// on 127.0.0.1 unless `--bind=` says otherwise) until stopped; with
## `--tls-cert=FILE --tls-key=FILE` it serves wss:// itself, or a reverse proxy in front ends
## TLS (docs/protocol.md §1). Without it, it plays a head-to-head match between two
## in-process loopback clients through the message layer and prints the result:
##
##   godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910
##   godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910 --tls-cert=cert.pem --tls-key=key.pem
##   godot --headless -s res://_newhierarchy/server/server_main.gd -- --seed=7
##
## An exported build ignores `-s`, so the dedicated-server export starts ServerMain.tscn instead
## (project.godot's main scene for the "dedicated_server" feature) with the same arguments. The
## work is in ServerNode; this script runs it from the project.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gus", "Hal"]

func _initialize() -> void:
	root.add_child(ServerNode.new())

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
