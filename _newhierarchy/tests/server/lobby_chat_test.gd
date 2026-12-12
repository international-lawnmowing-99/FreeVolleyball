extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N14.1: chat in the lobby (the same rules as a room's), the word filter for free text, and
## the admin's tools for reading and closing reports, saved across a restart.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

var _dir := ""

func before_each() -> void:
	_dir = "user://lobby_chat_test_%d" % OS.get_process_id()
	_remove_dir()

func after_each() -> void:
	_remove_dir()

func test_the_word_filter_masks_whole_words_ignoring_case_and_simple_leetspeak() -> void:
	var filter := WordFilter.from_text("# the server's list\n\nbadword\n  Darn \nA$$\n")
	check_eq(filter.words.keys(), ["badword", "darn", "ass"], "comments and blank lines skipped, words normalised")
	check_eq(filter.mask("what a BADWORD, darn it"), "what a *******, **** it", "whole words, any case")
	check_eq(filter.mask("b4dw0rd and d4rn and a$$ and @ss"), "******* and **** and *** and ***", "simple leetspeak")
	check_eq(filter.mask("darning a classy assessment"), "darning a classy assessment", "never inside another word")
	check_eq(filter.mask("darn-darn!"), "****-****!", "punctuation separates words")
	check_eq(filter.mask("darné, Ädarn"), "darné, Ädarn", "letters beyond ASCII are part of a word")
	check(filter.matches("Darn"), "matches")
	check_false(WordFilter.new().matches("darn"), "no list, no filtering")
	check_eq(WordFilter.from_text("").mask("darn it"), "darn it", "an empty list filters nothing")
	check_eq(filter.name_problem("Darn_99"), "that name isn't allowed on this server", "a listed part of a name")
	check(filter.name_problem("bad_word") != "", "or the name without underscores")
	check_eq(filter.name_problem("Darnell"), "", "a name merely containing it is fine")
	var chat := ChatModeration.new()
	chat.free_text_enabled = true
	chat.word_filter = filter
	var line := chat.compose("ana", {"text": "darn"})
	check_eq([line["text"], line["raw"]], ["****", "darn"], "chat lines are masked; the raw text is kept for reports")
	check_false(chat.compose("ana", {"phrase": "good_game"}).has("raw"), "phrases are never filtered")

func test_lobby_chat_follows_the_room_rules() -> void:
	var accounts := AccountStore.new()
	var server := RoomManager.new(ServerMain.teams_for_seed, null, accounts)
	server.chat.free_text_enabled = true
	server.chat.word_filter = WordFilter.from_text("darn")
	server.chat.admins.assign(["boss"])
	_greet(server, "c0")
	check_eq(_reason(_send(server, "c0", "lobby_join", {})), "log in to use the lobby", "the lobby needs a login")
	for pair in [["c1", "Ana"], ["c2", "Bea"], ["c3", "Cleo"], ["c4", "Boss"]]:
		accounts.register(pair[1], "long-password")
		_greet(server, pair[0])
		_send(server, pair[0], "login", {"name": pair[1], "password": "long-password"})
	check_eq(_reason(_send(server, "c1", "lobby_chat", {"phrase": "good_luck"})), "join the lobby first", "only members chat")
	for connection in ["c1", "c2", "c3"]:
		check_eq(str(_decode(_send(server, connection, "lobby_join", {})[0])["type"]), "lobby_joined", "%s joins" % connection)
	var replies := _send(server, "c1", "lobby_chat", {"phrase": "good_luck"})
	check_eq(_targets(replies), ["c2", "c3"], "a phrase goes to every other member, not back to the sender or outside the lobby")
	var line := _decode(replies[0])
	check_eq([line["type"], line["from"], line["phrase"], line["text"]], ["lobby_chat", "Ana", "good_luck", "Good luck!"], "as lobby_chat")
	check_false(line.has("room"), "with no room")
	var masked := _decode(_send(server, "c2", "lobby_chat", {"text": "darn this"})[0])
	check_eq(str(masked["text"]), "**** this", "free text is filtered")
	check_false(masked.has("raw"), "and the raw text never goes out")
	accounts.mute("Bea", "Ana")
	check_eq(_targets(_send(server, "c1", "lobby_chat", {"phrase": "thanks"})), ["c3"], "a muting member hears nothing")
	accounts.block("Cleo", "Ana")
	check(_send(server, "c1", "lobby_chat", {"phrase": "sorry"}).is_empty(), "nor a blocking one")
	# A dropped connection hears nothing; the membership comes back with the session.
	server.connection_closed("c3")
	check_eq(_targets(_send(server, "c2", "lobby_chat", {"phrase": "oops"})), ["c1"], "only connected members hear it")
	_greet(server, "c3b", _token_of(server, "c3"))
	check_eq(_targets(_send(server, "c2", "lobby_chat", {"phrase": "brb"})), ["c1", "c3"], "Cleo's session resumes, still in the lobby")
	_send(server, "c2", "lobby_leave", {})
	check_eq(_reason(_send(server, "c2", "lobby_chat", {"phrase": "bye"})), "join the lobby first", "after leaving")
	# The flood limit, on tick()'s clock, the same for rooms.
	_send(server, "c2", "lobby_join", {})
	server.tick(100.0)
	for i in ChatModeration.CHAT_LINES:
		check(_send(server, "c2", "lobby_chat", {"phrase": "thanks"}).all(func(r: Array) -> bool: return _decode(r)["type"] == "lobby_chat"), "line %d goes" % i)
	check(_reason(_send(server, "c2", "lobby_chat", {"phrase": "thanks"})).begins_with("slow down"), "then slow down")
	server.tick(100.0 + ChatModeration.CHAT_WINDOW)
	check_eq(_reason(_send(server, "c2", "lobby_chat", {"phrase": "thanks"})), "", "until the window has passed")
	# A banned member can't speak (even on a session logged in before the ban) and is put out.
	_send(server, "c4", "ban", {"account": "Ana", "seconds": 3600.0})
	check_false(server.lobby.has("c1"), "a ban takes the account out of the lobby")
	check_eq(_reason(_send(server, "c1", "lobby_join", {})), "this account is banned", "and keeps it out")
	var room := server.create_room(3)
	_send(server, "c1", "join", {"room": room.code, "slot": "a"})
	_send(server, "c2", "join", {"room": room.code, "slot": "b"})
	check_eq(_reason(_send(server, "c1", "chat", {"room": room.code, "phrase": "good_game"})), "this account is banned", "room chat refuses a banned sender too")

func test_registration_refuses_a_filtered_name() -> void:
	var accounts := AccountStore.new()
	var server := RoomManager.new(ServerMain.teams_for_seed, null, accounts)
	server.chat.word_filter = WordFilter.from_text("darn")
	_greet(server, "c1")
	check_eq(_reason(_send(server, "c1", "register", {"name": "D4rn_Fan", "password": "long-password"})), "that name isn't allowed on this server", "refused")
	check(accounts.accounts.is_empty(), "nothing registered")
	check_eq(str(_decode(_send(server, "c1", "register", {"name": "Fan_1", "password": "long-password"})[0])["type"]), "registered", "another name is fine")

func test_admins_list_view_and_close_reports() -> void:
	var accounts := AccountStore.new()
	var server := RoomManager.new(ServerMain.teams_for_seed, null, accounts)
	server.chat.free_text_enabled = true
	server.chat.word_filter = WordFilter.from_text("darn")
	server.chat.admins.assign(["boss"])
	for pair in [["c1", "Ana"], ["c2", "Bea"], ["c3", "Boss"]]:
		accounts.register(pair[1], "long-password")
		_greet(server, pair[0])
		_send(server, pair[0], "login", {"name": pair[1], "password": "long-password"})
		_send(server, pair[0], "lobby_join", {})
	_send(server, "c1", "lobby_chat", {"text": "darn you"})
	_send(server, "c2", "lobby_chat", {"phrase": "sorry"})
	check_eq(str(_decode(_send(server, "c2", "report", {"about": "Ana", "reason": "rude"})[0])["type"]), "reported", "reported")
	for i in 24:
		server.chat.report("Bea", "Player_%d" % i, "spam %d" % i, {}, 10.0 + i)
	for type in ["reports_list", "report_view", "report_close"]:
		check_eq(_reason(_send(server, "c2", type, {"id": 1, "status": "resolved"})), "only an admin can read reports", "%s: players are refused" % type)
	var listed := _decode(_send(server, "c3", "reports_list", {"page_size": 10})[0])
	check_eq([listed["type"], listed["total"], listed["pages"], listed["page"], (listed["reports"] as Array).size()], ["reports", 25, 3, 0, 10], "open reports, paged")
	check_eq(int(listed["reports"][0]["id"]), 25, "newest first")
	check_false((listed["reports"][0] as Dictionary).has("context"), "summaries without context")
	var last := _decode(_send(server, "c3", "reports_list", {"page_size": 10, "page": 2})[0])
	check_eq([int(last["reports"].back()["id"]), (last["reports"] as Array).size()], [1, 5], "the last page ends with the first report")
	check_eq(_reason(_send(server, "c3", "reports_list", {"status": "maybe"})), "status is open, resolved, dismissed or all", "a bad status")

	var viewed := _decode(_send(server, "c3", "report_view", {"id": 1})[0])
	check_eq(str(viewed["type"]), "report", "one report")
	var report: Dictionary = viewed["report"]
	check_eq([report["from"], report["about"], report["reason"], report["status"]], ["Bea", "Ana", "rude", "open"], "what was reported")
	var lines: Array = report["context"]["lines"]
	check_eq(lines.size(), 2, "the lines between the two")
	check_eq([lines[0]["from"], lines[0]["text"], lines[0]["raw"], lines[0]["where"]], ["Ana", "**** you", "darn you", "lobby"], "with what was typed before the filter")
	check_eq(lines[1]["phrase"], "sorry", "and the reporter's reply")
	check_eq(viewed["other_reports"], [], "no other reports about Ana")
	check_false(viewed["banned"], "not banned")
	server.chat.report("Boss", "Ana", "again", {}, 50.0)
	_send(server, "c3", "ban", {"account": "Ana"})
	viewed = _decode(_send(server, "c3", "report_view", {"id": 1})[0])
	check_eq([viewed["other_reports"].size(), viewed["banned"], viewed["banned_until"]], [1, true, -1.0], "other reports, and banned for ever")
	check_eq(_reason(_send(server, "c3", "report_view", {"id": 999})), "no such report", "an unknown id")

	server.take_changed()
	var closed := _decode(_send(server, "c3", "report_close", {"id": 1, "status": "resolved", "note": "banned"})[0])
	check_eq([closed["type"], closed["id"], closed["status"]], ["report_closed", 1, "resolved"], "resolved")
	check(server.take_changed(), "and the server knows to save")
	check_eq(_reason(_send(server, "c3", "report_close", {"id": 1, "status": "dismissed"})), "report 1 is already resolved", "only once")
	check_eq(_reason(_send(server, "c3", "report_close", {"id": 2, "status": "maybe"})), "a report is resolved or dismissed", "a bad outcome")
	_send(server, "c3", "report_close", {"id": 2, "status": "dismissed"})
	var by_status := {}
	for status in ["open", "resolved", "dismissed", "all"]:
		by_status[status] = _decode(_send(server, "c3", "reports_list", {"status": status})[0])["total"]
	check_eq(by_status, {"open": 24, "resolved": 1, "dismissed": 1, "all": 26}, "listed by status")
	var resolved: Dictionary = server.chat.report_by_id(1)
	check_eq([resolved["closed_by"], resolved["note"]], ["Boss", "banned"], "who closed it and why")

func test_reports_and_their_closing_survive_a_restart() -> void:
	var fake := {"now": 500.0}
	var opened := ServerStore.open(_dir, func() -> float: return float(fake["now"]))
	check_eq(opened["error"], "", "opens")
	var store: ServerStore = opened["store"]
	check(store.chat.word_filter.is_empty(), "no word list: no filtering")
	var manager := ServerNode.make_room_manager(store, 0.0)
	store.chat.admins.assign(["boss"])
	for pair in [["c1", "Ana"], ["c2", "Boss"]]:
		store.accounts.register(pair[1], "long-password")
		_greet(manager, pair[0])
		_send(manager, pair[0], "login", {"name": pair[1], "password": "long-password"})
	_send(manager, "c1", "report", {"about": "Cleo", "reason": "spam"})
	_send(manager, "c1", "report", {"about": "Dani", "reason": "abuse"})
	_send(manager, "c2", "report_close", {"id": 2, "status": "dismissed", "note": "nothing in it"})
	check(manager.take_changed(), "asks for a save")
	fake["now"] = 900.0
	check_eq(store.save(), "", "saved")
	FileAccess.open(store.path_of(ServerStore.WORD_FILTER_FILE), FileAccess.WRITE).store_string("# words\ndarn\n")

	var again: ServerStore = ServerStore.open(_dir, func() -> float: return 3.0)["store"]
	check_eq(again.clock.now(), 400.0, "the clock carried over")
	check_eq(again.chat.reports, store.chat.reports, "the reports, exactly")
	check_eq(str(again.chat.report_by_id(2)["status"]), "dismissed", "with the dismissal")
	check_eq(str(again.chat.report_by_id(2)["note"]), "nothing in it", "and its note")
	check_eq(again.chat.next_report_id, 3, "numbering goes on")
	check_eq(again.chat.word_filter.mask("darn"), "****", "the word list is read at start")
	check_false(FileAccess.get_file_as_string(again.path_of(ServerStore.MODERATION_FILE)).contains("darn"), "and never written into moderation.json")

	# Reports saved before N14.1 have no id or status.
	var old := ChatModeration.from_dict({"reports": [{"from": "a", "about": "b", "reason": "x", "context": {}, "at": 1.0},
		{"from": "c", "about": "d", "reason": "y", "context": {}, "at": 2.0}]})
	check_eq([old.reports[0]["id"], old.reports[1]["id"], old.reports[1]["status"], old.next_report_id], [1, 2, "open", 3], "are numbered and open")
	var bad := JSON.stringify({"format": "freevolleyball-server-moderation", "version": 1,
		"data": {"reports": [{"from": "a", "about": "b", "id": 1, "status": "maybe"}]}})
	FileAccess.open(again.path_of(ServerStore.MODERATION_FILE), FileAccess.WRITE).store_string(bad)
	var refused := ServerStore.open(_dir, func() -> float: return 0.0)
	check(refused["store"] == null and str(refused["error"]).contains(ServerStore.MODERATION_FILE), "a report with an unknown status stops the server")

## Every message N14.1 adds, both ways, survives encoding as it would on the wire.
func test_new_messages_round_trip() -> void:
	var messages := [
		ServerMessages.make("lobby_join"), ServerMessages.make("lobby_leave"),
		ServerMessages.make("lobby_chat", {"phrase": "good_game"}), ServerMessages.make("lobby_chat", {"text": "hello"}),
		ServerMessages.make("reports_list", {"status": "open", "page": 1, "page_size": 10}),
		ServerMessages.make("report_view", {"id": 3}),
		ServerMessages.make("report_close", {"id": 3, "status": "resolved", "note": "warned"}),
		ServerMessages.make("lobby_joined", {"members": 4}), ServerMessages.make("lobby_left"),
		ServerMessages.make("lobby_chat", {"from": "Ana", "text": "Good game!", "phrase": "good_game"}),
		ServerMessages.make("reports", {"reports": [{"id": 3, "from": "a", "about": "b", "reason": "x", "at": 1.5, "status": "open"}],
			"page": 0, "pages": 1, "total": 1}),
		ServerMessages.make("report", {"report": {"id": 3, "context": {"room": "", "lines": [{"from": "b", "text": "**", "to": ["a"]}]}},
			"other_reports": [], "banned": true, "banned_until": -1.0}),
		ServerMessages.make("report_closed", {"id": 3, "status": "resolved"}),
	]
	for message in messages:
		check_eq(ServerMessages.decode(ServerMessages.encode(message)), message, "%s round-trips" % message["type"])

# --- helpers --------------------------------------------------------------------------

static func _send(server: RoomManager, connection: String, type: String, fields: Dictionary) -> Array:
	return server.receive(connection, ServerMessages.encode(ServerMessages.make(type, fields)))

## Says hello on `connection`; returns the session's token. With `token`, resumes that session.
static func _greet(server: RoomManager, connection: String, token: String = "") -> String:
	var fields := {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION}
	if token != "":
		fields["token"] = token
	return str(_decode(_send(server, connection, "hello", fields)[0])["token"])

## The token of `session` (sessions are named after their first connection).
static func _token_of(server: RoomManager, session: String) -> String:
	for token in server._session_by_token:
		if server._session_by_token[token] == session:
			return token
	return ""

static func _decode(reply: Array) -> Dictionary:
	return ServerMessages.decode(reply[1])

## The error's reason in `replies`, or "" when there is none.
static func _reason(replies: Array) -> String:
	for reply in replies:
		var message := _decode(reply)
		if message["type"] == "error":
			return str(message["reason"])
	return ""

static func _targets(replies: Array) -> Array:
	var out := replies.map(func(reply: Array) -> String: return str(reply[0]))
	out.sort()
	return out

func _remove_dir() -> void:
	var path := ProjectSettings.globalize_path(_dir)
	if not DirAccess.dir_exists_absolute(path):
		return
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)
