extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G1: from the new-career screen to a running career, saved, listed and loaded again.

func test_a_new_career_starts_saves_and_loads() -> void:
	var start := NewCareerScreen.new()
	start.nation_ids.assign(["VAT", "ITA"])
	start._seed.value = 41
	start._gender.select(1)
	start._size.select(0)
	start.generate_now()
	check(start.world != null and start.world.clubs.size() > 0, "a world to choose from")
	check_eq(start.world.gender, RulesProfile.Gender.WOMEN, "the women's game, as chosen")
	check(start._nation.item_count == 2, "both nations listed (%d)" % start._nation.item_count)
	var club: ClubData = start.world.leagues_by_nation["VAT"][0].clubs[0]
	check(start.choose(club.id), "the club can be chosen")
	var got := {}
	start.started.connect(func(loop: CareerLoop, club_id: String) -> void:
		got["loop"] = loop
		got["club"] = club_id)
	start.start()
	check_eq(str(got.get("club", "")), club.id, "the career starts at the chosen club")
	var loop: CareerLoop = got["loop"]
	check(loop.detailed_human_leagues, "with the club's matches watchable")
	start.free()

	var game := GameMain.new()
	game.open_career(loop, club.id)
	check(game.hub != null and game.hub.loop == loop, "the hub opens on it")
	loop.continue_to_next_stop()
	var day := loop.current_day()
	var name := CareerSaves.name_for(club.name) + "_test"
	check_eq(CareerSaves.save(loop, club.id, name), OK, "saved")
	var listed := CareerSaves.list().filter(func(s: Dictionary) -> bool: return s["name"] == name)
	check(not listed.is_empty() and listed[0]["club_name"] == club.name, "and listed with its club")
	check(game.open_save(name), "and loaded")
	check_eq(game.hub.loop.current_day(), day, "on the same day")
	check(game.hub.loop != loop, "as a fresh career")
	check_eq(game.hub.club_id, club.id, "at the same club")
	CareerSaves.delete(name)
	check(CareerSaves.list().filter(func(s: Dictionary) -> bool: return s["name"] == name).is_empty(), "deleted")
	game.free()

func test_save_names_are_safe() -> void:
	check_eq(CareerSaves.name_for("Volley Club Città 1"), "volley_club_citt__1", "letters, digits and underscores only")

func test_continue_runs_off_the_main_thread() -> void:
	var world := NewCareerScreen.make_world(42, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.start(world, [club.id], 2026, 42)
	var hub := CareerHub.new()
	hub.threaded = true
	hub.show_career(loop, club.id)
	var day := loop.current_day()
	hub.continue_career()
	check(hub.busy(), "playing on a thread")
	check(hub._continue.disabled, "with continue disabled meanwhile")
	hub.continue_career()
	check_eq(hub.save_career(), ERR_BUSY, "and no saving half way")
	var waited := 0
	while hub.busy() and waited < 2000:
		OS.delay_msec(10)
		hub._process(0.0)
		waited += 1
	check_false(hub.busy(), "it finishes")
	check(loop.current_day() > day, "having moved the career on")
	check_false(hub._continue.disabled, "and continue is back")
	hub.free()

## G1 (d): after the new-career screen, a page with the club's stadium, money, budget, wage
## room, sponsor and the board's goal, then the hub.
func test_the_start_shows_the_budget() -> void:
	var game := GameMain.new()
	game.show_new_career()
	var start: NewCareerScreen = game.screen
	start.threaded = false
	start.nation_ids.assign(["VAT"])
	start._seed.value = 43
	start._size.select(0)
	start.generate_now()
	var club: ClubData = start.world.leagues_by_nation["VAT"][0].clubs[0]
	check(start.choose(club.id), "the club can be chosen")
	start.start()
	check(game.screen is CareerStartView, "the start page comes before the hub")
	var page: CareerStartView = game.screen
	var loop := page.loop
	check(club.stadium_capacity > 0, "the club has a stadium")
	check_eq(page.value_of("Stadium"), "%d seats" % club.stadium_capacity, "its capacity")
	check_eq(page.value_of("In the bank"), Economy.money(club.balance), "the money in the bank")
	check(page.value_of("Budget").begins_with(Economy.money(club.budget)), "the budget")
	check(page.value_of("Wages").contains(Economy.money(maxf(Economy.wage_room(club), 0.0))), "the wage room")
	check(page.value_of("Sponsor").begins_with(str(club.sponsor["name"])), "the sponsor")
	check_eq(page.value_of("The board's goal"), str(loop.expectations[club.id]["text"]), "the board's goal")
	check_eq(page.value_of("Difficulty"), "Normal", "and the difficulty")
	page.continued.emit()
	check(game.hub != null and game.hub.loop == loop and game.screen == game.hub, "then the hub")
	game.free()

## G1 (e): difficulty moves the human club's starting money and the board's patience, and
## nothing else: every other club, and the same seeded match, come out the same.
func test_difficulty_changes_money_and_patience_only() -> void:
	var balances := {}
	var results := {}
	var others := {}
	var loops := {}
	for level in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		var world := NewCareerScreen.make_world(44, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
		var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
		var loop := CareerLoop.new()
		loop.difficulty = level
		loop.start(world, [club.id], 2026, 44)
		loops[level] = loop
		balances[level] = club.balance
		others[level] = world.clubs.filter(func(c: ClubData) -> bool: return c.id != club.id).map(
			func(c: ClubData) -> float: return c.balance)
		loop.advance_to_match_day()
		var sim := loop.begin_match_day(false)
		sim.record_detail = false
		var rallies: Array = []
		while not sim.match_over and rallies.size() < 400:
			var point: Dictionary = sim.play_point()
			rallies.append([point.get("point_winner_name", ""), point.get("rally_time", 0.0)])
		results[level] = rallies
	check(not (results[Difficulty.Level.NORMAL] as Array).is_empty(), "a match was played")
	var normal := Difficulty.Level.NORMAL
	check(float(balances[Difficulty.Level.EASY]) > float(balances[normal]), "more money on Easy")
	check(float(balances[Difficulty.Level.HARD]) < float(balances[normal]), "less on Hard")
	check_eq(others[Difficulty.Level.EASY], others[normal], "other clubs' money the same on Easy")
	check_eq(others[Difficulty.Level.HARD], others[normal], "and on Hard")
	var club_id: String = (loops[normal] as CareerLoop).human_clubs[0]
	check((loops[Difficulty.Level.EASY] as CareerLoop).sack_below(club_id) < (loops[normal] as CareerLoop).sack_below(club_id),
		"a more patient board on Easy")
	check((loops[Difficulty.Level.HARD] as CareerLoop).sack_below(club_id) > (loops[normal] as CareerLoop).sack_below(club_id),
		"a less patient one on Hard")
	check_eq((loops[normal] as CareerLoop).sack_below(club_id), Board.SACK_BELOW, "Normal as before")
	var other_id: String = (loops[normal] as CareerLoop).world.clubs.filter(func(c: ClubData) -> bool: return c.id != club_id)[0].id
	check_eq((loops[Difficulty.Level.HARD] as CareerLoop).sack_below(other_id), Board.SACK_BELOW, "AI managers' boards unchanged")
	var verdict_easy := Board.judge(Board.START_CONFIDENCE, {}, [], "relegated", 1.0, (loops[Difficulty.Level.EASY] as CareerLoop).sack_below(club_id))
	var verdict_normal := Board.judge(Board.START_CONFIDENCE, {}, [], "relegated", 1.0, (loops[normal] as CareerLoop).sack_below(club_id))
	check(verdict_normal["sacked"] and not verdict_easy["sacked"], "the same season sacks on Normal, not on Easy")
	check_eq(results[Difficulty.Level.EASY], results[normal], "the same match on Easy")
	check_eq(results[Difficulty.Level.HARD], results[normal], "and on Hard")
	var hard: CareerLoop = loops[Difficulty.Level.HARD]
	var copy := CareerLoop.from_dict(hard.world, hard.to_dict())
	check_eq(copy.difficulty, Difficulty.Level.HARD, "the difficulty saves")
	check_eq(CareerLoop.from_dict(hard.world, _without(hard.to_dict(), "difficulty")).difficulty, normal,
		"an older save is Normal")

static func _without(data: Dictionary, key: String) -> Dictionary:
	var copy := data.duplicate()
	copy.erase(key)
	return copy
