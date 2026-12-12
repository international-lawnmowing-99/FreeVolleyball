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
##
## R6.2: a double substitution in one call. "Add another pair" holds the chosen pair; the
## next pair is then checked as part of one `multi_substitution` with the pairs held (each
## swap legal after the ones before it), and "Substitute" calls them together. With two
## pairs, "Swap their roles" gives each incoming player the other outgoing player's role
## (the setter/opposite double substitution, in and back).

const DIM := LiveLineupPanel.DIM
const TEXT := LiveLineupPanel.TEXT

var sim: MatchSimulation
var slot: String = ""
var send: Callable
## Athlete keys of the chosen pair ("" for none).
var outgoing_key: String = ""
var incoming_key: String = ""
## R6.2: the pairs held for one call, each [out_key, in_key].
var held: Array = []
var swap_roles: CheckBox
var _hold: Button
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
	_hold = Button.new()
	_hold.text = "Add another pair"
	_hold.tooltip_text = "Hold this pair and pick the next: the pairs are made together, in one call"
	_hold.pressed.connect(hold_pair)
	row.add_child(_hold)
	var cancel := Button.new()
	cancel.text = "Clear"
	cancel.pressed.connect(clear)
	row.add_child(cancel)
	swap_roles = CheckBox.new()
	swap_roles.text = "Swap their roles (each comes on in the other one's role)"
	swap_roles.tooltip_text = "The setter/opposite double substitution: the setter coming on takes the setter's role"
	swap_roles.visible = false
	add_child(swap_roles)
	_pending = LiveLineupPanel._label("", 13, LiveMatchView.HIGHLIGHT)
	_pending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_pending)

func show_match(match_sim: MatchSimulation, team_slot: String) -> void:
	sim = match_sim
	slot = team_slot
	clear()

func clear() -> void:
	outgoing_key = ""
	incoming_key = ""
	held.clear()
	if swap_roles != null:
		swap_roles.button_pressed = false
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
	var held_problem := ""
	if not held.is_empty():
		held_problem = sim.command_queue.validate(sim, _command([]))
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
	var held_text := ""
	if not held.is_empty():
		var pairs := PackedStringArray()
		for pair in held:
			pairs.append("%s off, %s on" % [_name(pair[0]), _name(pair[1])])
		held_text = "Held for one call: %s.%s\n" % ["; ".join(pairs), (" " + held_problem) if held_problem != "" else ""]
	if outgoing_key == "" and not held.is_empty():
		_verdict.text = held_text + "Pick the next pair, or Substitute to call the pairs held."
	elif outgoing_key == "":
		_verdict.text = "Pick who comes off; the bench then shows who may come on for them."
	elif incoming_key == "":
		_verdict.text = "Green may come on for %s.%s" % [_name(outgoing_key),
			("\nNot allowed: " + "; ".join(refused)) if not refused.is_empty() else ""]
	else:
		_verdict.text = "%s off, %s on." % [_name(outgoing_key), _name(incoming_key)] if verdict == "" else verdict
	if outgoing_key != "" and not held.is_empty():
		_verdict.text = held_text + _verdict.text
	var pair_ready := outgoing_key != "" and incoming_key != "" and verdict == ""
	_substitute.disabled = sim.match_over or held_problem != "" or not (pair_ready or (outgoing_key == "" and not held.is_empty()))
	_hold.disabled = sim.match_over or not pair_ready
	swap_roles.visible = held.size() + (1 if outgoing_key != "" else 0) == 2
	var pairs_count := held.size() + (1 if outgoing_key != "" else 0)
	_substitute.text = "Substitute" if pairs_count <= 1 else "Substitute both" if pairs_count == 2 else "Substitute all %d" % pairs_count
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

## Calls the chosen substitution (with any pairs held, in one call) for the next rally.
func substitute() -> void:
	if not send.is_valid():
		return
	var pairs := held.duplicate()
	if outgoing_key != "" and incoming_key != "":
		pairs.append([outgoing_key, incoming_key])
	if pairs.is_empty():
		return
	var lines := PackedStringArray()
	for pair in pairs:
		lines.append("%s off, %s on" % [_name(pair[0]), _name(pair[1])])
	var command := _command([] if outgoing_key == "" or incoming_key == "" else [outgoing_key, incoming_key])
	var problem: String = send.call(command.to_dict(), "%s for the next rally: %s." % [
		"Substitution made" if pairs.size() == 1 else "Double substitution made" if pairs.size() == 2 else "Substitutions made",
		"; ".join(lines)])
	if problem == "":
		clear()
	else:
		refresh()

## Holds the chosen pair for one call with the next.
func hold_pair() -> void:
	if outgoing_key == "" or incoming_key == "" or legality(outgoing_key, incoming_key) != "":
		return
	held.append([outgoing_key, incoming_key])
	outgoing_key = ""
	incoming_key = ""
	refresh()

## The call for the pairs held plus `extra` ([out_key, in_key], or empty), as one command.
## With exactly two pairs and "Swap their roles", each incoming player takes the role the
## other outgoing player had; otherwise each keeps the outgoing player's.
func _command(extra: Array) -> MatchCommand:
	var pairs := held.duplicate()
	if not extra.is_empty():
		pairs.append(extra)
	var command := MatchCommand.multi_substitution(slot, "manager")
	var data := sim.match_data_for_slot(slot)
	var swapping := pairs.size() == 2 and swap_roles != null and swap_roles.button_pressed
	for i in range(pairs.size()):
		var role_slot := MatchCommand.KEEP_OUTGOING_SLOT
		if swapping:
			var other := data.find_athlete(str(pairs[1 - i][0]))
			role_slot = int(data.role_slots.get(other, MatchCommand.KEEP_OUTGOING_SLOT)) if other != null else role_slot
		command.add_pair(str(pairs[i][0]), str(pairs[i][1]), role_slot)
	return command

## Why `in_key` may not replace `out_key` now, or "": the match's own check (with the pairs
## held, as one call), plus a player already in a substitution called or held.
func legality(out_key: String, in_key: String, called: Dictionary = pending_keys()) -> String:
	if called.has(in_key):
		return "%s is already in a substitution called for the next rally" % _name(in_key)
	for pair in held:
		if pair[1] == in_key:
			return "%s is already coming on in this call" % _name(in_key)
	return sim.command_queue.validate(sim, _command([out_key, in_key]))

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
	for pair in held:
		if pair[0] == key:
			return "already coming off in this call"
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
