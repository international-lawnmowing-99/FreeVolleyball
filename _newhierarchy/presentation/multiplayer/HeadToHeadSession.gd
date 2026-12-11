class_name HeadToHeadSession
extends RefCounted

## A head-to-head match on a server, as the game's client sees it (N4): connecting, an
## account (optional), making a room or joining one with its code, the match (the streamed
## timeline, which only grows: seam 6, and the decision clock) and the result. It holds only
## what the server sent and only talks to it through messages (docs/protocol.md); the
## screens (HeadToHeadScreen, HeadToHeadMatchView) read it and call its methods.
##
## In-rally decisions are answered with the AI's choice (the client's own provider, as
## WebSocketMatchClient does): a full-speed match has no in-rally input until coach shouts
## (N5). Between rallies the manager's calls go to the server as MatchCommand data.
##
## Call `poll()` often (the screen does every frame); it never blocks.

## The timeline grew: `from` is the index of the first new event.
signal events_arrived(from: int)
## Anything else changed: the phase, the account, the clock, a message to show.
signal changed

enum Phase { OFFLINE, CONNECTING, LOBBY, WAITING, MATCH, RESULT }

## The decision clock a room made here asks for (docs/multiplayer.md §4: about 10 s).
const DEFAULT_DECISION_CLOCK := 10.0

var phase: Phase = Phase.OFFLINE
var client: WebSocketMatchClient
## The account logged in to, or "".
var account: String = ""
## The room's code and the decision clock it plays with (0: none).
var room_code: String = ""
var decision_clock: float = 0.0
## The latest line for the player: a refusal, a call accepted, where things stand.
var status: String = ""
## The finished match's box score and sets [a, b], once it is over.
var result: MatchResult = null
var sets: Array = [0, 0]
## Accepted calls and refusals, in order (for tests and the screen): [{"problem"}…].
var command_results: Array = []
## Seconds since start, on the clock the session runs on (injected for tests).
var clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0
var _deadline: float = -1.0
var _password_for_login: String = ""
var _connect_started: float = 0.0
## How long a connection may take before the session gives up (seconds).
const CONNECT_TIMEOUT := 10.0

func timeline() -> MatchTimeline:
	return client.timeline if client != null else MatchTimeline.new()

## Our side in the match ("a" made the room, "b" joined it), or "".
func slot() -> String:
	return client.slot if client != null else ""

func connect_to(url: String) -> String:
	disconnect_from_server()
	if not (url.begins_with("ws://") or url.begins_with("wss://")):
		return _say("a server address starts with ws:// or wss://")
	client = WebSocketMatchClient.new(url)
	client.message_received.connect(_on_message)
	if client.connect_to_server() != OK:
		client = null
		return _say("can't connect to %s" % url)
	phase = Phase.CONNECTING
	_connect_started = clock.call()
	return _say("Connecting to %s…" % url)

func disconnect_from_server() -> void:
	if client != null:
		client.disconnect_from_server()
		client.message_received.disconnect(_on_message)
	client = null
	phase = Phase.OFFLINE
	account = ""
	_reset_room()

func poll() -> void:
	if client == null:
		return
	client.poll()
	if phase == Phase.CONNECTING and client.token != "":
		phase = Phase.LOBBY
		_say("Connected.")
	elif phase != Phase.OFFLINE and client.is_closed() and phase != Phase.CONNECTING:
		phase = Phase.OFFLINE
		_say("The connection closed.")
	elif phase == Phase.CONNECTING and (client.is_closed() or clock.call() - _connect_started > CONNECT_TIMEOUT):
		disconnect_from_server()
		_say("Couldn't reach the server.")

# --- Account (optional) ---------------------------------------------------------------

func register(name: String, password: String) -> void:
	_password_for_login = password
	client.send("register", {"name": name, "password": password})

func login(name: String, password: String) -> void:
	client.send("login", {"name": name, "password": password})

# --- Lobby ----------------------------------------------------------------------------

## Makes a room and takes its first seat; the code goes to the opponent. The teams come from
## the server's own source for a seed (the dedicated server's two generated squads) until
## N7.1's team choice.
func create_match(clock_seconds: float = DEFAULT_DECISION_CLOCK, seed_value: int = -1) -> void:
	_reset_room()
	if seed_value < 0:
		seed_value = randi() % 1000000 + 1
	client.send("create_room", {"seed": seed_value, "decision_clock": clock_seconds})

## Joins the room with `code` in its second seat.
func join_match(code: String) -> void:
	_reset_room()
	room_code = code.strip_edges().to_upper()
	if room_code == "":
		_say("type the code your opponent gave you")
		return
	client.room = room_code
	client.send("join", {"slot": "b"})

## Back to the lobby after a match (or leaving a room before it started).
func back_to_lobby() -> void:
	_reset_room()
	if client != null and client.token != "":
		phase = Phase.LOBBY
	changed.emit()

# --- The match ------------------------------------------------------------------------

## Ready for the next rally (with a decision clock, the next rally starts when both are).
func say_ready() -> void:
	if phase == Phase.MATCH:
		client.send("advance")

## A between-rally call, as MatchCommand data for our own team.
func send_command(command: Dictionary) -> void:
	if phase == Phase.MATCH:
		client.send("command", {"command": command})

## Seconds left on the decision clock, or -1 when it isn't running.
func seconds_left() -> float:
	if _deadline < 0.0:
		return -1.0
	return maxf(0.0, _deadline - float(clock.call()))

func _reset_room() -> void:
	room_code = ""
	decision_clock = 0.0
	result = null
	sets = [0, 0]
	command_results.clear()
	_deadline = -1.0
	if client != null:
		client.room = ""
		client.slot = ""
		client.finished = false
		client.timeline = MatchTimeline.new()

func _on_message(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"registered":
			_say("Registered %s." % message.get("name", ""))
			login(str(message.get("name", "")), _password_for_login)
			_password_for_login = ""
		"logged_in":
			account = str(message.get("name", ""))
			_say("Logged in as %s." % account)
		"room":
			room_code = str(message.get("room", room_code))
			decision_clock = float(message.get("decision_clock", decision_clock))
			if str(message.get("slot", "")) == "":
				# Our own new room: take its first seat.
				client.send("join", {"slot": "a"})
				return
			if client.slot == "a":
				phase = Phase.WAITING
				_say("Room %s. Give the code to your opponent." % room_code)
			else:
				phase = Phase.MATCH
				_say("Joined %s." % room_code)
		"events":
			if phase == Phase.WAITING:
				phase = Phase.MATCH
			var count: int = (message.get("events", []) as Array).size()
			events_arrived.emit(client.timeline.size() - count)
		"clock":
			if phase == Phase.WAITING:
				phase = Phase.MATCH
				_say("Your opponent is here.")
			_deadline = float(clock.call()) + float(message.get("left", 0.0))
			changed.emit()
		"command_result":
			var problem := str(message.get("problem", ""))
			command_results.append({"problem": problem})
			_say("Done: it takes effect before the next rally." if problem == "" else problem)
		"match_end":
			sets = (message.get("sets", [0, 0]) as Array).duplicate()
			var data: Variant = message.get("result", {})
			result = MatchResult.from_dict(data) if data is Dictionary and not data.is_empty() else null
			_deadline = -1.0
			phase = Phase.RESULT
			_say("Full time.")
		"error":
			_say(str(message.get("reason", "")))

func _say(text: String) -> String:
	status = text
	changed.emit()
	return text
