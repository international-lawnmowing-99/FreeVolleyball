extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U3 (docs/ui-design.md §5.2–5.3, §6.3–6.4): the office's shell, its time loop, Home and the
## inbox's decisions.

func _career(seed_value: int, nations: Array[String], scale: float = 0.1, career_seed: int = -1) -> CareerLoop:
	var world := NewCareerScreen.make_world(seed_value, RulesProfile.Gender.MEN, nations, scale)
	var club: ClubData = world.leagues_by_nation[nations[0]][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, seed_value if career_seed < 0 else career_seed)
	return loop

func _ctrl_enter() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.ctrl_pressed = true
	key.pressed = true
	return key

func test_the_time_loop_says_what_continue_does() -> void:
	var loop := _career(46, ["VAT"] as Array[String])
	loop.detailed_human_leagues = true
	var club_id := str(loop.human_clubs[0])
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	var stop := loop.calendar.next_stop_day()
	check(stop > loop.current_day(), "a stop ahead")
	check_eq(hub._continue.text, "Continue to %s" % Fmt.date_day(stop), "the primary action names the day it goes to")
	hub._shortcut_input(_ctrl_enter())
	check_eq(loop.current_day(), stop, "Ctrl+Enter pressed it, and it stopped on that day")
	var guard := 0
	while not loop.has_match_day() and guard < 20:
		hub.primary_action()
		if hub._primary_action == OfficeAgenda.NEEDS:
			# A bid or loan request that would lapse first: answered from the inbox.
			check_eq(hub.current_destination(), &"inbox", "what blocks is in the inbox")
			for bid in loop.bids_for(club_id):
				hub._inbox.answer_bid(str(bid["id"]), "reject_bid")
		guard += 1
	check(loop.has_match_day(), "a match day comes")
	check_eq(hub._continue.text, "Go to the match", "the primary action goes to it")
	check(hub._assistant.visible and hub._assistant.text == "Let the assistant play it", "with the assistant beside it")
	check(hub._match_day.text.begins_with("Match day"), "and the status line says so (%s)" % hub._match_day.text)
	hub.show_destination(&"home")
	check(hub._home.next_line.text.begins_with("Today"), "Home's next match is today's (%s)" % hub._home.next_line.text)
	var key := str(loop.match_day()["key"])
	hub._assistant.pressed.emit()
	check(not loop.has_match_day() or str(loop.match_day()["key"]) != key, "the assistant played it")
	hub.free()

func test_decisions_are_answered_from_the_inbox() -> void:
	var loop := _career(93, ["ITA", "VAT"] as Array[String], 0.3, 3)
	var club_id := str(loop.human_clubs[0])
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	check(hub._continue.text.begins_with("Continue"), "nothing blocks at first (%s)" % hub._continue.text)
	# Bids that lapse today, as when a window opens on its last day (CareerTransfers' hook).
	CareerTransfers.raise_bids(loop, loop._club(club_id).nation_id, loop.current_day())
	var bids := loop.bids_for(club_id)
	check_eq(bids.size(), 2, "two bids (one from the window's opening)")
	var blocking := OfficeAgenda.blocking(loop, club_id)
	check_eq(blocking.size(), 1, "the one lapsing before the next stop blocks")
	hub.refresh()
	check_eq(hub._continue.text, "1 item needs you", "the primary action says what blocks")
	check(hub._match_day.text.begins_with("Before you go on"), "and the status line lists it (%s)" % hub._match_day.text)
	check_eq(OfficeAgenda.needs_you(loop, club_id).size(), 2, "both in Home's needs-you list")
	check(hub._home.needs_list.get_child_count() >= 2, "which Home shows")
	var day := loop.current_day()
	hub._shortcut_input(_ctrl_enter())
	check_eq(loop.current_day(), day, "pressing it doesn't move time")
	check_eq(hub.current_destination(), &"inbox", "it takes the manager to the inbox")
	check(hub._inbox.decisions.get_child_count() >= 3, "the bids pinned with their actions")
	var rejected := str(blocking[0]["bid"])
	check_eq(hub._inbox.answer_bid(rejected, "reject_bid"), "", "rejected from the inbox")
	check(loop.bids_for(club_id).all(func(b: Dictionary) -> bool: return str(b["id"]) != rejected), "and gone")
	check(hub._continue.text.begins_with("Continue"), "nothing blocks now (%s)" % hub._continue.text)
	bids = loop.bids_for(club_id)
	var accepted := str(bids[0]["id"])
	var athlete := loop.find_athlete(str(bids[0]["athlete"]))
	var dialog := hub._inbox.confirm_accept(accepted)
	check(dialog != null and dialog.get_parent() == hub, "accepting asks first, over the office")
	check(dialog.body_label.text.contains(athlete.last_name) and dialog.body_label.text.contains("receive"), "stating the cost (%s)" % dialog.body_label.text)
	check_eq(dialog.initial_focus(), dialog.cancel_button, "Cancel first")
	dialog.confirm()
	var answered := loop.command_journal.any(func(e: Dictionary) -> bool: return e["command"]["type"] == "accept_bid") \
		or hub._inbox.status.text != ""
	check(answered, "accepted, or the reason shown inline")
	if hub._inbox.status.text == "":
		check_false(loop._club(club_id).team.match_players.has(athlete), "the player has gone")
		check(loop.bids_for(club_id).is_empty(), "no bid left")
	hub.free()

func test_inbox_items_are_archived_not_deleted() -> void:
	var loop := _career(42, ["VAT"] as Array[String])
	var club_id := str(loop.human_clubs[0])
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	var command := CareerCommands.archive_news(0)
	check_eq(CareerCommands.archive_news_from_dict(JSON.parse_string(JSON.stringify(command))), command, "the command survives a round trip")
	var before := loop.inbox.size()
	check(before > 0, "news at the start")
	check_false(hub._inbox.is_unread(0), "news from before the office opened is not new")
	hub.continue_career()
	var fresh := loop.inbox.size() - 1
	check(fresh >= before and hub._inbox.is_unread(fresh), "news since is unread")
	hub.show_destination(&"inbox")
	hub._inbox.select_item(fresh)
	check_false(hub._inbox.is_unread(fresh), "and read once opened")
	check(hub._inbox.detail.get_child_count() >= 2, "in the detail")
	check_eq(hub._inbox.archive(fresh), "", "archived")
	check_eq(loop.inbox.size(), fresh + 1, "not deleted")
	check_false(hub._inbox.shown_indices().has(fresh), "and out of the list")
	hub._inbox._archived_toggle.button_pressed = true
	check(hub._inbox.shown_indices().has(fresh), "unless archived ones are shown")
	check_eq(hub._inbox.archive(fresh, false), "", "restored")
	check_false(loop.inbox[fresh].has("archived"), "as it was")
	check(CareerLoop.from_dict(loop.world, loop.to_dict()).inbox.size() == loop.inbox.size(), "saved with the career")
	check(loop.submit(CareerCommands.archive_news(loop.inbox.size())) != "", "only real messages")
	hub._inbox.set_filter("matches")
	check(hub._inbox.shown_indices().all(func(i: int) -> bool: return InboxView.KIND_GROUP.get(str(loop.inbox[i]["kind"]), "") == "matches"),
		"filtered by kind")
	hub.free()

func test_the_shell_follows_the_layout_class_and_names_are_links() -> void:
	var loop := _career(42, ["VAT"] as Array[String])
	var club_id := str(loop.human_clubs[0])
	var club := loop._club(club_id)
	var hub := CareerHub.new()
	hub.show_career(loop, club_id)
	var names: Array = hub._rail.get_children().map(func(b: Button) -> String: return str(b.get_meta(&"label")))
	check_false(names.has("Training") or names.has("Manager"), "no empty destinations")
	check_false(hub._rail_buttons[&"match"].visible, "Match only while there is one")
	hub.apply_layout(UiLayout.LayoutClass.MEDIUM)
	var squad: Button = hub._rail_buttons[&"squad"]
	check(squad.text == "" and squad.tooltip_text == "Squad" and squad.icon != null, "icons only at Medium")
	check_false(hub._pane.visible, "no inbox pane")
	hub.apply_layout(UiLayout.LayoutClass.COMPACT)
	check(hub._bottom_nav.visible and not hub._rail.get_parent().get_parent().visible, "a bottom bar at Compact")
	check_eq(hub._bottom_nav.get_child_count(), 5, "four destinations and More")
	hub.apply_layout(UiLayout.LayoutClass.WIDE)
	check(hub._pane.visible, "the inbox pane at Wide")
	check(hub._inbox_pane.list.get_child_count() > 0, "filled")
	hub.show_destination(&"inbox")
	check_false(hub._pane.visible, "but not beside the inbox itself")
	hub.show_destination(&"club")
	check(hub._club_view.money.text.begins_with("Balance") and hub._club_view.ledger.text.contains("This season"), "Club has the money lines")
	# Names are links: a player of the club opens in Squad, a club in Competitions.
	var injury_rng := RandomNumberGenerator.new()
	loop._join_presimulation(true)
	Injuries.start(club, club.team.court_players[0], loop.current_day(), 30, injury_rng)
	hub.show_destination(&"home")
	var badged: Array = hub._home.squad_strip.get_children().filter(func(holder: Node) -> bool:
		return holder.get_child_count() > 0 and holder.get_child(0) is AvatarPlaceholder and (holder.get_child(0) as AvatarPlaceholder).out)
	check(badged.size() == 1 and badged[0].get_child(0).get_child_count() == 1, "Home's squad strip shows the injured player, greyed, with his badge (U10)")
	hub.open_link(&"athlete", club.team.court_players[0].athlete_id)
	check_eq(hub.current_destination(), &"squad", "a player link opens Squad")
	check_eq(hub._squad.selected, club.team.court_players[0], "on him")
	var other: ClubData = loop.world.clubs.filter(func(c: ClubData) -> bool: return c.id != club_id)[0]
	hub.open_link(&"club", other.id)
	check(hub.current_destination() == &"competitions" and hub._competitions.browsed_club == other.id, "a club link opens it in Competitions")
	hub.free()
