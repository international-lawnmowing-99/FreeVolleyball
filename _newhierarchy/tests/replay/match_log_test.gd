extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R2c: the match log beside the 2D court. A match recorded in detail explains every touch
## (intention, rolls, ball, all twelve players' movement) without changing the match, and the
## panel shows it up to the clock, opens and closes, and mutes by every attribute.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

var _timeline: MatchTimeline

func before_each() -> void:
	if _timeline == null:
		_timeline = _play(true)

func _play(detail: bool) -> MatchTimeline:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var a := TeamData.new()
	a.team_name = "Alpha"
	a.populate_squad(rng, NAMES, NAMES)
	var b := TeamData.new()
	b.team_name = "Bravo"
	b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(a, b, 32)
	sim.record_detail = detail
	for _i in range(6):
		sim.play_point()
	return sim.timeline

func _all_messages(timeline: MatchTimeline) -> Array[Dictionary]:
	var match_log := MatchLog.new(timeline)
	var result: Array[Dictionary] = []
	for i in range(timeline.events.size()):
		result.append_array(match_log.messages_for(i))
	return result

func _panel(index: int) -> MatchLogPanel:
	var panel := MatchLogPanel.new()
	panel.set_timeline(_timeline)
	panel.show_up_to(index)
	panel._redraw_now()
	return panel

func _last_of_rally(panel: MatchLogPanel, rally: int) -> int:
	for group in panel._groups:
		if int(group["rally"]) == rally:
			return int(group["last"])
	return -1

func test_every_touch_is_explained() -> void:
	var match_log := MatchLog.new(_timeline)
	for i in range(_timeline.events.size()):
		var event: TimelineEvent = _timeline.events[i]
		if not event.type in ["serve", "receive", "set", "spike"]:
			continue
		var types := {}
		for message in match_log.messages_for(i):
			types.get_or_add(message["type"], []).append(message)
		check(types.has("execution"), "event %d (%s) says how it came out" % [i, event.type])
		check(types.has("ball") or event.ball.is_empty(), "event %d (%s) says where the ball goes" % [i, event.type])
		var movement: Array = types.get("movement", [])
		if not event.ball.is_empty():
			check_eq(movement.size(), 2, "event %d (%s): both teams move" % [i, event.type])
		for message in movement:
			check_eq((message["rows"] as Array).size(), 6, "all six of a team are listed")
	var serve_texts := PackedStringArray()
	for message in _all_messages(_timeline):
		if message["phase"] == "serve" and message["type"] in ["intention", "execution"]:
			serve_texts.append(message["text"])
	check_eq(serve_texts.size(), 12, "each of six serves has an intention and an execution")
	check(RallyTrace.SERVE_TARGETS.values().any(func(target: String) -> bool: return serve_texts[0].begins_with(target)), "the intention names the target")
	check(serve_texts[1].contains("rolled"), "the execution gives the roll")

func test_every_message_has_known_attributes() -> void:
	var ids := {}
	for message in _all_messages(_timeline):
		check(MatchLog.TYPES.has(message["type"]), "type %s can be muted" % message["type"])
		check(MatchLog.PHASES.has(message["phase"]), "phase %s can be muted" % message["phase"])
		check(MatchLog.OUTCOMES.has(message["outcome"]), "outcome %s can be muted" % message["outcome"])
		check(not ids.has(message["id"]), "ids are unique")
		ids[message["id"]] = true

func test_tracing_changes_nothing_and_is_off_in_the_background() -> void:
	var background := _play(false)
	check_eq(background.events.size(), _timeline.events.size(), "the same match either way")
	for i in range(mini(background.events.size(), _timeline.events.size())):
		var a: TimelineEvent = _timeline.events[i]
		var b: TimelineEvent = background.events[i]
		check_eq([a.type, a.actor, a.cause, a.score], [b.type, b.actor, b.cause, b.score])
		check(b.trace.is_empty() and b.facts.is_empty(), "background matches carry no notes")
		check(not a.to_dict().has("trace") and not a.to_dict().has("facts"), "notes aren't saved")

func test_a_saved_timeline_still_reads() -> void:
	var types := {}
	for message in _all_messages(MatchTimeline.from_dict(_timeline.to_dict())):
		types[message["type"]] = true
	check(types.has("execution") and types.has("ball") and types.has("movement"), "what the events hold is still told")
	check(not types.has("intention"), "the choices went with the notes")

func test_filter_mutes_by_each_attribute() -> void:
	var messages := _all_messages(_timeline)
	for attribute in MatchLog.Filter.ATTRIBUTES:
		var value := str({"team": "a", "phase": "serve", "type": "read", "outcome": "good"}.get(attribute, ""))
		if attribute == "actor":
			value = str(messages.filter(func(m: Dictionary) -> bool: return m["type"] == "execution")[0]["actor"])
		var filter := MatchLog.Filter.new()
		check_eq(messages.filter(filter.shows).size(), messages.size(), "nothing is muted to begin with")
		filter.set_muted(attribute, value, true)
		var shown := messages.filter(filter.shows)
		check(shown.size() > 0 and shown.size() < messages.size(), "muting a %s hides some" % attribute)
		for message in shown:
			check(str(message[attribute]) != value, "no message of the muted %s is left" % attribute)
			if attribute == "actor":
				check(not filter.visible_rows(message).any(func(row: Dictionary) -> bool: return row["actor"] == value), "nor a row")
		filter.set_muted(attribute, value, false)
		check_eq(messages.filter(filter.shows).size(), messages.size(), "unmuting brings them back")

func test_panel_shows_only_what_has_happened_and_collapses() -> void:
	var panel := _panel(-1)
	check_eq(panel.shown_text().strip_edges(), "", "nothing before the first event")
	var last := _last_of_rally(panel, 1)
	panel.show_up_to(last - 1)
	panel._redraw_now()
	check(not panel.shown_text().contains("-> point"), "the point isn't given away")
	panel.show_up_to(last)
	panel._redraw_now()
	var open_text := panel.shown_text()
	check(open_text.contains("-> point") and open_text.contains("SERVE intention"), "the rally being played is open")
	check(not open_text.contains("rally 2"), "the next rally isn't there yet")
	check(open_text.contains("P6 "), "movement starts open")
	panel.set_steps_open(false)
	panel._redraw_now()
	check(not panel.shown_text().contains("P6 "), "steps close")
	panel.toggle(1)
	panel._redraw_now()
	check(not panel.shown_text().contains("SERVE intention"), "the rally closes")
	check(panel.shown_text().contains("rally 1"), "and leaves its own line")
	panel.free()

func test_reading_a_rally_keeps_it_open() -> void:
	var panel := _panel(0)
	var first := _last_of_rally(panel, 1)
	panel.show_up_to(first)
	panel.show_up_to(first + 1)
	check(not panel.is_open(1), "a finished rally closes while the log follows the match")
	panel.show_up_to(first)
	panel._follow = false
	panel.show_up_to(first + 1)
	check(panel.is_open(1), "but not while the viewer has scrolled back")
	panel.free()

func test_menus_mute_and_search_narrows() -> void:
	var panel := _panel(0)
	panel.show_up_to(_last_of_rally(panel, 1))
	panel._on_menu_pressed(MatchLogPanel.MUTE_ALL, "type")
	panel._redraw_now()
	check(not panel.shown_text().contains("SERVE"), "mute all")
	panel.set_muted("type", "intention", false)
	panel._redraw_now()
	check(panel.shown_text().contains("SERVE intention") and not panel.shown_text().contains("SERVE execution"), "one type back")
	check((panel.menus["type"] as MenuButton).text.contains("muted"), "the menu says how many are muted")
	panel._on_menu_pressed(MatchLogPanel.SHOW_ALL, "type")
	panel.set_search("no such words")
	panel._redraw_now()
	check(not panel.shown_text().contains("SERVE"), "search narrows")
	check(panel.menus["actor"].get_popup().item_count >= 12 + MatchLogPanel.FIRST_CHOICE + 1, "every player can be muted")
	panel.free()

func test_player_drives_the_log() -> void:
	var player := TimelinePlayer2D.new()
	player.set_timeline(_timeline)
	player.controller.seek(_timeline.events[10].time)
	player.refresh()
	check_eq(player.match_log.current_index, player.controller.current_index(), "the log follows the clock")
	player.log_button.button_pressed = false
	check(not player.match_log.visible, "and can be hidden")
	player.free()
