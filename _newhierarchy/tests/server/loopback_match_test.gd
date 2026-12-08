extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N1: a head-to-head match on the server between two in-process loopback clients, through
## the encoded message layer. The server owns the match; the clients answer every in-rally
## decision and receive the timeline as it grows.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_two_loopback_clients_play_a_full_match"]

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_two_loopback_clients_play_a_full_match() -> void:
	var result := ServerMain.play_loopback_match(31, MatchFixtures.short_rules())
	var home: LoopbackClient = result["home"]
	var away: LoopbackClient = result["away"]
	var sim: MatchSimulation = result["sim"]
	check(sim.match_over, "the match finishes")
	check(home.finished and away.finished, "both clients are told")
	check(home.errors.is_empty() and away.errors.is_empty(), "no errors (%s %s)" % [str(home.errors), str(away.errors)])
	check_eq(home.timeline.size(), sim.timeline.size(), "the home client holds the whole timeline")
	check_eq(home.timeline.content_hash(), sim.timeline.content_hash(), "exactly as the server has it")
	check_eq(away.timeline.content_hash(), sim.timeline.content_hash(), "and so does the away client")
	check(sim.decision_journal.size() > 20, "the clients answered the decisions (%d)" % sim.decision_journal.size())
	# Answering with the AI's choices, through the network layer, is the AI's match.
	var direct := MatchSimulation.new(ServerMain.teams_for_seed(31)[0], ServerMain.teams_for_seed(31)[1], 31, null, MatchFixtures.short_rules())
	direct.record_detail = false
	while not direct.match_over:
		direct.play_point()
	check_eq(sim.timeline.content_hash(), direct.timeline.content_hash(), "the same match as the AI plays alone")

func test_commands_cross_the_wire_and_only_for_your_own_team() -> void:
	var setup := func(home: LoopbackClient, away: LoopbackClient) -> void:
		home.send("command", {"command": MatchCommand.timeout("b").to_dict()})
		LoopbackClient.deliver([home, away], home.take_outbox())
		home.errors.append("rejected: " + home.last_command_problem)
		home.send("command", {"command": MatchCommand.timeout("a").to_dict()})
		LoopbackClient.deliver([home, away], home.take_outbox())
	var result := ServerMain.play_loopback_match(32, MatchFixtures.short_rules(), setup)
	var home: LoopbackClient = result["home"]
	var sim: MatchSimulation = result["sim"]
	check(home.errors.has("rejected: you can only give commands for your own team"), "no timeouts for the other team")
	check_eq(home.last_command_problem, "", "its own timeout is accepted")
	var timeouts := home.timeline.of_type("timeout")
	check(timeouts.size() >= 1 and str(timeouts[0].team) == "a", "and the client sees it on the timeline")
	check(sim.command_journal.size() >= 1, "journaled on the server")

func test_the_server_checks_versions_and_messages() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed)
	var client := LoopbackClient.new("c", server)
	client.send("create_room", {"seed": 1})
	LoopbackClient.deliver([client], client.take_outbox())
	check(client.errors.has("say hello first"), "hello first")
	client.send("hello", {"protocol": ServerMessages.PROTOCOL_VERSION + 1, "timeline": MatchTimeline.SCHEMA_VERSION})
	LoopbackClient.deliver([client], client.take_outbox())
	check(client.errors.back().begins_with("version mismatch"), "versions must match")
	var replies := server.receive("c", PackedByteArray([1, 2, 3]))
	check_eq(str(ServerMessages.decode(replies[0][1]).get("reason", "")), "not a message", "garbage is refused")
	var big := PackedByteArray()
	big.resize(ServerMessages.MAX_BYTES + 1)
	check_eq(str(ServerMessages.decode(big).get("error", "")), "message too large", "so is an oversized message")
	var stale := ServerMessages.make("hello")
	stale["v"] = 0
	check(str(ServerMessages.decode(ServerMessages.encode(stale)).get("error", "")).begins_with("protocol version"), "and an old protocol")
