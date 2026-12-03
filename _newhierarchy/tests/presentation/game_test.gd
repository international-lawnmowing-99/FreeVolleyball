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
