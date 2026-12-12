class_name WebSocketMatchClient
extends RefCounted

## A headless client over WebSocket (N2), for tests and bots: it says hello (with its
## session token when reconnecting, and how many events it already has), keeps only its
## own view (the timeline it was sent), and answers decisions with the AI's choice unless
## `answer_with` is set. Call `poll()` often. For a `wss://` url, `tls_options` is the client's
## TLSOptions (null means TLSOptions.client(): the system's trusted certificates).

## Every message from the server, after the client has kept what it keeps (N4: the game's
## head-to-head screens follow the rest, such as logins, the clock and the result).
signal message_received(message: Dictionary)

var url: String
var token: String = ""
var room: String = ""
var slot: String = ""
var timeline := MatchTimeline.new()
var finished: bool = false
var welcomed: bool = false
var errors: Array[String] = []
var answers_sent: int = 0
var answer_with: Callable
var tls_options: TLSOptions = null
var _peer: WebSocketPeer
var _pending: Array = []

func _init(server_url: String) -> void:
	url = server_url

func connect_to_server() -> Error:
	_peer = WebSocketPeer.new()
	_peer.inbound_buffer_size = ServerMessages.MAX_BYTES * 4
	welcomed = false
	return _peer.connect_to_url(url, tls_options)

func disconnect_from_server() -> void:
	if _peer != null:
		_peer.close()

func is_open() -> bool:
	return _peer != null and _peer.get_ready_state() == WebSocketPeer.STATE_OPEN

func is_closed() -> bool:
	return _peer == null or _peer.get_ready_state() == WebSocketPeer.STATE_CLOSED

func send(type: String, fields: Dictionary = {}) -> void:
	var message := ServerMessages.make(type, fields)
	if room != "" and not message.has("room"):
		message["room"] = room
	if is_open():
		_peer.send(ServerMessages.encode(message))
	else:
		_pending.append(message)

func poll() -> void:
	if _peer == null:
		return
	_peer.poll()
	if not is_open():
		return
	if not welcomed and _pending.is_empty():
		var hello := {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION}
		if token != "":
			hello["token"] = token
			hello["have"] = {room: timeline.size()}
		_pending.append(ServerMessages.make("hello", hello))
		welcomed = true
	for message in _pending:
		_peer.send(ServerMessages.encode(message))
	_pending.clear()
	while _peer.get_available_packet_count() > 0:
		_handle(ServerMessages.decode(_peer.get_packet()))

func _handle(message: Dictionary) -> void:
	_handle_own(message)
	message_received.emit(message)

func _handle_own(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"welcome":
			token = str(message.get("token", token))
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
			var answer: Dictionary = answer_with.call(request) if answer_with.is_valid() else {"choice": request.get("ai_choice")}
			answers_sent += 1
			send("answer", {"answer": answer, "key": str(message.get("key", ""))})
		"match_end":
			finished = true
		"error":
			errors.append(str(message.get("reason", "")))
