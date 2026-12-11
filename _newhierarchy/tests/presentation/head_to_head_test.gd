extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N4: the game's head-to-head client. Two of the game's own screens connect to a server on
## localhost, register, make and join a match with its code, play it on the streamed timeline
## with a timeout and a substitution sent as commands, and both reach the result screen
## holding the server's exact timeline and box score. Also: the result's wire form and the
## watched room's decision clock.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

var _transport: WebSocketServerTransport
var _screens: Array = []

func after_each() -> void:
	for screen in _screens:
		screen.session.disconnect_from_server()
		screen.free()
	_screens.clear()
	if _transport != null:
		_transport.stop()
		_transport = null

func test_two_clients_play_from_the_lobby_to_the_result_screen() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed, MatchFixtures.short_rules(2, 7, 5), AccountStore.new())
	_transport = WebSocketServerTransport.new(server)
	check_eq(_transport.listen(0), OK, "listening")
	var url := "ws://127.0.0.1:%d" % _transport.port
	var host := HeadToHeadScreen.new()
	var guest := HeadToHeadScreen.new()
	_screens = [host, guest]
	var accounts := ["host_mgr", "guest_mgr"]
	for i in range(2):
		var screen: HeadToHeadScreen = _screens[i]
		check_eq(screen.shown_phase, HeadToHeadSession.Phase.OFFLINE, "the connect page first")
		screen.url_edit.text = url
		screen.connect_pressed()
	check(_pump_until(func() -> bool: return _all_in(HeadToHeadSession.Phase.LOBBY)), "both in the lobby")
	for i in range(2):
		var screen: HeadToHeadScreen = _screens[i]
		screen.name_edit.text = accounts[i]
		screen.password_edit.text = "volley-pass-%d" % i
		screen.register_pressed()
	check(_pump_until(func() -> bool: return host.session.account != "" and guest.session.account != "", 20000),
		"both registered and logged in (%s / %s)" % [host.session.status, guest.session.status])
	check_eq(host.session.account, "host_mgr", "the host's account")

	host.clock_spin.value = 10
	host.create_pressed()
	check(_pump_until(func() -> bool: return host.shown_phase == HeadToHeadSession.Phase.WAITING), "the host waits with a code")
	var code := host.session.room_code
	check(code != "" and host.page.find_child("RoomCode", true, false) != null, "the code is on the page (%s)" % code)
	var room: MatchRoom = server.rooms.get(code)
	check(room != null and room.watched and room.decision_clock == 10.0, "a watched room with a 10 s clock")
	_pump_for(200)
	check_eq(room.sim.rally_number, 0, "nothing is played before the opponent joins")

	guest.code_edit.text = code.to_lower()
	guest.join_pressed()
	check(_pump_until(func() -> bool: return _all_in(HeadToHeadSession.Phase.MATCH)), "both on the match screen")
	check_eq(guest.session.slot(), "b", "the guest plays the second side")
	for screen in _screens:
		screen.match_view.auto.button_pressed = true

	var sent := {"timeout": false, "substitution": false}
	var finished := _pump_until(func() -> bool:
		for screen in _screens:
			# The managers have watched each rally (Auto then says ready).
			if screen.shown_phase == HeadToHeadSession.Phase.MATCH and not screen.match_view.caught_up():
				screen.match_view.catch_up()
		if room.sim.rally_number >= 2 and not sent["timeout"]:
			sent["timeout"] = true
			host.match_view.call_timeout()
		if room.sim.rally_number >= 4 and not sent["substitution"] and guest.match_view.off_choice.item_count > 0:
			sent["substitution"] = true
			_choose_substitution(guest.match_view, room)
			guest.match_view.call_substitution()
		return _all_in(HeadToHeadSession.Phase.RESULT), 120000)
	check(finished, "both reach the result screen (rally %d, %s / %s)" % [room.sim.rally_number,
		host.session.status, guest.session.status])
	check(room.sim.match_over, "the server's match is over")
	check_eq(host.session.command_results.size(), 1, "the host's timeout was answered")
	if not host.session.command_results.is_empty():
		check_eq(str(host.session.command_results[0]["problem"]), "", "and accepted")
	check_eq(guest.session.command_results.size(), 1, "the guest's substitution was answered")
	if not guest.session.command_results.is_empty():
		check_eq(str(guest.session.command_results[0]["problem"]), "", "and accepted")
	var timeouts := room.sim.timeline.of_type("timeout").filter(func(e: TimelineEvent) -> bool: return e.team == "a" and e.cause == "manager")
	check(not timeouts.is_empty(), "the host's timeout was taken")
	var subs := room.sim.timeline.of_type("substitution").filter(func(e: TimelineEvent) -> bool: return e.team == "b")
	check(not subs.is_empty(), "the guest's substitution was made")
	var expected := room.sim.build_match_result()
	for screen in _screens:
		var session: HeadToHeadSession = screen.session
		check_eq(session.timeline().content_hash(), room.sim.timeline.content_hash(), "%s holds the server's timeline" % session.account)
		check(session.result != null, "%s has the box score" % session.account)
		if session.result != null:
			check_eq(session.result.format_box_score(), expected.format_box_score(), "the server's box score")
		check(screen.box_score.is_inside_tree() or screen.box_score.get_parent() != null, "shown on the result page")
		check(screen.box_score.table.get_root() != null and screen.box_score.table.get_root().get_child_count() == 2,
			"with both teams")
	var a_won := room.sim.score.get_match_winner() == room.sim.team_a
	check_eq(_texts(host.page).has("You won." if a_won else "You lost."), true, "the host's verdict")
	check_eq(_texts(guest.page).has("You lost." if a_won else "You won."), true, "the guest's verdict")
	host.lobby_pressed()
	check_eq(host.shown_phase, HeadToHeadSession.Phase.LOBBY, "and back to the lobby")
	check(host.session.timeline().size() == 0, "with the match let go")

func test_the_result_crosses_the_wire_whole() -> void:
	var teams: Array = ServerMain.teams_for_seed(5)
	var sim := MatchSimulation.new(teams[0], teams[1], 5, null, MatchFixtures.short_rules())
	sim.record_detail = false
	sim.play_match()
	var result := sim.build_match_result()
	var decoded := ServerMessages.decode(ServerMessages.encode(ServerMessages.make("match_end", {"result": result.to_dict()})))
	var back := MatchResult.from_dict(decoded["result"])
	check_eq(back.to_dict(), result.to_dict(), "every field, team, player and set line")
	check_eq(back.format_box_score(), result.format_box_score(), "the same box score")
	check_eq(back.set_lines.size(), result.set_lines.size(), "the set lines")
	check(back.set_lines.size() >= 2 and back.set_lines[1].set_number == 2, "in order")
	var doctored := result.to_dict()
	doctored["total_rallies"] = "lots"
	doctored["not_a_field"] = 3
	check_eq(MatchResult.from_dict(doctored).total_rallies, 0, "a field of the wrong type is left alone")

func test_a_watched_room_waits_for_both_and_for_the_rally_to_be_watched() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed, MatchFixtures.short_rules())
	var hello := {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION}
	for client in ["h", "g"]:
		server.receive(client, ServerMessages.encode(ServerMessages.make("hello", hello)))
	var made := _decode(server.receive("h", ServerMessages.encode(ServerMessages.make("create_room", {"seed": 4, "decision_clock": 500.0}))))
	check_eq(float(made[0]["decision_clock"]), RoomManager.MAX_DECISION_CLOCK, "the clock asked for is capped")
	var room: MatchRoom = server.rooms[str(made[0]["room"])]
	check(room.watched, "a room a client makes with a clock is watched")
	room.decision_clock = 10.0
	server.receive("h", ServerMessages.encode(ServerMessages.make("join", {"room": room.code, "slot": "a"})))
	room.sim.set_decision_provider("a", DecisionProvider.new())
	check(server.tick(0.0).is_empty() and server.tick(50.0).is_empty(), "one seat: the clock doesn't run")
	var joined := _decode(server.receive("g", ServerMessages.encode(ServerMessages.make("join", {"room": room.code.to_lower(), "slot": "b"}))))
	check_eq(float(joined[0]["decision_clock"]), 10.0, "the joiner learns the clock")
	room.sim.set_decision_provider("b", DecisionProvider.new())
	var started := _decode(server.tick(60.0))
	check_eq(_types(started), ["clock", "clock"], "both seats told the clock has started")
	check_eq(float(started[0]["left"]), 10.0, "with all of it left")
	server.tick(71.0)
	check_eq(room.sim.rally_number, 1, "it ran out: the first rally")
	var watch := room.watching_time(0)
	check(watch > 1.0, "the rally takes a while to watch (%.1f s)" % watch)
	var next := _decode(server.tick(72.0))
	check_eq(_types(next), ["clock", "clock"], "the clock starts again after the rally")
	check(is_equal_approx(float(next[0]["left"]), 10.0 + watch), "with the rally's watching time added")
	server.tick(72.0 + 10.0 + watch - 0.5)
	check_eq(room.sim.rally_number, 1, "not yet run out")
	var timeout := MatchCommand.timeout("a", "manager").to_dict()
	var replies := _decode(server.receive("h", ServerMessages.encode(ServerMessages.make("command", {"room": room.code, "command": timeout}))))
	check_eq(_types(replies), ["command_result", "clock", "clock"], "a timeout tells both seats the new clock")
	check(float(replies[1]["left"]) > room.sim.rules.timeout_seconds, "it stopped the clock for its length")
	server.receive("h", ServerMessages.encode(ServerMessages.make("advance", {"room": room.code})))
	check_eq(room.sim.rally_number, 1, "one ready isn't enough")
	server.receive("g", ServerMessages.encode(ServerMessages.make("advance", {"room": room.code})))
	check_eq(room.sim.rally_number, 2, "both ready: the next rally")

## Picks the first pairing the guest's own match would accept (the screen sends whichever
## the manager picks; the test wants one that goes through).
func _choose_substitution(view: HeadToHeadMatchView, room: MatchRoom) -> void:
	for i in range(view.off_choice.item_count):
		for j in range(view.on_choice.item_count):
			var command := MatchCommand.substitution("b", str(view.off_choice.get_item_metadata(i)), str(view.on_choice.get_item_metadata(j)))
			if room.sim.command_queue.validate(room.sim, command) == "":
				view.off_choice.select(i)
				view.on_choice.select(j)
				return

func _all_in(phase: int) -> bool:
	for screen in _screens:
		if screen.shown_phase != phase:
			return false
	return true

func _pump() -> void:
	_transport.poll()
	for screen in _screens:
		screen.poll()
	OS.delay_msec(1)

func _pump_until(done: Callable, limit_ms: int = 5000) -> bool:
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		_pump()
		if done.call():
			return true
	return false

func _pump_for(ms: int) -> void:
	var deadline := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < deadline:
		_pump()

static func _decode(replies: Array) -> Array:
	var messages: Array = []
	for pair in replies:
		messages.append(ServerMessages.decode(pair[1]))
	return messages

static func _types(messages: Array) -> Array:
	return messages.map(func(m: Dictionary) -> String: return str(m["type"]))

## Every label's text on a page.
static func _texts(node: Node) -> Array:
	var texts: Array = []
	if node is Label:
		texts.append((node as Label).text)
	for child in node.get_children():
		texts.append_array(_texts(child))
	return texts
