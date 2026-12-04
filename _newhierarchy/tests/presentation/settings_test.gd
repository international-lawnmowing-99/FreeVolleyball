extends "res://_newhierarchy/tests/framework/TestCase.gd"

## G0: the game's settings (autosave and its interval) and the hub's autosave.

const PATH := "user://settings_test.cfg"

func test_settings_are_kept() -> void:
	var settings := GameSettings.load_or_default(PATH)
	check(settings.autosave and settings.autosave_days == 7, "autosave weekly by default")
	settings.autosave = false
	settings.autosave_days = 30
	check_eq(settings.save(PATH), OK, "saved")
	var loaded := GameSettings.load_or_default(PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(not loaded.autosave and loaded.autosave_days == 30, "and read back")
	check_false(loaded.autosave_due(100, 0), "nothing is due with autosave off")
	loaded.autosave = true
	check_false(loaded.autosave_due(29, 0), "not before the interval")
	check(loaded.autosave_due(30, 0), "once it has passed")
	loaded.autosave_days = 0
	check(loaded.autosave_due(1, 0) and not loaded.autosave_due(5, 5), "every stop that moves the date")

func test_the_settings_page() -> void:
	var game := GameMain.new()
	game.settings = GameSettings.new()
	game.settings.autosave_days = 30
	game.show_settings()
	var autosave: CheckBox = game.screen.find_child("Autosave", true, false)
	var interval: OptionButton = game.screen.find_child("Interval", true, false)
	check(autosave != null and autosave.button_pressed, "the autosave box, ticked")
	check(interval != null and int(interval.get_item_metadata(interval.selected)) == 30, "the interval chosen")
	game.free()

func test_the_hub_autosaves_after_continue() -> void:
	var world := NewCareerScreen.make_world(44, RulesProfile.Gender.MEN, ["VAT"] as Array[String])
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.start(world, [club.id], 2026, 44)
	var hub := CareerHub.new()
	hub.show_career(loop, club.id)
	var name := GameSettings.autosave_name(club.name)
	CareerSaves.delete(name)
	hub.continue_career()
	check(_listed(name).is_empty(), "no settings, no autosave (tests and tools)")
	hub.settings = GameSettings.new()
	hub.settings.autosave_days = 0
	hub.continue_career()
	var listed := _listed(name)
	check_false(listed.is_empty(), "an autosave after continue")
	if not listed.is_empty():
		check_eq(int(listed[0]["day"]), loop.current_day(), "of the day reached")
	CareerSaves.delete(name)
	hub.free()

static func _listed(name: String) -> Array:
	return CareerSaves.list().filter(func(s: Dictionary) -> bool: return s["name"] == name)
