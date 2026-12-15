class_name OfficeAgenda
extends RefCounted

## What the office's time loop says (U3, docs/ui-design.md §5.3, §9.6), read from the career and
## never changing it: what needs the manager (and which of it must be answered before time
## moves), what the primary action will do and the status line beside it, and the next match.

## The primary action's kinds: go on to the next stop, open the waiting match to watch and coach,
## take the manager to what blocks, or let the assistant finish the match being watched.
const CONTINUE := &"continue"
const MATCH := &"match"
const NEEDS := &"needs"
const FINISH := &"finish"

## What needs the manager, most urgent first: [{"kind" ("bid", "offer", "lineup"), "text",
## "blocking" (must be answered before time moves), "destination" (where it is answered),
## and "bid" (a bid's id) or "club" (an offer's club) or "athlete"}].
static func needs_you(loop: CareerLoop, club_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if loop == null:
		return out
	var stop := next_stop_day(loop)
	for offer in loop.job_offers:
		out.append({"kind": "offer", "club": str(offer), "destination": &"inbox", "blocking": loop.job_offers_required,
			"text": ("Choose your new club: %s wants you" if loop.job_offers_required else "Job offer from %s") % loop._name(str(offer))})
	if club_id != "":
		for bid in loop.bids_for(club_id):
			# Lapses before the office is seen again (a bid's last day is before the next stop).
			var closes := int(bid["closes"])
			out.append({"kind": "bid", "bid": str(bid["id"]), "destination": &"inbox", "athlete": str(bid["athlete"]),
				"blocking": stop < 0 or closes < stop, "text": "%s (answer by %s)" % [bid_title(loop, bid), Fmt.date_short(closes)]})
		var club := loop._club(club_id)
		if club != null and loop.has_match_day():
			for athlete in club.team.court_players:
				var statuses := StatusBadge.statuses_of(loop, athlete)
				for status in statuses:
					if status["kind"] in [&"injured", &"suspended"]:
						out.append({"kind": "lineup", "athlete": athlete.athlete_id, "destination": &"squad", "blocking": false,
							"text": "%s is in your six but %s" % [athlete.last_name, StatusBadge.WORDS[status["kind"]].to_lower()]})
						break
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return bool(a["blocking"]) and not bool(b["blocking"]))
	return out

static func blocking(loop: CareerLoop, club_id: String) -> Array[Dictionary]:
	return needs_you(loop, club_id).filter(func(item: Dictionary) -> bool: return item["blocking"])

## A bid in a line: "Modena bid $1.2M for Rossi", "Modena ask to borrow Rossi", "Modena offer
## you Rossi on loan".
static func bid_title(loop: CareerLoop, bid: Dictionary) -> String:
	var athlete := loop.find_athlete(str(bid["athlete"]))
	var who := athlete.last_name if athlete != null else "a player"
	var buyer := loop._name(str(bid["buyer"]))
	match str(bid.get("kind", "transfer")):
		"loan_offer":
			return "%s offer you %s on loan" % [buyer, who]
		"loan":
			return "%s ask to borrow %s" % [buyer, who]
	return "%s bid %s for %s" % [buyer, Fmt.money(float(bid["fee"])), who]

## What accepting `bid` costs, for its confirmation (principle 8).
static func accept_cost(loop: CareerLoop, bid: Dictionary) -> String:
	var athlete := loop.find_athlete(str(bid["athlete"]))
	var who := "%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else "The player"
	var buyer := loop._name(str(bid["buyer"]))
	match str(bid.get("kind", "transfer")):
		"loan_offer":
			return "%s joins you on loan for the season. You pay %s now and his wage, %s a year%s." % [who, Fmt.money(float(bid["fee"])),
				Fmt.money(float(bid["wage"])), Loans.option_text(float(bid.get("option", 0.0)))]
		"loan":
			return "%s goes on loan to %s for the season. They pay you %s%s." % [who, buyer, Fmt.money(float(bid["fee"])),
				Loans.option_text(float(bid.get("option", 0.0)))]
	return "%s leaves for %s today. You receive %s and no longer pay his wage." % [who, buyer, Fmt.money(float(bid["fee"]))]

## The first day from today where "continue" stops, or -1.
static func next_stop_day(loop: CareerLoop) -> int:
	return loop.calendar.next_stop_day() if loop != null and loop.calendar != null else -1

## The primary action (§5.3): {"action", "label", "status", "assistant" (whether the secondary
## "Let the assistant play it" goes beside it)}. `live` is whether the manager is watching the
## match live.
static func primary(loop: CareerLoop, club_id: String, live: bool) -> Dictionary:
	var waiting := loop.match_day()
	var blockers := blocking(loop, club_id)
	if not blockers.is_empty():
		return {"action": NEEDS, "assistant": false,
			"label": ("%d items need you" if blockers.size() != 1 else "%d item needs you") % blockers.size(),
			"status": "Before you go on: " + "; ".join(blockers.map(func(item: Dictionary) -> String: return str(item["text"]))) + "."}
	if live:
		var opponent := _opponent(loop, waiting, club_id) if not waiting.is_empty() else ""
		return {"action": FINISH, "assistant": false, "label": "Let the assistant finish it",
			"status": "Watching your match against %s live. Your assistant can finish it for you." % opponent if opponent != "" else "Watching your match live."}
	if not waiting.is_empty():
		var status := "Match day: %s against %s (%s)." % ["home" if waiting["home"] == club_id else "away", _opponent(loop, waiting, club_id),
			waiting["competition"]]
		if loop.detailed_human_leagues:
			return {"action": MATCH, "assistant": true, "label": "Go to the match", "status": status}
		return {"action": CONTINUE, "assistant": false, "label": "Let the assistant play it", "status": status}
	var stop := next_stop_day(loop)
	var next := next_match(loop, club_id)
	var status := ""
	if next.has("day") and int(next["day"]) == stop:
		status = "%s is a match day: %s against %s." % [Fmt.date_day(stop), "home" if next["home"] else "away",
			loop._name(str(next["opponent"]))]
	elif stop >= 0:
		status = "Nothing needs you before %s." % Fmt.date_day(stop)
	return {"action": CONTINUE, "assistant": false, "label": "Continue to %s" % Fmt.date_day(stop) if stop >= 0 else "Continue",
		"status": status}

static func _opponent(loop: CareerLoop, data: Dictionary, club_id: String) -> String:
	return loop._name(str(data["away"] if data["home"] == club_id else data["home"]))

## The club's next match: {"day", "opponent", "home" (bool), "competition", "waiting" (it is
## today's, held for the manager)}, or {} with "rests" true when the club rests in the next
## league round, or {} when nothing is scheduled.
static func next_match(loop: CareerLoop, club_id: String) -> Dictionary:
	var waiting := loop.match_day()
	if not waiting.is_empty():
		return {"day": loop.current_day(), "opponent": str(waiting["away"] if waiting["home"] == club_id else waiting["home"]),
			"home": waiting["home"] == club_id, "competition": str(waiting["competition"]), "waiting": true}
	var day := loop.calendar.today
	var last := day + 400
	while day < last:
		for event in loop.calendar.events_on(day):
			if str(event["kind"]) != LiveSeason.EVENT_KIND:
				continue
			var data: Dictionary = event["data"]
			if data["home"] == club_id or data["away"] == club_id:
				return {"day": day, "opponent": str(data["away"] if data["home"] == club_id else data["home"]),
					"home": data["home"] == club_id, "competition": str(data["competition"]), "waiting": false}
		day += 1
	# Only each competition's next round is on the calendar, so a club resting in a league with an
	# odd number of clubs has no match there yet. Nobody rests in the play-offs (later stages).
	var league := league_id(loop, club_id)
	for event in loop.calendar.pending_of(LiveSeason.EVENT_KIND):
		if league != "" and str(event["data"]["competition"]) == league and int(event["data"].get("stage", 0)) == 0:
			return {"rests": true}
	return {}

## "Next: Sunday 5 July 2026 against Modena (home), ITA-L1", the resting line, or "No match
## scheduled" (G2's line, kept as the card's summary).
static func next_match_text(loop: CareerLoop, club_id: String) -> String:
	var next := next_match(loop, club_id)
	if next.has("rests"):
		return "Next: your club rests in the next league round"
	if next.is_empty():
		return "No match scheduled"
	return "%s: %s against %s (%s), %s" % ["Today" if next["waiting"] else "Next", Fmt.date_long(int(next["day"])),
		loop._name(str(next["opponent"])), "home" if next["home"] else "away", next["competition"]]

## The id of the league `club_id` plays in, or "".
static func league_id(loop: CareerLoop, club_id: String) -> String:
	var club := loop._club(club_id) if club_id != "" else null
	if club == null:
		return ""
	for league in loop.world.leagues_by_nation.get(club.nation_id, []):
		if league.tier == club.tier:
			return league.id
	return ""

## The club's league row ({} when it has none): rank, played, wins, losses, match_points.
static func table_row(loop: CareerLoop, club_id: String) -> Dictionary:
	var league := league_id(loop, club_id)
	if league == "":
		return {}
	for row in loop.season.table(league):
		if str(row["team"]) == club_id:
			return row
	return {}

## The club's last `count` league results, oldest first, as "W" or "L".
static func form(loop: CareerLoop, club_id: String, count: int = 5) -> Array[String]:
	var out: Array[String] = []
	var league := league_id(loop, club_id)
	var running: CompetitionProgress = loop.season.progress.get(league) if league != "" else null
	if running == null:
		return out
	for result in running.played():
		if result["home"] != club_id and result["away"] != club_id:
			continue
		var home_sets := 0
		for set_score in result.get("sets", []):
			home_sets += 1 if set_score.x > set_score.y else 0
		var home_won: bool = home_sets * 2 > (result.get("sets", []) as Array).size()
		out.append("W" if home_won == (result["home"] == club_id) else "L")
	return out.slice(maxi(out.size() - count, 0))
