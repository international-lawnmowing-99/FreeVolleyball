class_name RoomManager
extends RefCounted

## The server's rooms and its message handling (N1). `receive()` takes one encoded
## message from a client and returns the encoded replies, [[client id, bytes], …]; it
## never blocks. Every client must say hello with matching versions first (10.2).
##
## Rooms are head-to-head matches for now. `team_source` builds the two teams for a new
## room from its seed (a Callable(seed) -> [TeamData, TeamData]); career worlds (N9) come
## later.

var rooms: Dictionary = {}
var team_source: Callable
var rules: RulesProfile = null
var _greeted: Dictionary = {}
var _next_room: int = 1
## Sessions (N2). A connection says hello and gets a session with a secret token; a
## connection that says hello with that token later takes the same session back. Replies
## are addressed to sessions; `connection_for()` finds where a session is connected now.
## Without a transport (the loopback), a session's id is its connection's.
var _session_of: Dictionary = {}
var _connection_of: Dictionary = {}
var _session_by_token: Dictionary = {}
var _crypto := Crypto.new()

## The server's accounts (N3), or null for a server that doesn't use them.
var accounts: AccountStore = null
var _account_of: Dictionary = {}
## Chat and moderation (N14).
var chat := ChatModeration.new()
## Connections the transport should close (kicked), taken by `take_kicks()`.
var _kicks: Array[String] = []

func _init(teams_for_seed: Callable, room_rules: RulesProfile = null, account_store: AccountStore = null) -> void:
	team_source = teams_for_seed
	rules = room_rules
	accounts = account_store

## The account a session is logged in to, or "".
func account_of(client: String) -> String:
	return _account_of.get(client, "")

func receive(connection: String, bytes: PackedByteArray) -> Array:
	var client: String = _session_of.get(connection, connection)
	var message := ServerMessages.decode(bytes)
	if message.has("error"):
		return [_reply(client, "error", {"reason": message["error"]})]
	var type := str(message["type"])
	if type == "hello":
		if int(message.get("protocol", -1)) != ServerMessages.PROTOCOL_VERSION \
				or int(message.get("timeline", -1)) != MatchTimeline.SCHEMA_VERSION:
			return [_reply(client, "error", {"reason": "version mismatch: server protocol %d, timeline %d" % [
				ServerMessages.PROTOCOL_VERSION, MatchTimeline.SCHEMA_VERSION]})]
		var token := str(message.get("token", ""))
		var resumed := token != "" and _session_by_token.has(token)
		if resumed:
			client = _session_by_token[token]
		else:
			token = _crypto.generate_random_bytes(16).hex_encode()
			_session_by_token[token] = client
		_session_of[connection] = client
		_connection_of[client] = connection
		_greeted[client] = true
		var replies: Array = [_reply(client, "welcome", {"protocol": ServerMessages.PROTOCOL_VERSION,
			"token": token, "resumed": resumed})]
		if resumed:
			for code in rooms:
				var room: MatchRoom = rooms[code]
				if room.slot_of(client) != "":
					room.rejoin(client, int(message.get("have", {}).get(code, 0)))
					replies.append(_reply(client, "room", {"room": code, "slot": room.slot_of(client),
						"team_names": room.sim.timeline.team_names.duplicate()}))
					replies.append_array(_encode_all(room.catch_up()))
		return replies
	if not _greeted.has(client):
		return [_reply(client, "error", {"reason": "say hello first"})]
	match type:
		"register", "login":
			if accounts == null:
				return [_reply(client, "error", {"reason": "this server has no accounts"})]
			var now := Time.get_unix_time_from_system()
			if type == "register":
				var problem := accounts.register(str(message.get("name", "")), str(message.get("password", "")))
				if problem != "":
					return [_reply(client, "error", {"reason": problem})]
				return [_reply(client, "registered", {"name": str(message["name"])})]
			if message.has("account_token"):
				var name := accounts.account_for_token(str(message["account_token"]), now)
				if name == "":
					return [_reply(client, "error", {"reason": "the login has expired"})]
				if chat.is_banned(name, now):
					return [_reply(client, "error", {"reason": "this account is banned"})]
				_account_of[client] = name
				return [_reply(client, "logged_in", {"name": name, "token": str(message["account_token"])})]
			if chat.is_banned(str(message.get("name", "")), now):
				return [_reply(client, "error", {"reason": "this account is banned"})]
			var login := accounts.login(str(message.get("name", "")), str(message.get("password", "")), now)
			if login.has("error"):
				return [_reply(client, "error", {"reason": login["error"]})]
			_account_of[client] = str(login["name"])
			return [_reply(client, "logged_in", login)]
		"chat":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null or room.slot_of(client) == "":
				return [_reply(client, "error", {"reason": "you are not seated in this room"})]
			var sender := _speaker(client)
			var line := chat.compose(sender, message)
			if line.has("error"):
				return [_reply(client, "error", {"reason": line["error"]})]
			line["room"] = room.code
			var replies: Array = []
			var by_name := {}
			for seat in room.seats.values():
				if seat != "" and seat != client:
					by_name[_speaker(seat)] = seat
			for listener in chat.recipients(sender, by_name.keys(), accounts):
				replies.append(_reply(by_name[listener], "chat", line))
			return replies
		"report":
			var problem := chat.report(_speaker(client), str(message.get("about", "")), str(message.get("reason", "")),
				{"room": str(message.get("room", ""))}, Time.get_unix_time_from_system())
			return [_reply(client, "error", {"reason": problem})] if problem != "" else [_reply(client, "reported", {})]
		"kick", "ban":
			var admin := account_of(client)
			var target := str(message.get("account", ""))
			if not chat.is_admin(admin):
				return [_reply(client, "error", {"reason": "only an admin can do that"})]
			if type == "ban":
				var problem := chat.ban(admin, target, float(message.get("seconds", INF)), Time.get_unix_time_from_system())
				if problem != "":
					return [_reply(client, "error", {"reason": problem})]
			for session in _account_of.keys():
				if str(_account_of[session]).to_lower() == target.to_lower():
					var target_connection := connection_for(session)
					if target_connection != "":
						_kicks.append(target_connection)
			return [_reply(client, "done", {"action": type, "account": target})]
		"create_room":
			var room := create_room(int(message.get("seed", 1)))
			return [_reply(client, "room", {"room": room.code, "slot": ""})]
		"join":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null:
				return [_reply(client, "error", {"reason": "no such room"})]
			var problem := room.join(client, str(message.get("slot", "")))
			if problem != "":
				return [_reply(client, "error", {"reason": problem})]
			return [_reply(client, "room", {"room": room.code, "slot": str(message["slot"]),
				"team_names": room.sim.timeline.team_names.duplicate()})]
		"command":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null:
				return [_reply(client, "error", {"reason": "no such room"})]
			var problem := room.submit(client, message.get("command", {}))
			return [_reply(client, "command_result", {"room": room.code, "problem": problem})]
		"answer":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null:
				return [_reply(client, "error", {"reason": "no such room"})]
			var problem := room.answer(client, message.get("answer", {}), str(message.get("key", "")))
			if problem == MatchRoom.STALE:
				return []
			if problem != "":
				return [_reply(client, "error", {"reason": problem})]
			return _encode_all(room.advance())
		"advance":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null:
				return [_reply(client, "error", {"reason": "no such room"})]
			if room.slot_of(client) == "":
				return [_reply(client, "error", {"reason": "you are not seated in this room"})]
			return _encode_all(room.advance())
	return [_reply(client, "error", {"reason": "unknown message type '%s'" % type})]

## A connection closed. Its session (and its login) stays (it may come back with its token); meanwhile
## the AI covers its seats.
func connection_closed(connection: String) -> void:
	var client: String = _session_of.get(connection, connection)
	_session_of.erase(connection)
	if _connection_of.get(client, "") == connection:
		_connection_of.erase(client)
	for code in rooms:
		(rooms[code] as MatchRoom).leave(client)

## Connections to close now (kicked or banned); the transport takes them each poll.
func take_kicks() -> Array[String]:
	var kicks := _kicks.duplicate()
	_kicks.clear()
	return kicks

## Who a session speaks as in chat: its account, else its session id.
func _speaker(client: String) -> String:
	var account := account_of(client)
	return account if account != "" else client

## Where a session is connected now, or "" if nowhere.
func connection_for(client: String) -> String:
	return _connection_of.get(client, "")

func create_room(seed_value: int) -> MatchRoom:
	var teams: Array = team_source.call(seed_value)
	var sim := MatchSimulation.new(teams[0], teams[1], seed_value, null, rules)
	sim.record_detail = false
	var room := MatchRoom.new("R%04d" % _next_room, sim)
	_next_room += 1
	rooms[room.code] = room
	return room

func _reply(client: String, type: String, fields: Dictionary) -> Array:
	return [client, ServerMessages.encode(ServerMessages.make(type, fields))]

static func _encode_all(messages: Array) -> Array:
	var encoded: Array = []
	for pair in messages:
		encoded.append([pair[0], ServerMessages.encode(pair[1])])
	return encoded
