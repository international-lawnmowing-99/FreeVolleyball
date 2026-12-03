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

func _init(teams_for_seed: Callable, room_rules: RulesProfile = null) -> void:
	team_source = teams_for_seed
	rules = room_rules

func receive(client: String, bytes: PackedByteArray) -> Array:
	var message := ServerMessages.decode(bytes)
	if message.has("error"):
		return [_reply(client, "error", {"reason": message["error"]})]
	var type := str(message["type"])
	if type == "hello":
		if int(message.get("protocol", -1)) != ServerMessages.PROTOCOL_VERSION \
				or int(message.get("timeline", -1)) != MatchTimeline.SCHEMA_VERSION:
			return [_reply(client, "error", {"reason": "version mismatch: server protocol %d, timeline %d" % [
				ServerMessages.PROTOCOL_VERSION, MatchTimeline.SCHEMA_VERSION]})]
		_greeted[client] = true
		return [_reply(client, "welcome", {"protocol": ServerMessages.PROTOCOL_VERSION})]
	if not _greeted.has(client):
		return [_reply(client, "error", {"reason": "say hello first"})]
	match type:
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
			var problem := room.answer(client, message.get("answer", {}))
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
