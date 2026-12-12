class_name CareerBoard
extends RefCounted

## E6: the boards and the job market over a career: the season's targets, the verdicts at its
## end, AI managers hired and fired, and the human manager's sackings, offers and moves. Board
## has the rules (pure functions); the targets, confidences and offers stay on the CareerLoop
## passed to every function.

## How far above their own reputation a club may be and still offer a manager a job.
const OFFER_REACH := 0.1
## Offers a manager gets: after a sacking (at least this many), and unasked after a season.
const OFFERS_AFTER_SACKING := 3
const OFFERS_UNASKED := 2
## How far an out-of-work manager's reputation may be from what a club looks for (E6).
const REHIRE_BAND := 0.1

## Every club's goal for the season (E5, SeasonGoals): from its squad's strength in its
## league, last season's finish, its reputation and its manager's ambition.
static func set_expectations(loop: CareerLoop, year: int) -> void:
	loop.expectations.clear()
	var last_finishes := loop._finishes(loop._previous_outcomes)
	var ambitions := {}
	for club in loop.world.clubs:
		var manager := loop._manager_for(club.id)
		if manager != null and not manager.is_human:
			ambitions[club.id] = manager.ambition
	for nation_id in loop.world.leagues_by_nation:
		var leagues: Array = loop.world.leagues_by_nation[nation_id]
		for league in leagues:
			# As many go down to the tier below as come up from it.
			var below := 0
			for other in leagues:
				if other.tier == league.tier + 1:
					below = other.promotion_places
			loop.expectations.merge(SeasonGoals.goals_for(league, below, last_finishes, ambitions, loop.career_seed, below))
	for club in loop.world.clubs:
		if not loop.board_confidence.has(club.id):
			loop.board_confidence[club.id] = Board.START_CONFIDENCE
	for club_id in loop.human_clubs:
		var expectation: Dictionary = loop.expectations.get(club_id, {})
		if not expectation.is_empty():
			loop._news("board", "The board's goal for %d/%02d: %s (they rank your squad %s of %d). Their confidence in you is %d %%." % [
				year, (year + 1) % 100, expectation["text"], Board.ordinal(int(expectation["criteria"]["squad"])), int(expectation["size"]),
				roundi(float(loop.board_confidence.get(club_id, Board.START_CONFIDENCE)) * 100.0)], {"club": club_id})

## The season's verdicts: every board judges its manager, AI managers who run out of
## confidence are replaced, the human may be sacked, and clubs with a new vacancy may make
## the human an offer.
static func board_review(loop: CareerLoop, outcomes: Dictionary, year: int) -> void:
	var finishes := loop._finishes(outcomes)
	var moved := {}
	var champions := {}
	for nation_id in outcomes:
		for club_id in outcomes[nation_id]["promoted"]:
			moved[club_id] = "promoted"
		for club_id in outcomes[nation_id]["relegated"]:
			moved[club_id] = "relegated"
		for league_outcome in outcomes[nation_id]["leagues"]:
			champions[str(league_outcome.get("champion", ""))] = true
	var vacancies: Array = []
	var day := loop.current_day()
	var sacked_human := ""
	for club in loop.world.clubs:
		var expectation: Dictionary = loop.expectations.get(club.id, {})
		if expectation.is_empty() or not finishes.has(club.id):
			continue
		var verdict := Board.judge(float(loop.board_confidence.get(club.id, Board.START_CONFIDENCE)), expectation,
			finishes[club.id], str(moved.get(club.id, "")), club.balance, loop.sack_below(club.id))
		loop.board_confidence[club.id] = verdict["confidence"]
		var manager := loop._manager_for(club.id)
		if manager != null:
			manager.reputation = Board.reputation_after(manager.reputation, expectation, finishes[club.id],
				str(moved.get(club.id, "")), champions.has(club.id))
		if loop.human_clubs.has(club.id):
			loop._news("board", "%s %s" % [club.name, verdict["text"]], {"club": club.id})
			if verdict["sacked"]:
				sacked_human = club.id
		elif verdict["sacked"]:
			hire_ai_manager(loop, club, year, day)
			vacancies.append(club.id)
	var manager := loop.human_manager()
	if manager == null:
		return
	if sacked_human != "":
		var club := loop._club(sacked_human)
		manager.leave_job("club", day)
		hire_ai_manager(loop, club, year, day)
		club.team.is_human = false
		loop.human_clubs.erase(sacked_human)
		loop._sync_scouted_clubs()
		loop.first_servers.erase(sacked_human)
		loop.job_offers = Board.offers_for(loop.world, vacancies, manager.reputation, 0.0, OFFERS_AFTER_SACKING, sacked_human)
		if loop.job_offers.size() < OFFERS_AFTER_SACKING:
			# Clubs further down will always take a manager on: the strongest of those
			# below the manager's reputation, from their own nation first.
			for extra in _clubs_that_would_hire(loop, manager, sacked_human):
				if loop.job_offers.size() >= OFFERS_AFTER_SACKING:
					break
				if not loop.job_offers.has(extra):
					loop.job_offers.append(extra)
		loop.job_offers_required = not loop.job_offers.is_empty()
		loop._news("sacked", "%s have sacked you. Choose your next club from the offers on the Home tab: %s." % [club.name,
			", ".join(loop.job_offers.map(func(id: String) -> String: return loop._name(id)))], {"club": sacked_human})
	else:
		var current := loop._club(str(loop.human_clubs[0])) if not loop.human_clubs.is_empty() else null
		loop.job_offers = Board.offers_for(loop.world, vacancies, manager.reputation, OFFER_REACH, OFFERS_UNASKED,
			current.id if current != null else "").filter(func(id: String) -> bool:
				return current == null or loop._club(id).reputation > current.reputation)
		loop.job_offers_required = false
		if not loop.job_offers.is_empty():
			loop._news("offers", "Job offers: %s want you as their manager (Home tab). Ignore them to stay." % ", ".join(
				loop.job_offers.map(func(id: String) -> String: return loop._name(id))), {})

## Clubs below the manager's reputation (not `excluding`), the manager's own nation first,
## then the strongest: they would sack their manager to hire this one.
static func _clubs_that_would_hire(loop: CareerLoop, manager: ManagerData, excluding: String) -> Array:
	var candidates: Array = loop.world.clubs.filter(func(club: ClubData) -> bool:
		return club.id != excluding and club.reputation <= manager.reputation)
	if candidates.is_empty():
		candidates = loop.world.clubs.filter(func(club: ClubData) -> bool: return club.id != excluding)
	var home := loop._nation_of(excluding)
	candidates.sort_custom(func(a: ClubData, b: ClubData) -> bool:
		if (a.nation_id == home) != (b.nation_id == home):
			return a.nation_id == home
		return a.reputation > b.reputation if a.reputation != b.reputation else a.id < b.id)
	return candidates.map(func(club: ClubData) -> String: return club.id)

## A new AI manager for `club` (the old one, if any, leaves), set up for the squad.
static func hire_ai_manager(loop: CareerLoop, club: ClubData, year: int, day: int) -> ManagerData:
	var old := loop._manager_for(club.id)
	if old != null and not old.is_human:
		old.leave_job("club", day)
	var wanted := clampf(club.reputation * 0.8 + 0.1, 0.0, 1.0)
	var manager := _unemployed_manager_for(loop, club, wanted, day)
	if manager == null:
		manager = ManagerData.generate("M-%s-%d" % [club.id, year], club.nation_id, hash([loop.career_seed, "manager", club.id, year]))
		manager.reputation = wanted
		loop.world.managers.append(manager)
	manager.take_job(club.id, "club", day)
	loop.world.manager_of[club.id] = manager.id
	manager.apply_to(club.team)
	loop.board_confidence[club.id] = Board.START_CONFIDENCE
	return manager

## E6: an AI manager out of work whom the club would hire: no job at all, never at this
## club before, and with a reputation within REHIRE_BAND of what the club looks for (not
## more than that above it), the best reputation first, ties by id. Null if nobody fits.
## Managers sacked this day stay out for now (they are only just available).
static func _unemployed_manager_for(loop: CareerLoop, club: ClubData, wanted: float, day: int) -> ManagerData:
	var best: ManagerData = null
	for manager in loop.world.managers:
		if manager.is_human or manager.current_team("club") != "" or manager.current_team("national") != "":
			continue
		if absf(manager.reputation - wanted) > REHIRE_BAND or manager.history.is_empty():
			continue
		var fits := true
		for job in manager.history:
			if str(job["team"]) == club.id or int(job["to_day"]) >= day:
				fits = false
		if not fits:
			continue
		if best == null or manager.reputation > best.reputation or (manager.reputation == best.reputation and manager.id < best.id):
			best = manager
	return best

## The human manager takes the job at `club_id` (E6): their old club, if any, hires an AI
## manager; the new club's manager leaves; the season's matches follow the manager.
static func move_human_to(loop: CareerLoop, club_id: String) -> void:
	var manager := loop.human_manager()
	var day := loop.current_day()
	for old_id in loop.human_clubs.duplicate():
		var old := loop._club(old_id)
		manager.leave_job("club", day)
		hire_ai_manager(loop, old, loop.season_year, day)
		old.team.is_human = false
		loop.first_servers.erase(old_id)
		loop.match_systems.erase(old_id)
	var club := loop._club(club_id)
	var previous := loop._manager_for(club_id)
	if previous != null:
		previous.leave_job("club", day)
	manager.take_job(club_id, "club", day)
	loop.world.manager_of[club_id] = manager.id
	manager.apply_to(club.team)
	club.team.is_human = true
	loop.human_clubs = [club_id]
	loop.scouting.assignments.erase(club_id)
	loop._sync_scouted_clubs()
	loop.board_confidence[club_id] = Board.START_CONFIDENCE
	loop.job_offers.clear()
	loop.job_offers_required = false
	if loop.season != null:
		loop.season.set_human_clubs(loop.human_clubs)
		loop.season.play = loop._play_for(loop.season_year)
	var expectation: Dictionary = loop.expectations.get(club_id, {})
	loop._news("new_job", "You are the new manager of %s.%s" % [club.name, "" if expectation.is_empty() else
		" The board's goal: %s." % expectation["text"]], {"club": club_id})
