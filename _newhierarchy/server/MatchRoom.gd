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
const ANSWERED_KINDS: Array[String] = ["serve_plan", "receiver", "set_option", "attack", "block"]

var code: String = ""
var sim: MatchSimulation
## slot ("a"/"b") -> client id, "" while the seat is empty.
var seats: Dictionary = {"a": "", "b": ""}
var points_per_advance: int = 1
var _sent_events: int = 0
var _requested: Dictionary = {}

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
	var kinds: Array[String] = ANSWERED_KINDS.duplicate()
	sim.set_decision_provider(slot, ScriptedDecisionProvider.new(kinds))
	return ""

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

## An answer to the pending decision, from the client whose decision it is.
func answer(client: String, answer_data: Dictionary) -> String:
	if sim.awaiting_decision.is_empty():
		return "no decision is pending"
	if str(sim.awaiting_decision.get("team", "")) != slot_of(client):
		return "it is not your decision"
	_requested.clear()
	return sim.answer_decision(answer_data)

## Plays on and returns [[client id, message], …] to send.
func advance() -> Array:
	var out: Array = []
	var played := 0
	while not sim.match_over and played < points_per_advance:
		var point: Dictionary = sim.play_point()
		_stream(out)
		if str(point.get("type", "")) == "awaiting_decision":
			var request: Dictionary = sim.awaiting_decision
			var key := "%d|%d" % [int(request.get("rally", 0)), int(request.get("index", 0))]
			if not _requested.has(key):
				_requested[key] = true
				var client: String = seats.get(str(request.get("team", "")), "")
				if client != "":
					out.append([client, ServerMessages.make("decision", {"room": code, "request": request.duplicate(true)})])
			return out
		played += 1
	if sim.match_over:
		var sets := [int(sim.score.sets_won[sim.team_a]), int(sim.score.sets_won[sim.team_b])]
		for client in _clients():
			out.append([client, ServerMessages.make("match_end", {"room": code, "sets": sets})])
	return out

func _stream(out: Array) -> void:
	var events := sim.timeline.events
	if _sent_events >= events.size():
		return
	var batch: Array = []
	for i in range(_sent_events, events.size()):
		batch.append(events[i].to_dict())
	_sent_events = events.size()
	for client in _clients():
		out.append([client, ServerMessages.make("events", {"room": code, "events": batch})])

func _clients() -> Array:
	var clients: Array = []
	for slot in ["a", "b"]:
		if seats[slot] != "" and not clients.has(seats[slot]):
			clients.append(seats[slot])
	return clients
