extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N2.1: a session that stays disconnected longer than RoomManager.SESSION_EXPIRY is
## forgotten: its token no longer resumes it. One that comes back in time keeps it.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

func test_sessions_expire_after_a_long_disconnection() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed)
	server.tick(0.0)
	var token := _hello(server, "c1", "")["token"] as String
	check(token != "", "a session gets a token")
	server.connection_closed("c1")
	server.tick(RoomManager.SESSION_EXPIRY - 60.0)
	var back := _hello(server, "c2", token)
	check(bool(back["resumed"]), "back within the limit: the same session")
	server.connection_closed("c2")
	server.tick(RoomManager.SESSION_EXPIRY - 30.0)
	server.tick(2.0 * RoomManager.SESSION_EXPIRY)
	var late := _hello(server, "c3", token)
	check(not bool(late["resumed"]), "back after the limit: a new session")
	check(str(late["token"]) != token, "with a new token")

func test_a_connected_session_never_expires() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed)
	server.tick(0.0)
	_hello(server, "c1", "")
	check(server.expire_sessions(10.0 * RoomManager.SESSION_EXPIRY).is_empty(), "still connected, still there")

func _hello(server: RoomManager, connection: String, token: String) -> Dictionary:
	var fields := {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION}
	if token != "":
		fields["token"] = token
	var replies := server.receive(connection, ServerMessages.encode(ServerMessages.make("hello", fields)))
	return ServerMessages.decode(replies[0][1])
