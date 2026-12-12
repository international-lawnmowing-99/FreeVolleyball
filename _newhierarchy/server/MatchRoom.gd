class_name MatchRoom
extends RefCounted

## One head-to-head match on the server (N1). The server owns the MatchSimulation; each
## seat's client sends commands and decision answers and receives the timeline as it grows
## (seam 6), never the simulation itself. A seat's in-rally decisions come from a
## ScriptedDecisionProvider, so the match stops at that seat's decisions (seam 3) until the
## client answers; an empty seat is played by the AI.
##
## The room never blocks: `advance()` plays points until a decision is pending, the match
## ends, or `points_per_advance` points have been played, and returns the messages to send.

## The decision kinds a seated client answers (M7b's kinds).
const ANSWERED_KINDS: Array[String] = ["serve_plan", "receiver", "dog_shot", "set_option", "dump", "attack_type", "attack", "block"]

var code: String = ""
var sim: MatchSimulation
## slot ("a"/"b") -> client id, "" while the seat is empty.
var seats: Dictionary = {"a": "", "b": ""}
var points_per_advance: int = 1
## Seated clients who have dropped out (N2): their seat is played by the AI until they
## come back.
var away: Dictionary = {}
## client id -> how many timeline events they have been sent.
var _sent_events: Dictionary = {}
## The between-rally decision clock (N4, docs/multiplayer.md §4), in seconds; 0 turns it off and the
## room plays on whenever asked. With it on, the next rally starts when every present
## seated client is ready, or when the clock runs out, whichever is first; a timeout stops
## the clock for its length.
var decision_clock: float = 0.0
## N4: a room whose managers watch every rally on a client (a room a client made with a
## decision clock). Its clock waits until both seats are filled, starts only once a rally has
## been played out (not while a seat's in-rally answer is awaited), and adds the rally's own
## length to the window, so a manager watching the rally at normal speed still has the whole
## clock afterwards. Each time it starts or a timeout stops it, the seats get a `clock`
## message with the seconds left.
var watched: bool = false
var _clock_started: float = -1.0
## Watched rooms: the first timeline event of the rally being played, and since when a
## pending in-rally answer has been awaited (one that never comes is retried after the
## clock's length, as the plain clock retries by playing on).
var _rally_from: int = 0
var _awaited_since: float = -1.0
var _clock_extra: float = 0.0
var _ready: Dictionary = {}
var _answered: Dictionary = {}

func _init(room_code: String, simulation: MatchSimulation) -> void:
	code = room_code
	sim = simulation

## Seats `client` in `slot`; their decisions come from them from now on. "" when done.
func join(client: String, slot: String) -> String:
	if not seats.has(slot):
		return "no seat '%s'" % slot
	if seats[slot] != "" and seats[slot] != client:
		return "seat %s is taken" % slot
	seats[slot] = client
	away.erase(client)
	var kinds: Array[String] = ANSWERED_KINDS.duplicate()
	sim.set_decision_provider(slot, ScriptedDecisionProvider.new(kinds))
	if not _sent_events.has(client):
		_sent_events[client] = 0
	return ""

## A seated client dropped out: the AI covers their seat (seam 7's standing orders will
## shape it once managers have them), so the match can go on without them.
func leave(client: String) -> void:
	var slot := slot_of(client)
	if slot == "":
		return
	away[client] = true
	sim.set_decision_provider(slot, DecisionProvider.new())

## A client who dropped out is back, holding `have` timeline events: they take their seat
## back from the next decision on, and get the events they missed with the next messages.
func rejoin(client: String, have: int) -> String:
	var slot := slot_of(client)
	if slot == "":
		return "you have no seat in this room"
	_sent_events[client] = clampi(have, 0, sim.timeline.size())
	return join(client, slot)

func slot_of(client: String) -> String:
	for slot in seats:
		if seats[slot] == client:
			return slot
	return ""

## A between-rally command from a seated client, for its own team only.
func submit(client: String, command_data: Dictionary) -> String:
	var command := MatchCommand.from_dict(command_data)
	if command == null:
		return "not a command"
	if command.team_slot != slot_of(client):
		return "you can only give commands for your own team"
	return sim.submit_command(command)

## Answers carry the key of the request they answer; one for any other request (a repeat,
## or one overtaken by events) is stale and ignored.
const STALE := "stale"

## An answer to the pending decision, from the client whose decision it is.
func answer(client: String, answer_data: Dictionary, for_key: String = "") -> String:
	if sim.awaiting_decision.is_empty():
		return STALE
	var key := request_key(sim.awaiting_decision)
	if (for_key != "" and for_key != key) or _answered.has(key):
		return STALE
	if str(sim.awaiting_decision.get("team", "")) != slot_of(client):
		return "it is not your decision"
	_answered[key] = true
	return sim.answer_decision(answer_data)

static func request_key(request: Dictionary) -> String:
	return "%d|%d" % [int(request.get("rally", 0)), int(request.get("index", 0))]

## A seated client is ready for the next rally. Returns the messages to send (the rally,
## if everyone is now ready).
func ready(client: String, now: float) -> Array:
	if slot_of(client) == "":
		return []
	_ready[client] = true
	return tick(now)

## Plays the next rally if the decision clock allows it; call it often.
func tick(now: float) -> Array:
	if decision_clock <= 0.0 or sim.match_over:
		return []
	if watched:
		return _tick_watched(now)
	if _clock_started < 0.0:
		_clock_started = now
	var everyone_ready := true
	for client in _clients():
		everyone_ready = everyone_ready and _ready.has(client)
	if not everyone_ready and now - _clock_started < decision_clock + _clock_extra:
		return []
	_ready.clear()
	_clock_extra = 0.0
	_clock_started = -1.0
	var out := advance()
	_clock_started = now
	return out

## The watched room's clock (see `watched`).
func _tick_watched(now: float) -> Array:
	if seats["a"] == "" or seats["b"] == "":
		return []
	if not sim.awaiting_decision.is_empty():
		# Mid-rally: the between-rally clock hasn't started.
		if _awaited_since < 0.0:
			_awaited_since = now
		elif now - _awaited_since >= decision_clock:
			_awaited_since = -1.0
			return advance()
		return []
	_awaited_since = -1.0
	var out: Array = []
	if _clock_started < 0.0:
		_clock_started = now
		_clock_extra += watching_time(_rally_from)
		out.append_array(clock_messages(now))
	var everyone_ready := true
	for client in _clients():
		everyone_ready = everyone_ready and _ready.has(client)
	if not everyone_ready and now - _clock_started < decision_clock + _clock_extra:
		return out
	_ready.clear()
	_clock_extra = 0.0
	_clock_started = -1.0
	_rally_from = sim.timeline.size()
	out.append_array(advance())
	return out

## How long the events from `from` on take to watch at normal speed: from the first new
## rally's start (the timeline's pause between rallies is skipped, as clients skip it) to the
## last event.
func watching_time(from: int) -> float:
	var events := sim.timeline.events
	if from >= events.size():
		return 0.0
	var start := events[from].time
	for i in range(from, events.size()):
		if events[i].type == "rally_start":
			start = events[i].time
			break
	return maxf(0.0, events.back().time - start)

## Seconds left on the decision clock at `now` (the whole clock when it hasn't started).
func clock_left(now: float) -> float:
	if decision_clock <= 0.0:
		return 0.0
	if _clock_started < 0.0:
		return decision_clock + _clock_extra
	return maxf(0.0, decision_clock + _clock_extra - (now - _clock_started))

## A `clock` message to each present seat: the seconds left before the next rally.
func clock_messages(now: float) -> Array:
	var out: Array = []
	if decision_clock <= 0.0 or sim.match_over:
		return out
	for client in _clients():
		out.append([client, ServerMessages.make("clock", {"room": code, "left": clock_left(now),
			"rally": sim.rally_number})])
	return out

## A timeout called between rallies pauses the clock for its length.
func pause_clock(seconds: float) -> void:
	_clock_extra += seconds

## The events each present client is missing, without playing on.
func catch_up() -> Array:
	var out: Array = []
	_stream(out)
	return out

## Plays on and returns [[client id, message], …] to send.
func advance() -> Array:
	var out: Array = []
	_stream(out)
	var played := 0
	while not sim.match_over and played < points_per_advance:
		var point: Dictionary = sim.play_point()
		_stream(out)
		if str(point.get("type", "")) == "awaiting_decision":
			# Asked again on every advance until answered, so a lost message can't stall
			# the room; repeated answers are stale and ignored.
			var request: Dictionary = sim.awaiting_decision
			var client: String = seats.get(str(request.get("team", "")), "")
			if client != "" and not away.has(client) and not _answered.has(request_key(request)):
				out.append([client, ServerMessages.make("decision", {"room": code, "request": request.duplicate(true),
					"key": request_key(request)})])
			return out
		played += 1
	if sim.match_over:
		var sets := [int(sim.score.sets_won[sim.team_a]), int(sim.score.sets_won[sim.team_b])]
		# The box score for the result screen (N4), as plain data.
		var result := sim.build_match_result().to_dict()
		for client in _clients():
			out.append([client, ServerMessages.make("match_end", {"room": code, "sets": sets, "result": result})])
	return out

## Sends each present client the timeline events they don't have yet.
func _stream(out: Array) -> void:
	var events := sim.timeline.events
	for client in _clients():
		var sent := int(_sent_events.get(client, 0))
		if sent >= events.size():
			continue
		var batch: Array = []
		for i in range(sent, events.size()):
			batch.append(events[i].to_dict())
		_sent_events[client] = events.size()
		out.append([client, ServerMessages.make("events", {"room": code, "events": batch})])

## The seated clients who are here.
func _clients() -> Array:
	var clients: Array = []
	for slot in ["a", "b"]:
		if seats[slot] != "" and not clients.has(seats[slot]) and not away.has(seats[slot]):
			clients.append(seats[slot])
	return clients
