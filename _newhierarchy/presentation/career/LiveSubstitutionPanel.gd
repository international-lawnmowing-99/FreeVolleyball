class_name LiveSubstitutionPanel
extends VBoxContainer

## R6.1: the live screen's substitution panel, after the legacy `TeamSubstitutionUI`: the
## substitutions left this set, the six on court to pick who comes off (in their rotation
## spots), then the bench, each card green when that player may come on for the chosen one
## and red with the reason when not, and the substitutions already called for the next rally.
##
## Legality is the match's own: each pairing is checked with the command queue's
## `validate()`, which only reads (the same check `submit_command` makes), so the panel and
## the sim can't disagree. The call is a MatchCommand handed to `send` (see LiveLineupPanel).

const DIM := LiveLineupPanel.DIM
const TEXT := LiveLineupPanel.TEXT

var sim: MatchSimulation
var slot: String = ""
var send: Callable
## Athlete keys of the chosen pair ("" for none).
var outgoing_key: String = ""
var incoming_key: String = ""
var _left: Label
var _court: GridContainer
var _bench: GridContainer
var _verdict: Label
var _substitute: Button
var _pending: Label

func _init() -> void:
	add_theme_constant_override("separation", 6)
	_left = LiveLineupPanel._label("", 15, TEXT)
	add_child(_left)
	add_child(LiveLineupPanel._label("Coming off (net at the top)", 13, DIM))
	_court = GridContainer.new()
	_court.columns = 3
	_court.add_theme_constant_override("h_separation", 6)
	_court.add_theme_constant_override("v_separation", 6)
	add_child(_court)
	add_child(LiveLineupPanel._label("Coming on", 13, DIM))
	_bench = GridContainer.new()
	_bench.columns = 3
	_bench.add_theme_constant_override("h_separation", 6)
	_bench.add_theme_constant_override("v_separation", 6)
	add_child(_bench)
	_verdict = LiveLineupPanel._label("", 13, TEXT)
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_verdict)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_substitute = Button.new()
	_substitute.text = "Substitute"
	_substitute.tooltip_text = "The swap is made before the next rally"
	_substitute.pressed.connect(substitute)
	row.add_child(_substitute)
	var cancel := Button.new()
	cancel.text = "Clear"
	cancel.pressed.connect(func() -> void:
		outgoing_key = ""
		incoming_key = ""
		refresh())
	row.add_child(cancel)
	_pending = LiveLineupPanel._label("", 13, LiveMatchView.HIGHLIGHT)
	_pending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_pending)

func show_match(match_sim: MatchSimulation, team_slot: String) -> void:
	sim = match_sim
	slot = team_slot
	outgoing_key = ""
	incoming_key = ""
	refresh()

func refresh() -> void:
	if sim == null:
		return
	var data := sim.match_data_for_slot(slot)
	var ledger: TeamSetLedger = sim.command_queue.ledger(slot)
	if ledger == null:
		_left.text = "No set in progress."
	elif ledger.substitutions_left() >= TeamSetLedger.UNLIMITED_LEFT:
		_left.text = "Unlimited substitutions (%d made this set)" % ledger.substitutions_used
	else:
		_left.text = "%d substitutions left this set (%d made)" % [ledger.substitutions_left(), ledger.substitutions_used]
	var called := pending_keys()
	if data.find_athlete(outgoing_key) == null or not data.court_players.has(data.find_athlete(outgoing_key)):
		outgoing_key = ""
	if data.find_athlete(incoming_key) == null or not data.bench_players.has(data.find_athlete(incoming_key)):
		incoming_key = ""
	LiveLineupPanel._clear(_court)
	for position in LiveLineupPanel.COURT_LAYOUT:
		var athlete: AthleteData = data.court_players[position - 1] if position <= data.court_players.size() else null
		var problem := can_come_off(athlete, called)
		var key := MatchStatsRecorder.athlete_key(athlete) if athlete != null else ""
		var colour := LiveLineupPanel.CARD_CHOSEN if key == outgoing_key and key != "" else \
			(LiveLineupPanel.CARD if problem == "" else LiveLineupPanel.CARD_OUT)
		var card := LiveLineupPanel.card(sim, data, athlete, "P%d" % position, colour)
		if athlete != null:
			card.disabled = problem != "" or sim.match_over
			if problem != "":
				card.tooltip_text += "\n" + problem
			card.pressed.connect(choose_outgoing.bind(key))
		_court.add_child(card)
	LiveLineupPanel._clear(_bench)
	var verdict := ""
	var refused := PackedStringArray()
	for athlete in data.bench_players:
		if data.is_libero(athlete):
			continue
		var key := MatchStatsRecorder.athlete_key(athlete)
		var problem := "" if outgoing_key == "" else legality(outgoing_key, key, called)
		var colour := LiveLineupPanel.CARD
		if outgoing_key != "":
			colour = LiveLineupPanel.CARD_LEGAL if problem == "" else LiveLineupPanel.CARD_REFUSED
		if key == incoming_key:
			colour = LiveLineupPanel.CARD_CHOSEN
			verdict = problem
		var card := LiveLineupPanel.card(sim, data, athlete,
			"bench" if outgoing_key == "" else ("may" if problem == "" else "can't"), colour)
		card.disabled = outgoing_key == "" or problem != "" or sim.match_over
		if problem != "":
			card.tooltip_text += "\n" + problem
			refused.append("%s: %s" % [LiveLineupPanel.short_name(athlete), problem])
		card.pressed.connect(choose_incoming.bind(key))
		_bench.add_child(card)
	if outgoing_key == "":
		_verdict.text = "Pick who comes off; the bench then shows who may come on for them."
	elif incoming_key == "":
		_verdict.text = "Green may come on for %s.%s" % [_name(outgoing_key),
			("\nNot allowed: " + "; ".join(refused)) if not refused.is_empty() else ""]
	else:
		_verdict.text = "%s off, %s on." % [_name(outgoing_key), _name(incoming_key)] if verdict == "" else verdict
	_substitute.disabled = sim.match_over or outgoing_key == "" or incoming_key == "" or verdict != ""
	var lines := PackedStringArray()
	for command in sim.command_queue.pending:
		if command.team_slot == slot and command.type == MatchCommand.Type.SUBSTITUTION:
			for i in range(command.players_out.size()):
				lines.append("%s off, %s on" % [_name(command.players_out[i]), _name(command.players_in[i])])
	_pending.text = ("Called for the next rally: " + "; ".join(lines)) if not lines.is_empty() else ""

func choose_outgoing(key: String) -> void:
	outgoing_key = "" if key == outgoing_key else key
	incoming_key = ""
	refresh()

func choose_incoming(key: String) -> void:
	incoming_key = "" if key == incoming_key else key
	refresh()

## Calls the chosen substitution for the next rally.
func substitute() -> void:
	if outgoing_key == "" or incoming_key == "" or not send.is_valid():
		return
	var command := MatchCommand.substitution(slot, outgoing_key, incoming_key, MatchCommand.KEEP_OUTGOING_SLOT, "manager")
	var problem: String = send.call(command.to_dict(), "Substitution made for the next rally: %s off, %s on." % [_name(outgoing_key), _name(incoming_key)])
	if problem == "":
		outgoing_key = ""
		incoming_key = ""
	refresh()

## Why `in_key` may not replace `out_key` now, or "": the match's own check, plus a player
## already in a substitution called for the next rally.
func legality(out_key: String, in_key: String, called: Dictionary = pending_keys()) -> String:
	if called.has(in_key):
		return "%s is already in a substitution called for the next rally" % _name(in_key)
	return sim.command_queue.validate(sim, MatchCommand.substitution(slot, out_key, in_key))

## Why `athlete` can't be taken off now, or "" if some bench player may replace them.
func can_come_off(athlete: AthleteData, called: Dictionary = pending_keys()) -> String:
	if athlete == null:
		return "nobody there"
	var data := sim.match_data_for_slot(slot)
	if data.is_libero(athlete):
		return "the libero is replaced by a libero change, not a substitution"
	var key := MatchStatsRecorder.athlete_key(athlete)
	if called.has(key):
		return "already in a substitution called for the next rally"
	var first_problem := "nobody on the bench"
	for other in data.bench_players:
		if data.is_libero(other):
			continue
		var problem := legality(key, MatchStatsRecorder.athlete_key(other), called)
		if problem == "":
			return ""
		if first_problem == "nobody on the bench":
			first_problem = problem
	return first_problem

## Athlete keys in the team's substitutions already called for the next rally.
func pending_keys() -> Dictionary:
	var keys := {}
	if sim == null:
		return keys
	for command in sim.command_queue.pending:
		if command.team_slot == slot and command.type == MatchCommand.Type.SUBSTITUTION:
			for key in command.players_out + command.players_in:
				keys[key] = true
	return keys

func _name(key: String) -> String:
	var athlete := sim.match_data_for_slot(slot).find_athlete(key)
	return LiveLineupPanel.short_name(athlete) if athlete != null else key
