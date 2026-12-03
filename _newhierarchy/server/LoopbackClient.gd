class_name LoopbackClient
extends RefCounted

## An in-process client (N1) that talks to a RoomManager through the encoded message
## layer, with no network. It keeps only its own view: the timeline events it was sent.
## By default it answers every decision with the AI's choice; `answer_with` can be set to
## a Callable(request) -> answer to play differently.

var id: String
var server: RoomManager
var room: String = ""
var slot: String = ""
var timeline := MatchTimeline.new()
var finished: bool = false
var errors: Array[String] = []
var last_command_problem: String = ""
var answer_with: Callable
var _inbox: Array = []

func _init(client_id: String, room_manager: RoomManager) -> void:
	id = client_id
	server = room_manager

func send(type: String, fields: Dictionary = {}) -> void:
	var message := ServerMessages.make(type, fields)
	if room != "" and not message.has("room"):
		message["room"] = room
	for pair in server.receive(id, ServerMessages.encode(message)):
		_inbox.append(pair)

## Handles the replies addressed to `client` from `inbox` (and drops them), answering any
## decision it is asked. Returns how many messages it handled.
static func deliver(clients: Array, inbox: Array) -> int:
	var handled := 0
	while not inbox.is_empty():
		var pair: Array = inbox.pop_front()
		for client in clients:
			if client.id == pair[0]:
				client._handle(ServerMessages.decode(pair[1]), inbox)
				handled += 1
	return handled

func take_outbox() -> Array:
	var out := _inbox
	_inbox = []
	return out

func _handle(message: Dictionary, inbox: Array) -> void:
	match str(message.get("type", "")):
		"room":
			room = str(message["room"])
			slot = str(message.get("slot", ""))
			if message.has("team_names"):
				timeline.team_names = (message["team_names"] as Dictionary).duplicate()
		"events":
			for data in message["events"]:
				timeline.append(TimelineEvent.from_dict(data))
		"decision":
			var request: Dictionary = message["request"]
			var answer: Dictionary = answer_with.call(request) if answer_with.is_valid() \
				else {"choice": request.get("ai_choice")}
			send("answer", {"answer": answer, "key": str(message.get("key", ""))})
			inbox.append_array(take_outbox())
		"command_result":
			last_command_problem = str(message.get("problem", ""))
		"match_end":
			finished = true
		"error":
			errors.append(str(message.get("reason", "")))
