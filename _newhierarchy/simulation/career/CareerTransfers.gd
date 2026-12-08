class_name CareerTransfers
extends RefCounted

## E2: the transfer market over a career: the windows on the calendar, AI clubs' bids and loan
## offers for the human clubs, the AI market in winter windows, and the news of transfers,
## loans and contracts. Economy, Loans and TransferWindows have the rules; the bids and the
## calendar stay on the CareerLoop passed to every function.

## How many of the summer's AI transfers make the news: the biggest fees, and every one
## in or out of a club in the human manager's league.
const TRANSFER_HEADLINES := 5
## The day (month, day) of the season's contract reminder.
const CONTRACT_REMINDER := Vector2i(2, 1)
## The first day of the year from which a window counts as a winter one (not the summer's).
const WINTER_FROM := Vector2i(11, 1)
## How much less often an AI club buys in a winter window than in the summer (a first guess).
const WINTER_ACTIVITY := 0.35

static func transfer_news(loop: CareerLoop, transfers: Array) -> void:
	var watched := {}
	for club_id in loop.human_clubs:
		var club := loop._club(club_id)
		var league := Economy.league_of(loop.world, club)
		if league != null:
			for other in league.clubs:
				watched[other.id] = true
	var lines: PackedStringArray = []
	for index in range(transfers.size()):
		var move: Dictionary = transfers[index]
		var from: ClubData = move["from"]
		var to: ClubData = move["to"]
		if index < TRANSFER_HEADLINES or watched.has(from.id) or watched.has(to.id):
			var athlete: AthleteData = move["athlete"]
			lines.append("%s %s to %s from %s (%s)" % [athlete.first_name, athlete.last_name, to.name, from.name,
				Economy.money(float(move["fee"]))])
	if not lines.is_empty():
		loop._news("transfers", "The summer's transfers (%d in all): %s." % [transfers.size(), "; ".join(lines)], {})

## E2: news (and a stop) when each human club's transfer window opens and a week before it
## closes, for the season starting on 1 July `year`.
static func schedule_transfer_windows(loop: CareerLoop, year: int) -> void:
	var nations := {}
	for club_id in loop.human_clubs:
		var league := Economy.league_of(loop.world, loop._club(club_id))
		if league != null:
			nations[league.nation_id] = league.transfer_windows
	for nation_id in nations:
		for window in TransferWindows.in_season(nations[nation_id], year):
			var data := {"nation": nation_id, "name": window["name"], "closes": window["closes"]}
			data["phase"] = "open"
			if int(window["opens"]) > loop.calendar.today:
				loop.calendar.schedule(window["opens"], "transfer_window", data, [], true)
			elif int(window["closes"]) >= loop.calendar.today:
				on_transfer_window(loop, {"data": data})
			var reminder := int(window["closes"]) - TransferWindows.CLOSING_REMINDER_DAYS
			if reminder > int(window["opens"]) and reminder >= loop.calendar.today:
				data["phase"] = "closing"
				loop.calendar.schedule(reminder, "transfer_window", data, [], true)

static func on_transfer_window(loop: CareerLoop, event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	if not loop.human_clubs.any(func(club_id: String) -> bool: return loop._club(club_id).nation_id == str(data["nation"])):
		return
	var closes := GameDate.describe(int(data["closes"]))
	var text: String = "The %s is open until %s: sign players in the Transfers tab." % [data["name"], closes] if data["phase"] == "open" \
		else "The %s closes in %d days, on %s." % [data["name"], TransferWindows.CLOSING_REMINDER_DAYS, closes]
	loop._news("transfer_window", text, data.duplicate())
	raise_bids(loop, str(data["nation"]), int(data["closes"]))

## E2 (decision 60): AI clubs bid for the players of the human clubs in `nation_id` whose
## window is open until `closes`; each bid is news and waits for accept_bid or reject_bid.
static func raise_bids(loop: CareerLoop, nation_id: String, closes: int) -> void:
	for club_id in loop.human_clubs:
		var club := loop._club(club_id)
		if club == null or club.nation_id != nation_id:
			continue
		for bid in Economy.ai_bids(loop.world, club, loop.season_year, loop.human_clubs, loop._rng):
			var athlete := loop.find_athlete(str(bid["athlete"]))
			if loop.pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == bid["athlete"] and b["buyer"] == bid["buyer"]):
				continue
			var entry := bid.duplicate()
			entry["id"] = "bid-%d" % loop._next_bid
			loop._next_bid += 1
			entry["club"] = club_id
			entry["closes"] = closes
			loop.pending_bids.append(entry)
			loop._news("bid", "%s bid %s for %s %s (wage %s). Accept or reject it in the Transfers tab before %s." % [
				loop._name(str(bid["buyer"])), Economy.money(float(bid["fee"])), athlete.first_name, athlete.last_name,
				Economy.money(float(bid["wage"])), GameDate.describe(closes)], entry.duplicate())
		# E2: and AI clubs offer the club their spare youngsters on loan.
		for offer in Loans.ai_offers(loop.world, club, loop.season_year, loop.human_clubs, loop._rng):
			if loop.pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == offer["athlete"] and b["club"] == club_id):
				continue
			var athlete := loop.find_athlete(str(offer["athlete"]))
			var entry := {"id": "bid-%d" % loop._next_bid, "kind": "loan_offer", "buyer": offer["lender"], "athlete": offer["athlete"],
				"fee": offer["fee"], "option": offer["option"], "wage": athlete.wage, "club": club_id, "closes": closes}
			loop._next_bid += 1
			loop.pending_bids.append(entry)
			loop._news("bid", "%s offer you %s %s (aged %d, overall %.0f) on loan for the season, for a fee of %s%s (you pay the wage, %s). Accept or reject it in the Transfers tab before %s." % [
				loop._name(str(offer["lender"])), athlete.first_name, athlete.last_name, athlete.age_on(loop.current_day()),
				athlete.overall(), Economy.money(float(offer["fee"])), Loans.option_text(float(offer["option"])),
				Economy.money(athlete.wage), GameDate.describe(closes)], entry.duplicate())
		# E2 (decision 61): and lower clubs ask to borrow its youngsters.
		for request in Loans.ai_requests(loop.world, club, loop.season_year, loop.human_clubs, loop._rng):
			if loop.pending_bids.any(func(b: Dictionary) -> bool: return b["athlete"] == request["athlete"] and b["buyer"] == request["borrower"]):
				continue
			var athlete := loop.find_athlete(str(request["athlete"]))
			var entry := {"id": "bid-%d" % loop._next_bid, "kind": "loan", "buyer": request["borrower"], "athlete": request["athlete"],
				"fee": request["fee"], "option": request["option"], "wage": athlete.wage, "club": club_id, "closes": closes}
			loop._next_bid += 1
			loop.pending_bids.append(entry)
			loop._news("bid", "%s ask to borrow %s %s for the season, for a fee of %s%s. Accept or reject it in the Transfers tab before %s." % [
				loop._name(str(request["borrower"])), athlete.first_name, athlete.last_name, Economy.money(float(request["fee"])),
				Loans.option_text(float(request["option"])), GameDate.describe(closes)], entry.duplicate())

static func on_contract_reminder(loop: CareerLoop, event: Dictionary) -> void:
	var year := int(event["data"]["year"])
	for club_id in loop.human_clubs:
		var ending: Array = loop._club(club_id).team.match_players.filter(func(a: AthleteData) -> bool: return a.contract_until <= year)
		if ending.is_empty():
			continue
		loop._news("contracts", "Contracts ending this season: %s. Renew them in the Squad tab before 30 June, or they leave." % ", ".join(
			ending.map(func(a: AthleteData) -> String: return "%s %s" % [a.first_name, a.last_name])), {"club": club_id})

## News of the loans that ended at the season's end, for the human clubs.
static func loan_end_news(loop: CareerLoop, ended: Dictionary) -> void:
	for what in ["bought", "returned"]:
		for loan in ended[what]:
			for side in ["parent", "borrower"]:
				var club_id := str(loan[side])
				if not loop.human_clubs.has(club_id):
					continue
				var athlete := loop.find_athlete(str(loan["athlete"]))
				var athlete_name := "%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else str(loan["athlete"])
				var line := "%s took up the option to buy %s from %s for %s." % [loop._name(str(loan["borrower"])), athlete_name,
					loop._name(str(loan["parent"])), Economy.money(float(loan["option"]))] if what == "bought" \
					else "%s's loan at %s is over: back to %s." % [athlete_name, loop._name(str(loan["borrower"])), loop._name(str(loan["parent"]))]
				loop._news("squad", line, {"club": club_id, "athlete": str(loan["athlete"])})

## E2: AI clubs buy in their league's winter windows too: an event on each day a winter window
## opens somewhere, for the season starting on 1 July `year`.
static func schedule_ai_winter_windows(loop: CareerLoop, year: int) -> void:
	var by_day := {}
	var winter_from := GameDate.from_ymd(year, WINTER_FROM.x, WINTER_FROM.y)
	for nation_id in loop.world.leagues_by_nation:
		var leagues: Array = loop.world.leagues_by_nation[nation_id]
		if leagues.is_empty():
			continue
		for window in TransferWindows.in_season((leagues[0] as LeagueData).transfer_windows, year):
			var opens := int(window["opens"])
			if opens < winter_from or opens < loop.calendar.today or limited_window((leagues[0] as LeagueData).transfer_windows, opens):
				continue
			if not by_day.has(opens):
				by_day[opens] = []
			if not (by_day[opens] as Array).has(nation_id):
				(by_day[opens] as Array).append(nation_id)
	var days: Array = by_day.keys()
	days.sort()
	for day in days:
		var nations: Array = by_day[day]
		nations.sort()
		loop.calendar.schedule(day, "ai_winter_window", {"nations": nations, "year": year}, [], false)

## A winter window opens for some leagues: their AI clubs may buy from clubs whose own window
## is open that day, less often than in the summer. The squads change, so anything played
## ahead is thrown away (P2).
static func on_ai_winter_window(loop: CareerLoop, event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	var buyers := {}
	for nation_id in data["nations"]:
		buyers[nation_id] = true
	var open := {}
	for nation_id in loop.world.leagues_by_nation:
		var leagues: Array = loop.world.leagues_by_nation[nation_id]
		if not leagues.is_empty() and not TransferWindows.open_on((leagues[0] as LeagueData).transfer_windows, loop.calendar.today).is_empty():
			open[nation_id] = true
	var moves := Economy.ai_transfers(loop.world, int(data["year"]), loop.human_clubs, loop._rng, buyers, open, WINTER_ACTIVITY)
	if moves.is_empty():
		return
	if loop.season != null:
		loop.season.presimulated.clear()
	var home_nations := {}
	for club_id in loop.human_clubs:
		home_nations[loop._club(club_id).nation_id] = true
	var local: Array = moves.filter(func(move: Dictionary) -> bool:
		return home_nations.has((move["to"] as ClubData).nation_id) or home_nations.has((move["from"] as ClubData).nation_id))
	for move in local.slice(0, 5):
		var athlete: AthleteData = move["athlete"]
		loop._news("transfers", "%s sign %s %s from %s (%s)." % [(move["to"] as ClubData).name, athlete.first_name, athlete.last_name,
			(move["from"] as ClubData).name, Economy.money(float(move["fee"]))], {})
	if local.size() > 5:
		loop._news("transfers", "%d more winter transfers in your league." % (local.size() - 5), {})

## E2: a player registered late plays only from a later round (Registrations.gd).
static func late_registration_news(loop: CareerLoop, club: ClubData, athlete: AthleteData, from_round: int) -> void:
	if from_round > 0:
		loop._news("squad", "%s %s was registered after the window's first period: he plays from round %d of the league." % [
			athlete.first_name, athlete.last_name, from_round], {"club": club.id, "athlete": athlete.athlete_id})

## Whether the window opening on `day` limits signings (Italy's extra registration): the AI
## market doesn't run in those.
static func limited_window(windows: Array, day: int) -> bool:
	return TransferWindows.open_on(windows, day).has("max_signings")
