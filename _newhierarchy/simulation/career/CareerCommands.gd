class_name CareerCommands
extends RefCounted

## What the manager may do from the hub's screens: checks each command (plain data: ids and
## values, seam 1), applies it to the career and writes it in the journal. CareerLoop.submit()
## is the way in; the career's state stays on the CareerLoop passed to every function.

## Tactics a human manager may set from the hub (G4), with their ranges: plain values
## sent as a command (seam 1), checked here and applied to the manager, then the team.
const TACTIC_RANGES := {
	"set_distribution": [0.0, 1.0], "front_court_sets": [0.2, 2.5], "back_court_sets": [0.2, 2.5],
	"middle_sets": [0.2, 2.5], "outside_sets": [0.2, 2.5], "block_commit": [0.3, 1.7],
	"dog_shot": [0.0, 1.0],
	"setter_chase": [0.0, 1.0],
}
## `preferred_system` is checked against the manager's systems (ManagerData.has_system).
const TACTIC_CHOICES := {
	"libero_style": LiberoPlan.STYLES,
	"setter_opposite_double_sub": [true, false],
}
## G4: how many systems a manager's playbook holds.
const PLAYBOOK_SIZE := 20

## Commands given for a club, which the manager must run.
const CLUB_COMMANDS := ["tactics", "lineup", "sign", "buy", "renew", "release", "match_plan", "save_system",
	"delete_system", "opponent_system", "scout", "loan_out", "loan_in", "exercise_option", "upgrade_stadium", "training_plan"]

## Applies `command` ({"type", …}) and writes it in the journal. Returns "" or why not.
static func submit(loop: CareerLoop, command: Dictionary) -> String:
	var type := str(command.get("type", ""))
	if CLUB_COMMANDS.has(type) and not loop.human_clubs.has(str(command.get("club", ""))):
		return "you don't manage that club"
	var problem := _apply(loop, type, command, str(command.get("club", "")))
	if problem == "":
		loop.command_journal.append({"day": loop.current_day(), "command": command.duplicate(true)})
	return problem

static func _apply(loop: CareerLoop, type: String, command: Dictionary, club_id: String) -> String:
	match type:
		"tactics":
			return _tactics(loop, command, club_id)
		"lineup":
			return _lineup(loop, command, club_id)
		"sign", "buy", "renew", "release":
			return _squad_business(loop, type, command, club_id)
		"match_plan":
			return _match_plan(loop, command, club_id)
		"training_plan":
			return TrainingPlanCommand.from_dict(command).apply(loop.world)
		"save_system", "delete_system":
			return _playbook(loop, type, command, club_id)
		"opponent_system":
			return _opponent_system(loop, command, club_id)
		"scout":
			return _scout(loop, command)
		"ratings_visible":
			return _ratings_visible(loop, command)
		"accept_bid", "reject_bid":
			return _answer_bid(loop, type, command)
		"loan_out", "loan_in", "exercise_option":
			return _loan(loop, command, club_id)
		"take_job":
			return _take_job(loop, club_id)
		"upgrade_stadium":
			return _upgrade_stadium(loop, command, club_id)
		"archive_news":
			return _archive_news(loop, command)
	return "unknown command"

## U3 (docs/ui-design.md §6.4): files an inbox item away (or brings it back); items are never
## deleted. `index` is the item's place in CareerLoop.inbox, which only ever grows.
static func archive_news(index: int, archived: bool = true) -> Dictionary:
	return {"type": "archive_news", "index": index, "archived": archived}

static func archive_news_from_dict(data: Dictionary) -> Dictionary:
	return archive_news(int(data.get("index", -1)), bool(data.get("archived", true)))

static func _archive_news(loop: CareerLoop, command: Dictionary) -> String:
	var index := int(command.get("index", -1))
	if index < 0 or index >= loop.inbox.size():
		return "no such message"
	if bool(command.get("archived", true)):
		loop.inbox[index]["archived"] = true
	else:
		loop.inbox[index].erase("archived")
	return ""

## E3: adds `seats` to the club's stadium and pays for them (Stadium.upgrade).
static func upgrade_stadium(club_id: String, seats: int) -> Dictionary:
	return {"type": "upgrade_stadium", "club": club_id, "seats": seats}

static func upgrade_stadium_from_dict(data: Dictionary) -> Dictionary:
	return upgrade_stadium(str(data.get("club", "")), int(data.get("seats", 0)))

static func _upgrade_stadium(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var club := loop._club(club_id)
	if club == null:
		return "no such club"
	if not (command.get("seats") is int or command.get("seats") is float):
		return "how many seats?"
	var seats := int(command["seats"])
	var problem := Stadium.upgrade(loop.world, club, seats)
	if problem == "":
		loop._news("finance", "%s add %d seats: the stadium now holds %d." % [club.name, seats, club.stadium_capacity], {"club": club_id})
	return problem

static func _tactics(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var values: Dictionary = command.get("values", {})
	var manager := loop._manager_for(club_id)
	for key in values:
		if TACTIC_RANGES.has(key):
			var bounds: Array = TACTIC_RANGES[key]
			if not (values[key] is float or values[key] is int) or float(values[key]) < float(bounds[0]) or float(values[key]) > float(bounds[1]):
				return "%s must be between %s and %s" % [key, bounds[0], bounds[1]]
		elif TACTIC_CHOICES.has(key):
			if not (TACTIC_CHOICES[key] as Array).has(values[key]):
				return "%s can't be %s" % [key, str(values[key])]
		elif key == "preferred_system":
			if not values[key] is String or manager == null or not manager.has_system(values[key]):
				return "no system called %s" % str(values[key])
		else:
			return "no tactic called %s" % key
	if manager == null or loop._club_team(club_id) == null:
		return "no manager for that club"
	for key in values:
		manager.set(key, float(values[key]) if TACTIC_RANGES.has(key) else values[key])
	loop._apply_manager(club_id)
	return ""

## G5's pre-match: the starting six in system slot order (each plays their slot's role).
static func _lineup(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var team := loop._club_team(club_id)
	var keys: Array = command.get("six", [])
	if keys.size() != 6:
		return "a lineup has six players"
	var six: Array[AthleteData] = []
	for key in keys:
		var athlete: AthleteData = null
		for candidate in team.match_players:
			if candidate.athlete_id == str(key):
				athlete = candidate
		if athlete == null:
			return "%s is not in the squad" % str(key)
		if six.has(athlete):
			return "%s is in the lineup twice" % athlete.last_name
		if team.unavailable.has(athlete):
			if Injuries.is_injured(athlete):
				return "%s is injured" % athlete.last_name
			if Suspensions.is_suspended(loop.world, athlete):
				return "%s is suspended" % athlete.last_name
			if NationalDuty.is_away(loop.world, athlete):
				return "%s is away with the national team" % athlete.last_name
			return "%s can't play yet (registered late)" % athlete.last_name
		six.append(athlete)
	team.court_players = six
	team.bench_players.clear()
	for athlete in team.match_players:
		if not six.has(athlete) and not team.unavailable.has(athlete):
			team.bench_players.append(athlete)
	team._sync_rotation_positions()
	return ""

## E1/E2: signing, buying, renewing and releasing players (Economy has the rules).
static func _squad_business(loop: CareerLoop, type: String, command: Dictionary, club_id: String) -> String:
	var world := loop.world
	var club := loop._club(club_id)
	var athlete := loop.find_athlete(str(command.get("athlete", "")))
	if athlete == null:
		return "no such player"
	var wage := float(command.get("wage", 0.0))
	var seasons := int(command.get("seasons", 2))
	var joins := type in ["sign", "buy"]
	var problem := ""
	if joins:
		problem = Economy.window_problem(world, club, loop.current_day())
		if problem == "":
			problem = Registrations.limit_problem(world, club, loop.current_day())
		if problem != "":
			return problem
	if type == "renew" and Loans.on_loan(world, athlete):
		return "%s is here on loan: his parent club holds his contract" % athlete.last_name
	var previous := Economy.club_of(world, athlete)
	var previous_nation := previous.nation_id if previous != null else ""
	var done := ""
	match type:
		"sign":
			done = "signed"
			problem = Economy.sign_free_agent(world, club, athlete, wage, seasons, loop.season_year)
		"buy":
			done = "bought"
			problem = Economy.buy(world, club, athlete, float(command.get("fee", 0.0)), wage, seasons, loop.season_year)
		"renew":
			done = "renewed"
			problem = Economy.renew(club, athlete, wage, seasons, loop.season_year)
		"release":
			done = "released"
			problem = Economy.release(world, club, athlete, loop.season_year)
	if problem != "":
		return problem
	loop._news("squad", "%s %s %s %s." % [club.name, done, athlete.first_name, athlete.last_name],
		{"club": club_id, "athlete": athlete.athlete_id})
	if joins:
		CareerTransfers.late_registration_news(loop, club, athlete,
			Registrations.register(world, club, athlete, previous_nation, loop.current_day()))
	return ""

## G5's pre-match: who serves first (the starting rotation), the libero and the system.
static func _match_plan(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var team := loop._club_team(club_id)
	var server := str(command.get("server", ""))
	if server != "" and not team.court_players.any(func(a: AthleteData) -> bool: return a.athlete_id == server):
		return "the first server must be in the starting six"
	var libero := str(command.get("libero", ""))
	if libero != "" and not team.bench_players.any(func(a: AthleteData) -> bool: return a.athlete_id == libero):
		return "the libero must come from the bench"
	var system_id := str(command.get("system", ""))
	var manager := loop._manager_for(club_id)
	if system_id != "" and (manager == null or not manager.has_system(system_id)):
		return "no system called %s" % system_id
	loop.first_servers[club_id] = server
	team.team_strategy.libero_choice = libero
	if command.has("system"):
		if system_id == "":
			loop.match_systems.erase(club_id)
		else:
			loop.match_systems[club_id] = system_id
		loop._apply_manager(club_id)
	return ""

## G4: the manager's playbook (systems as plain data, TeamSystem.to_dict()).
static func _playbook(loop: CareerLoop, type: String, command: Dictionary, club_id: String) -> String:
	var manager := loop._manager_for(club_id)
	if manager == null:
		return "no manager for that club"
	var problem := _save_system(manager, command) if type == "save_system" \
		else _delete_system(loop, manager, club_id, str(command.get("system_id", "")))
	if problem == "":
		loop._apply_manager(club_id)
	return problem

## Adds a system to the playbook, or replaces the one with its id. A new system gets the
## next free "custom-<n>" id here, so ids never depend on the client or the clock.
static func _save_system(manager: ManagerData, command: Dictionary) -> String:
	var data: Variant = command.get("system")
	var problem := TeamSystem.problem_with(data)
	if problem != "":
		return problem
	var entry := TeamSystem.from_dict(data).to_dict()
	var existing: Variant = manager.playbook_entry(entry["id"])
	if existing != null:
		manager.systems[manager.systems.find(existing)] = entry
		return ""
	if manager.systems.size() >= PLAYBOOK_SIZE:
		return "the playbook holds %d systems" % PLAYBOOK_SIZE
	var number := 1
	while manager.playbook_entry("custom-%d" % number) != null:
		number += 1
	entry["id"] = "custom-%d" % number
	manager.systems.append(entry)
	return ""

## G4.3: the command keeping `system_id` as the club's system against `opponent_id` (a
## standing order on its manager, seam 7); "" goes back to the usual system. Plain data
## (seam 1): `from_dict()` of what this gives is the same command.
static func opponent_system(club_id: String, opponent_id: String, system_id: String) -> Dictionary:
	return {"type": "opponent_system", "club": club_id, "opponent": opponent_id, "system": system_id}

## The command a save, the journal or another client hands back as plain data, checked for
## its shape only (submit() checks the ids); {} when it isn't one.
static func opponent_system_from_dict(data: Dictionary) -> Dictionary:
	if str(data.get("type", "")) != "opponent_system":
		return {}
	for key in ["club", "opponent", "system"]:
		if not data.get(key) is String:
			return {}
	return opponent_system(data["club"], data["opponent"], data["system"])

static func _opponent_system(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var manager := loop._manager_for(club_id)
	if manager == null:
		return "no manager for that club"
	var opponent := str(command.get("opponent", ""))
	if loop._club(opponent) == null:
		return "no such club"
	if opponent == club_id:
		return "a club doesn't play itself"
	var system_id := str(command.get("system", ""))
	if system_id != "" and not manager.has_system(system_id):
		return "no system called %s" % system_id
	manager.set_system_against(opponent, system_id)
	# A match day against them already waiting plays the new choice.
	loop._apply_manager(club_id)
	return ""

## Removes a system from the playbook; a club that was going to play it plays the 5-1, and
## the standing orders that named it go back to the usual system (G4.3).
static func _delete_system(loop: CareerLoop, manager: ManagerData, club_id: String, system_id: String) -> String:
	var entry: Variant = manager.playbook_entry(system_id)
	if entry == null:
		return "no system called %s in your playbook" % system_id
	manager.systems.erase(entry)
	if manager.preferred_system == system_id:
		manager.preferred_system = "five_one"
	if str(loop.match_systems.get(club_id, "")) == system_id:
		loop.match_systems.erase(club_id)
	var orders: Dictionary = manager.standing_orders.get(ManagerData.OPPONENT_SYSTEMS, {})
	for opponent in orders.keys():
		if str(orders[opponent]) == system_id:
			manager.set_system_against(str(opponent), "")
	return ""

## G3: send the scouts to follow a club's matches, or call them back.
static func _scout(loop: CareerLoop, command: Dictionary) -> String:
	var target := str(command.get("target", ""))
	if loop._club(target) == null:
		return "no such club"
	if loop.human_clubs.has(target):
		return "you see your own club's matches already"
	var assignments := loop.scouting.assignments
	if bool(command.get("on", true)):
		if assignments.has(target):
			return "your scouts already follow %s" % loop._name(target)
		if assignments.size() >= Scouting.SCOUTS:
			return "your %d scouts are all busy" % Scouting.SCOUTS
		assignments.append(target)
	else:
		if not assignments.has(target):
			return "your scouts don't follow %s" % loop._name(target)
		assignments.erase(target)
	loop._sync_scouted_clubs()
	return ""

## G3's option: every player's ratings visible, without scouting.
static func _ratings_visible(loop: CareerLoop, command: Dictionary) -> String:
	if not command.get("on") is bool:
		return "on is true or false"
	loop.scouting.ratings_visible = command["on"]
	return ""

static func _take_job(loop: CareerLoop, club_id: String) -> String:
	if not loop.job_offers.has(club_id):
		return "that club hasn't offered you a job"
	CareerBoard.move_human_to(loop, club_id)
	return ""

## E2 (decision 60): the answer to an AI club's bid for one of the manager's players, or to
## its loan request or offer.
static func _answer_bid(loop: CareerLoop, type: String, command: Dictionary) -> String:
	var bid: Dictionary = {}
	for pending in loop.pending_bids:
		if pending["id"] == str(command.get("bid", "")):
			bid = pending
	if bid.is_empty() or int(bid["closes"]) < loop.current_day():
		return "no such bid (it may have lapsed)"
	if not loop.human_clubs.has(str(bid["club"])):
		return "you don't manage that club"
	if type == "reject_bid":
		loop.pending_bids.erase(bid)
		return ""
	var athlete := loop.find_athlete(str(bid["athlete"]))
	var club := loop._club(str(bid["club"]))
	var kind := str(bid.get("kind", "transfer"))
	if kind == "loan_offer":
		return _accept_loan_offer(loop, bid, club, athlete)
	if athlete == null or not club.team.match_players.has(athlete):
		loop.pending_bids.erase(bid)
		return "that player isn't in your squad any more"
	var problem := Economy.window_problem(loop.world, club, loop.current_day())
	if problem != "":
		return problem
	if kind == "loan":
		return _accept_loan_request(loop, bid, club, athlete)
	return _sell(loop, bid, club, athlete)

static func _sell(loop: CareerLoop, bid: Dictionary, club: ClubData, athlete: AthleteData) -> String:
	var buyer := loop._club(str(bid["buyer"]))
	# A full squad releases its weakest player first, as it planned when it bid.
	if Economy._bid_problem(loop.world, buyer, athlete, float(bid["wage"]), loop.season_year) != "":
		loop.pending_bids.erase(bid)
		return "the bid fell through: %s can't sign them now" % buyer.name
	# Checked before anyone is released for the new player.
	var fee := float(bid["fee"])
	if fee < Economy.asking_price(club, athlete, loop.season_year) or fee + Economy.room_cost(loop.world, buyer, loop.season_year) > buyer.balance:
		loop.pending_bids.erase(bid)
		return "the bid fell through: %s can't pay for them now" % buyer.name
	Economy.make_room(loop.world, buyer, loop.season_year)
	var problem := Economy.buy(loop.world, buyer, athlete, fee, float(bid["wage"]), 2, loop.season_year)
	if problem != "":
		loop.pending_bids.erase(bid)
		return "the bid fell through: %s" % problem
	loop.pending_bids = loop.pending_bids.filter(func(b: Dictionary) -> bool: return b["athlete"] != bid["athlete"])
	loop._news("squad", "%s sold %s %s to %s for %s." % [club.name, athlete.first_name, athlete.last_name, buyer.name,
		Economy.money(fee)], {"club": club.id, "athlete": athlete.athlete_id})
	return ""

## E2 (decision 61): accepting an AI club's request to borrow one of the manager's players.
static func _accept_loan_request(loop: CareerLoop, request: Dictionary, club: ClubData, athlete: AthleteData) -> String:
	var problem := Economy.window_problem(loop.world, club, loop.current_day())
	if problem != "":
		return problem
	var borrower := loop._club(str(request["buyer"]))
	problem = Loans.borrow_problem(loop.world, borrower, athlete, float(request["fee"]), loop.season_year, true)
	if problem == "" and club.team.match_players.size() <= Economy.MIN_SQUAD:
		problem = "you'd have fewer than %d players" % (Economy.MIN_SQUAD)
	if problem != "":
		loop.pending_bids.erase(request)
		return "the loan fell through: %s" % problem
	Loans.start(loop.world, club, borrower, athlete, float(request["fee"]), float(request["option"]), loop.season_year, true)
	loop.pending_bids = loop.pending_bids.filter(func(b: Dictionary) -> bool: return b["athlete"] != request["athlete"])
	loop._news("squad", "%s loaned %s %s to %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
		borrower.name, Economy.money(float(request["fee"])), Loans.option_text(float(request["option"]))],
		{"club": club.id, "athlete": athlete.athlete_id})
	return ""

## E2 (decision 61): the manager's own loans. "loan_out" {club, athlete, fee, option, borrower
## (optional: the most reputable interested club otherwise)}; "loan_in" {club, athlete, fee,
## option}; "exercise_option" {club, athlete}. Fees and options are money; option 0 is none.
static func _loan(loop: CareerLoop, command: Dictionary, club_id: String) -> String:
	var club := loop._club(club_id)
	var athlete := loop.find_athlete(str(command.get("athlete", "")))
	if athlete == null:
		return "no such player"
	var kind := str(command["type"])
	var fee := float(command.get("fee", 0.0))
	var option := maxf(float(command.get("option", 0.0)), 0.0)
	var text := ""
	if kind == "exercise_option":
		var loan := Loans.loan_of(loop.world, athlete.athlete_id)
		if loan.is_empty() or loan["borrower"] != club_id:
			return "%s isn't here on loan" % athlete.last_name
		var problem := Loans.exercise(loop.world, athlete.athlete_id, loop.season_year)
		if problem != "":
			return problem
		text = "%s took up the option and bought %s %s from %s for %s." % [club.name, athlete.first_name, athlete.last_name,
			loop._name(str(loan["parent"])), Economy.money(float(loan["option"]))]
	else:
		if Loans.on_loan(loop.world, athlete):
			return "%s is already on loan" % athlete.last_name
		var problem := Economy.window_problem(loop.world, club, loop.current_day())
		if problem != "":
			return problem
		if kind == "loan_out":
			if not club.team.match_players.has(athlete):
				return "not in your squad"
			if club.team.match_players.size() <= Economy.MIN_SQUAD:
				return "you'd have fewer than %d players" % Economy.MIN_SQUAD
			var keen := Loans.interested(loop.world, club, athlete, fee, option, loop.season_year, loop.human_clubs)
			var borrower: ClubData = null
			for candidate in keen:
				if candidate.id == str(command.get("borrower", candidate.id)):
					borrower = candidate
					break
			if borrower == null:
				return "no club will take %s on loan for a fee of %s%s" % [athlete.last_name, Economy.money(fee),
					"" if option > 0.0 else " (an option to buy might tempt one)"]
			Loans.start(loop.world, club, borrower, athlete, fee, option, loop.season_year, true)
			text = "%s loaned %s %s to %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
				borrower.name, Economy.money(fee), Loans.option_text(option)]
		else:
			var parent := Economy.club_of(loop.world, athlete)
			if parent == null:
				return "%s has no club: sign them as a free agent" % athlete.last_name
			if parent == club:
				return "already in the squad"
			if loop.human_clubs.has(parent.id):
				return "that club is managed by a person"
			problem = Registrations.limit_problem(loop.world, club, loop.current_day())
			if problem != "":
				return problem
			problem = Loans.lend_problem(loop.world, parent, athlete, fee, option, loop.season_year)
			if problem == "":
				problem = Loans.borrow_problem(loop.world, club, athlete, fee, loop.season_year)
			if problem != "":
				return problem
			Loans.start(loop.world, parent, club, athlete, fee, option, loop.season_year)
			text = "%s borrowed %s %s from %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
				parent.name, Economy.money(fee), Loans.option_text(option)]
			CareerTransfers.late_registration_news(loop, club, athlete, Registrations.register(loop.world, club, athlete, parent.nation_id, loop.current_day()))
	loop._news("squad", text, {"club": club_id, "athlete": athlete.athlete_id})
	return ""

## E2: accepting an AI club's offer of one of its players on loan. A full squad stays full
## (the manager makes room first; the offer waits until it lapses).
static func _accept_loan_offer(loop: CareerLoop, offer: Dictionary, club: ClubData, athlete: AthleteData) -> String:
	var lender := loop._club(str(offer["buyer"]))
	if athlete == null or lender == null or not lender.team.match_players.has(athlete) or Loans.on_loan(loop.world, athlete):
		loop.pending_bids.erase(offer)
		return "the offer fell through: the player is no longer available"
	var problem := Economy.window_problem(loop.world, club, loop.current_day())
	if problem == "":
		problem = Registrations.limit_problem(loop.world, club, loop.current_day())
	if problem == "":
		problem = Loans.borrow_problem(loop.world, club, athlete, float(offer["fee"]), loop.season_year)
	if problem != "":
		return problem
	Loans.start(loop.world, lender, club, athlete, float(offer["fee"]), float(offer["option"]), loop.season_year)
	CareerTransfers.late_registration_news(loop, club, athlete, Registrations.register(loop.world, club, athlete, lender.nation_id, loop.current_day()))
	loop.pending_bids.erase(offer)
	loop._news("squad", "%s borrowed %s %s from %s for the season (fee %s%s)." % [club.name, athlete.first_name, athlete.last_name,
		lender.name, Economy.money(float(offer["fee"])), Loans.option_text(float(offer["option"]))],
		{"club": club.id, "athlete": athlete.athlete_id})
	return ""
