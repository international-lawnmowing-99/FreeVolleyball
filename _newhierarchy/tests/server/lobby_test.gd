extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N4 (lobby part): invite codes, choosing teams from the server's world, blocked players
## kept apart, and a ranked match's result reaching the ladder.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_invite_accept_play_and_rank() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["ITA", "BRA", "JPN"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	SimulationDirector.new().generate_game_world(world, rng)
	var accounts := AccountStore.new()
	var server := RoomManager.new(func(_s: int) -> Array: return [], MatchFixtures.short_rules(), accounts)
	server.world = world
	server.ladder = RankedLadder.new()
	for name in ["Host", "Guest", "Pest"]:
		accounts.register(name, "long-password")
	var host := LoopbackClient.new("h", server)
	var guest := LoopbackClient.new("g", server)
	var pest := LoopbackClient.new("p", server)
	var clients := [host, guest, pest]
	for pair in [[host, "Host"], [guest, "Guest"], [pest, "Pest"]]:
		pair[0].send("hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION})
		pair[0].send("login", {"name": pair[1], "password": "long-password"})
	LoopbackClient.deliver(clients, host.take_outbox() + guest.take_outbox() + pest.take_outbox())
	var replies := server.receive("h", ServerMessages.encode(ServerMessages.make("invite", {"team": "national:ITA", "ranked": true})))
	var code := str(ServerMessages.decode(replies[0][1]).get("code", ""))
	check_eq(code.length(), 6, "an invite code (%s)" % code)
	check(str(ServerMessages.decode(server.receive("g", ServerMessages.encode(ServerMessages.make("invite", {"team": "national:XXX"})))[0][1]).get("reason", "")) == "no such team",
		"only the world's teams")
	accounts.block("Pest", "Host")
	pest.send("accept", {"code": code, "team": "national:JPN"})
	LoopbackClient.deliver(clients, pest.take_outbox())
	check(pest.errors.has("no such invite"), "a blocked player can't take the invite")
	guest.send("accept", {"code": code, "team": "national:ITA"})
	LoopbackClient.deliver(clients, guest.take_outbox())
	check(guest.errors.has("choose a different team from your opponent"), "not the same team")
	guest.send("accept", {"code": code, "team": "national:BRA"})
	LoopbackClient.deliver(clients, guest.take_outbox())
	check(host.room != "" and host.room == guest.room, "both in the new room")
	check_eq([host.slot, guest.slot], ["a", "b"], "host on a, guest on b")
	var guard := 0
	while not host.finished and guard < 3000:
		host.send("advance")
		LoopbackClient.deliver(clients, host.take_outbox() + guest.take_outbox())
		guard += 1
	check(host.finished and guest.finished, "the match is played")
	check_eq(server.ladder.period_results.size(), 1, "and its result goes to the ladder once")
	host.send("advance")
	LoopbackClient.deliver(clients, host.take_outbox())
	check_eq(server.ladder.period_results.size(), 1, "only once")
	var result: Dictionary = server.ladder.period_results[0]
	check([result["winner"], result["loser"]].has("Host") and [result["winner"], result["loser"]].has("Guest"), "between the two accounts")
