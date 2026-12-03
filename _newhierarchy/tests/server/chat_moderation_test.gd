extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N14: preset phrases, free text as an admin option, mute and block in delivery,
## reporting, kick and ban.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

func test_phrases_and_free_text() -> void:
	var chat := ChatModeration.new()
	check_eq(str(chat.compose("ana", {"phrase": "good_game"})["text"]), "Good game!", "a phrase")
	check(chat.compose("ana", {"phrase": "rude_word"}).has("error"), "only catalogue phrases")
	check(str(chat.compose("ana", {"text": "hello"}).get("error", "")).contains("free text is off"), "free text is off by default")
	chat.free_text_enabled = true
	check_eq(str(chat.compose("ana", {"text": "  hello  "})["text"]), "hello", "on when the admin allows it")
	check(chat.compose("ana", {"text": "x".repeat(ChatModeration.MAX_TEXT + 1)}).has("error"), "with a length cap")

func test_delivery_respects_mute_and_block() -> void:
	var accounts := AccountStore.new()
	for name in ["Ana", "Bea", "Cleo"]:
		accounts.register(name, "long-password")
	accounts.mute("Bea", "Ana")
	var chat := ChatModeration.new()
	check_eq(chat.recipients("Ana", ["Ana", "Bea", "Cleo"], accounts), ["Cleo"], "not the sender, not someone who muted them")
	accounts.block("Cleo", "Ana")
	check(chat.recipients("Ana", ["Bea", "Cleo"], accounts).is_empty(), "nor someone blocked")

func test_chat_in_a_room_reports_kick_and_ban() -> void:
	var accounts := AccountStore.new()
	var server := RoomManager.new(ServerMain.teams_for_seed, null, accounts)
	server.chat.admins.assign(["boss"])
	for name in ["Boss", "Home", "Away"]:
		accounts.register(name, "long-password")
	for pair in [["c1", "Home"], ["c2", "Away"], ["c3", "Boss"]]:
		_send(server, pair[0], "hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION})
		_send(server, pair[0], "login", {"name": pair[1], "password": "long-password"})
	var room := server.create_room(5)
	_send(server, "c1", "join", {"room": room.code, "slot": "a"})
	_send(server, "c2", "join", {"room": room.code, "slot": "b"})
	var replies := _send(server, "c1", "chat", {"room": room.code, "phrase": "good_luck"})
	check_eq(replies.size(), 1, "one line out")
	check_eq(replies[0][0], "c2", "to the opponent")
	var line := ServerMessages.decode(replies[0][1])
	check_eq([line["type"], line["from"], line["phrase"]], ["chat", "Home", "good_luck"], "from Home, as a phrase")
	var reported := ServerMessages.decode(_send(server, "c2", "report", {"about": "Home", "reason": "spam"})[0][1])
	check_eq(str(reported["type"]), "reported", "reported")
	check_eq(str(server.chat.reports[0]["about"]), "Home", "the admin sees it")
	var refused := ServerMessages.decode(_send(server, "c2", "ban", {"account": "Home"})[0][1])
	check_eq(str(refused.get("reason", "")), "only an admin can do that", "players can't ban")
	_send(server, "c3", "ban", {"account": "Home", "seconds": 3600.0})
	check(server.take_kicks().has("c1"), "a ban kicks the account's connection")
	var again := ServerMessages.decode(_send(server, "c4", "hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION}).back()[1])
	check_eq(str(again["type"]), "welcome", "a new connection")
	var denied := ServerMessages.decode(_send(server, "c4", "login", {"name": "Home", "password": "long-password"})[0][1])
	check_eq(str(denied.get("reason", "")), "this account is banned", "but no login while banned")
	check_false(server.chat.is_banned("Home", Time.get_unix_time_from_system() + 7200.0), "until the ban ends")
	check_eq(ChatModeration.from_dict(server.chat.to_dict()).to_dict(), server.chat.to_dict(), "saved and loaded")

static func _send(server: RoomManager, connection: String, type: String, fields: Dictionary) -> Array:
	return server.receive(connection, ServerMessages.encode(ServerMessages.make(type, fields)))
