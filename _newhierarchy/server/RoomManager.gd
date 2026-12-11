class_name RoomManager
extends RefCounted

## The server's rooms and its message handling (N1). `receive()` takes one encoded
## message from a client and returns the encoded replies, [[client id, bytes], …]; it
## never blocks. Every client must say hello with matching versions first (docs/multiplayer.md §2).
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
## Session expiry (N2.1): a session that stays disconnected for SESSION_EXPIRY seconds is
## forgotten with its token, so it can't be resumed; its seats stay with the AI cover and
## its login ends. A first guess: long enough to come back to a match after a dropped
## connection or a restart, short enough that tokens don't pile up.
const SESSION_EXPIRY := 24.0 * 3600.0
## Session -> when its last connection closed, on the clock tick() is given.
var _closed_at: Dictionary = {}
## The time of the last tick(), for stamping closed connections.
var _now: float = 0.0

## The server's accounts (N3), or null for a server that doesn't use them.
var accounts: AccountStore = null
var _account_of: Dictionary = {}
## Chat and moderation (N14).
var chat := ChatModeration.new()
## Connections the transport should close (kicked), taken by `take_kicks()`.
var _kicks: Array[String] = []
## Whether accounts, the ladder or moderation changed since `take_changed()` last asked, so
## the dedicated server knows when to save them (N8.2).
var _changed: bool = false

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
		_closed_at.erase(client)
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
				_changed = true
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
			_changed = true  # a new login token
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
			if problem != "":
				return [_reply(client, "error", {"reason": problem})]
			_changed = true
			return [_reply(client, "reported", {})]
		"kick", "ban":
			var admin := account_of(client)
			var target := str(message.get("account", ""))
			if not chat.is_admin(admin):
				return [_reply(client, "error", {"reason": "only an admin can do that"})]
			if type == "ban":
				var problem := chat.ban(admin, target, float(message.get("seconds", INF)), Time.get_unix_time_from_system())
				if problem != "":
					return [_reply(client, "error", {"reason": problem})]
				_changed = true
			for session in _account_of.keys():
				if str(_account_of[session]).to_lower() == target.to_lower():
					var target_connection := connection_for(session)
					if target_connection != "":
						_kicks.append(target_connection)
			return [_reply(client, "done", {"action": type, "account": target})]
		"invite":
			return _invite(client, message)
		"accept":
			return _accept(client, message)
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
			var command_data: Dictionary = message.get("command", {})
			var problem := room.submit(client, command_data)
			if problem == "" and str(command_data.get("type", "")).to_lower() == "timeout":
				room.pause_clock(room.sim.rules.timeout_seconds)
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
			var answered := _encode_all(room.advance())
			_after_advance(room)
			return answered
		"advance":
			var room: MatchRoom = rooms.get(str(message.get("room", "")))
			if room == null:
				return [_reply(client, "error", {"reason": "no such room"})]
			if room.slot_of(client) == "":
				return [_reply(client, "error", {"reason": "you are not seated in this room"})]
			if room.decision_clock > 0.0:
				# With a decision clock, asking to play on means "I'm ready".
				var readied := _encode_all(room.ready(client, _now))
				_after_advance(room)
				return readied
			var advanced := _encode_all(room.advance())
			_after_advance(room)
			return advanced
	return [_reply(client, "error", {"reason": "unknown message type '%s'" % type})]

## Runs every room's decision clock (N4); the transport calls this each poll. Returns the
## encoded messages to send.
func tick(now: float) -> Array:
	_now = now
	expire_sessions(now)
	if ladder != null:
		var before := [ladder.period_length, ladder.period_start]
		if rating_period > 0.0 and ladder.period_length != rating_period:
			ladder.set_period_length(rating_period, now)
		if ladder.advance(now) > 0 or [ladder.period_length, ladder.period_start] != before:
			_changed = true
	var out: Array = []
	for code in rooms:
		var room: MatchRoom = rooms[code]
		out.append_array(_encode_all(room.tick(now)))
		_after_advance(room)
	return out

## A connection closed. Its session (and its login) stays (it may come back with its token); meanwhile
## the AI covers its seats.
func connection_closed(connection: String) -> void:
	var client: String = _session_of.get(connection, connection)
	_session_of.erase(connection)
	if _connection_of.get(client, "") == connection:
		_connection_of.erase(client)
		_closed_at[client] = _now
	for code in rooms:
		(rooms[code] as MatchRoom).leave(client)

## Forgets sessions disconnected for longer than SESSION_EXPIRY by `now` (tick()'s clock):
## their tokens, greetings and logins. Returns the sessions forgotten.
func expire_sessions(now: float) -> Array[String]:
	var expired: Array[String] = []
	for client in _closed_at.keys():
		if now - float(_closed_at[client]) < SESSION_EXPIRY or _connection_of.has(client):
			continue
		expired.append(client)
		_closed_at.erase(client)
		_greeted.erase(client)
		_account_of.erase(client)
		for token in _session_by_token.keys():
			if _session_by_token[token] == client:
				_session_by_token.erase(token)
	return expired

## Whether anything worth saving changed since the last call (N8.2); clears the flag.
func take_changed() -> bool:
	var was := _changed
	_changed = false
	return was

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
	return create_room_with(teams[0], teams[1], seed_value)

func create_room_with(team_a: TeamData, team_b: TeamData, seed_value: int) -> MatchRoom:
	var sim := MatchSimulation.new(team_a, team_b, seed_value, null, rules)
	sim.record_detail = false
	var room := MatchRoom.new("R%04d" % _next_room, sim)
	_next_room += 1
	rooms[room.code] = room
	return room

# --- Lobby (N4) ---------------------------------------------------------------------

## The server's world, for choosing teams in the lobby ("club:<id>" or "national:<nation>").
var world: SimulationWorldState = null
## The ranked ladder (N8); ranked rooms report their result to it.
var ladder: RankedLadder = null
## The rating period the server was started with (N8.1, seconds), or 0 to keep the ladder's
## own (a loaded ladder's saved length, or closing periods by hand). tick() applies it to the
## ladder and closes the ladder's periods as their time comes, on tick()'s clock.
var rating_period: float = 0.0
## Invite code -> {"host", "team", "ranked"}.
var invites: Dictionary = {}
## Room code -> {"a": account, "b": account, "ranked": bool, "recorded": bool}.
var _room_players: Dictionary = {}
const INVITE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

## The world's team for a lobby key, or null.
func team_for(key: String) -> TeamData:
	if world == null:
		return null
	if key.begins_with("national:"):
		return world.national_team_by_nation.get(key.trim_prefix("national:"))
	if key.begins_with("club:"):
		for club in world.clubs:
			if club.id == key.trim_prefix("club:"):
				return club.team
	return null

func _invite(client: String, message: Dictionary) -> Array:
	var team_key := str(message.get("team", ""))
	if team_for(team_key) == null:
		return [_reply(client, "error", {"reason": "no such team"})]
	var ranked := bool(message.get("ranked", false))
	if ranked and (account_of(client) == "" or ladder == null):
		return [_reply(client, "error", {"reason": "ranked matches need a login and a ladder"})]
	var code := ""
	while code == "" or invites.has(code):
		code = ""
		for byte in _crypto.generate_random_bytes(6):
			code += INVITE_ALPHABET[byte % INVITE_ALPHABET.length()]
	invites[code] = {"host": client, "team": team_key, "ranked": ranked}
	return [_reply(client, "invite", {"code": code})]

func _accept(client: String, message: Dictionary) -> Array:
	var code := str(message.get("code", "")).to_upper()
	if not invites.has(code):
		return [_reply(client, "error", {"reason": "no such invite"})]
	var invite: Dictionary = invites[code]
	var host := str(invite["host"])
	if host == client:
		return [_reply(client, "error", {"reason": "that's your own invite"})]
	if accounts != null and accounts.blocked_between(_speaker(host), _speaker(client)):
		return [_reply(client, "error", {"reason": "no such invite"})]
	var guest_team := team_for(str(message.get("team", "")))
	if guest_team == null:
		return [_reply(client, "error", {"reason": "no such team"})]
	var host_team := team_for(str(invite["team"]))
	if host_team == guest_team:
		return [_reply(client, "error", {"reason": "choose a different team from your opponent"})]
	if bool(invite["ranked"]) and account_of(client) == "":
		return [_reply(client, "error", {"reason": "ranked matches need a login"})]
	invites.erase(code)
	var room := create_room_with(host_team, guest_team, absi(hash([code, host, client])))
	room.join(host, "a")
	room.join(client, "b")
	_room_players[room.code] = {"a": account_of(host), "b": account_of(client), "ranked": bool(invite["ranked"]), "recorded": false}
	var names := room.sim.timeline.team_names.duplicate()
	return [_reply(host, "room", {"room": room.code, "slot": "a", "team_names": names}),
		_reply(client, "room", {"room": room.code, "slot": "b", "team_names": names})]

## After a room plays on: a finished ranked match goes to the ladder, once.
func _after_advance(room: MatchRoom) -> void:
	var players: Dictionary = _room_players.get(room.code, {})
	if players.is_empty() or not room.sim.match_over or bool(players["recorded"]):
		return
	players["recorded"] = true
	if bool(players["ranked"]) and ladder != null and players["a"] != "" and players["b"] != "":
		var winner := room.sim.score.get_match_winner()
		var a_won := winner == room.sim.team_a
		ladder.record(players["a"] if a_won else players["b"], players["b"] if a_won else players["a"], _now)
		_changed = true

func _reply(client: String, type: String, fields: Dictionary) -> Array:
	return [client, ServerMessages.encode(ServerMessages.make(type, fields))]

static func _encode_all(messages: Array) -> Array:
	var encoded: Array = []
	for pair in messages:
		encoded.append([pair[0], ServerMessages.encode(pair[1])])
	return encoded
