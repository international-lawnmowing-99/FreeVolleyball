extends SceneTree

## Prints a fingerprint of a seeded career, for checking that a refactor of the career loop
## leaves its behaviour unchanged (fingerprint_probe.gd does the same for the rally engine).
## Run it before and after the change and compare the output:
##
##   godot --headless -s res://_newhierarchy/tests/framework/career_fingerprint_probe.gd
##
## It plays three seasons with the quick model as a manager who sends every kind of command
## (good and bad ones), answers bids, is sacked after the first season and takes a new job;
## then one detailed match day. It isn't a test, because the fingerprint changes whenever the
## career deliberately does.

const SEASONS := 3

## Every command's answer, in order, and how often each command type was accepted.
var _answers: Array = []
var _accepted: Dictionary = {}

func _initialize() -> void:
	var loop := _career(["ITA", "VAT"], "ITA", 77, false)
	_try_every_command(loop)
	print("commands: %s" % _fingerprint(loop))
	for _season in range(SEASONS):
		_play_season(loop)
		print("to %d: club %s, %s" % [loop.season_year, loop.human_clubs, _fingerprint(loop)])
	var kinds := {}
	for item in loop.inbox:
		kinds[item["kind"]] = int(kinds.get(item["kind"], 0)) + 1
	print("news: %s" % kinds)
	print("accepted: %s" % _accepted)
	var detailed := _career(["VAT"], "VAT", 63, true)
	detailed.advance_to_match_day()
	detailed.play_match_day()
	print("detailed match day: %s" % _fingerprint(detailed))
	quit(0)

func _career(nations: Array, nation: String, seed_value: int, detailed: bool) -> CareerLoop:
	var ids: Array[String] = []
	ids.assign(nations)
	var world := NewCareerScreen.make_world(seed_value, RulesProfile.Gender.MEN, ids, 0.3)
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = detailed
	loop.start(world, [world.leagues_by_nation[nation][0].clubs[1 if nation == "ITA" else 0].id], 2026, seed_value)
	return loop

func _submit(loop: CareerLoop, command: Dictionary) -> String:
	var answer := loop.submit(command)
	_answers.append([command, answer])
	if answer == "":
		_accepted[command["type"]] = int(_accepted.get(command["type"], 0)) + 1
	return answer

func _club(loop: CareerLoop, club_id: String) -> ClubData:
	for club in loop.world.clubs:
		if club.id == club_id:
			return club
	return null

func _try_every_command(loop: CareerLoop) -> void:
	var id: String = loop.human_clubs[0]
	var club := _club(loop, id)
	var other: ClubData = loop.world.clubs.filter(func(c: ClubData) -> bool: return c.id != id)[0]
	# Refused: every type for a club the manager doesn't run, with nothing filled in, and an unknown type.
	for type in ["tactics", "lineup", "sign", "buy", "renew", "release", "match_plan", "save_system", "delete_system",
			"scout", "ratings_visible", "accept_bid", "reject_bid", "loan_out", "loan_in", "exercise_option", "take_job", "nonsense"]:
		_submit(loop, {"type": type, "club": other.id})
		_submit(loop, {"type": type, "club": id} if type != "tactics" else {"type": type, "club": id, "values": {"nonsense": 1}})
	_submit(loop, {"type": "tactics", "club": id, "values": {"block_commit": 9.0}})
	_submit(loop, {"type": "tactics", "club": id, "values": {"libero_style": "goalkeeper"}})
	_submit(loop, {"type": "tactics", "club": id, "values": {"preferred_system": "nonsense"}})
	_submit(loop, {"type": "tactics", "club": id, "values": {"block_commit": 1.4, "dog_shot": 0.3, "setter_opposite_double_sub": true}})
	var six: Array = club.team.court_players.map(func(a: AthleteData) -> String: return a.athlete_id)
	_submit(loop, {"type": "lineup", "club": id, "six": [six[0], six[0], six[1], six[2], six[3], six[4]]})
	_submit(loop, {"type": "lineup", "club": id, "six": six.slice(1) + [six[0]]})
	var ours := RoleTemplates.four_two_system()
	ours.display_name = "Our 4-2"
	_submit(loop, {"type": "save_system", "club": id, "system": ours.to_dict()})
	_submit(loop, {"type": "save_system", "club": id, "system": ours.to_dict()})
	_submit(loop, {"type": "match_plan", "club": id, "server": six[2], "libero": club.team.bench_players[0].athlete_id, "system": "custom-1"})
	_submit(loop, {"type": "match_plan", "club": id, "server": "nobody"})
	_submit(loop, {"type": "delete_system", "club": id, "system_id": "custom-2"})
	_submit(loop, {"type": "scout", "club": id, "target": other.id})
	_submit(loop, {"type": "scout", "club": id, "target": other.id})
	_submit(loop, {"type": "scout", "club": id, "target": other.id, "on": false})
	_submit(loop, {"type": "ratings_visible", "on": true})

## The season's squad business (some of it refused, depending on the window and the money),
## then every stop to the season's end, answering bids as they come.
func _play_season(loop: CareerLoop) -> void:
	var year := loop.season_year
	_trade(loop)
	var answered := {}
	var stops := 0
	while loop.season_year == year and stops < 300:
		stops += 1
		loop.continue_to_next_stop()
		if loop.season_year != year:
			break
		for bid in loop.bids_for(str(loop.human_clubs[0])):
			if answered.has(bid["id"]):
				continue
			answered[bid["id"]] = true
			_submit(loop, {"type": "reject_bid" if answered.size() % 2 == 0 else "accept_bid", "bid": bid["id"]})
		if stops == 12:
			_trade(loop)
		# The board loses patience in the first season, so the manager is sacked and moves on.
		if year == 2026:
			loop.board_confidence[loop.human_clubs[0]] = -1.0
	if not loop.job_offers.is_empty():
		_submit(loop, {"type": "take_job", "club": loop.job_offers[0]})

func _trade(loop: CareerLoop) -> void:
	var id: String = loop.human_clubs[0]
	var club := _club(loop, id)
	club.balance += 1.0e8  # so deals go through
	var squad: Array = club.team.match_players.duplicate()
	squad.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return a.overall() < b.overall() if a.overall() != b.overall() else a.athlete_id < b.athlete_id)
	_submit(loop, {"type": "renew", "club": id, "athlete": squad[-1].athlete_id, "wage": squad[-1].wage * 2.0, "seasons": 3})
	_submit(loop, {"type": "loan_out", "club": id, "athlete": squad[1].athlete_id, "fee": 0.0,
		"option": Economy.value(squad[1], loop.season_year) * 1.2})
	for index in [0, 2, 3]:
		_submit(loop, {"type": "release", "club": id, "athlete": squad[index].athlete_id})
	var year := loop.season_year
	for athlete in loop.world.free_agent_players.slice(0, 30):
		if _submit(loop, {"type": "sign", "club": id, "athlete": athlete.athlete_id, "wage": Economy.wage_demand(athlete, year) * 1.5}) == "":
			break
	var targets: Array = []
	for other in loop.world.clubs:
		if other.id != id:
			targets.append_array(other.team.match_players.slice(-4))
	for target in targets:
		var loan := {"type": "loan_in", "club": id, "athlete": target.athlete_id, "fee": Economy.value(target, year),
			"option": Economy.value(target, year) * 2.0}
		if _submit(loop, loan) == "":
			_submit(loop, {"type": "exercise_option", "club": id, "athlete": target.athlete_id})
			break
	for target in targets:
		if _submit(loop, {"type": "buy", "club": id, "athlete": target.athlete_id, "fee": Economy.value(target, year) * 2.0,
				"wage": Economy.wage_demand(target, year) * 1.5}) == "":
			break

## A hash of the loop's save data, the answers so far, and each club's squad, money and manager.
func _fingerprint(loop: CareerLoop) -> String:
	var clubs: Array = loop.world.clubs.map(func(club: ClubData) -> Array:
		return [club.id, club.balance, loop.world.manager_of.get(club.id, ""), club.team.match_players.map(func(a: AthleteData) -> Array:
			return [a.athlete_id, a.wage, a.contract_until, a.overall()])])
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes([loop.to_dict(), _answers, clubs, loop.world.loans]))
	return "%d news, %d commands, %s" % [loop.inbox.size(), loop.command_journal.size(), hashing.finish().hex_encode().substr(0, 16)]
