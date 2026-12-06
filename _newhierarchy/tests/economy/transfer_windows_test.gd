extends "res://_newhierarchy/tests/framework/TestCase.gd"

## E2: transfer windows from Data/transfer_windows.json, kept on each league, saved, and
## enforced on the human manager's signings, with news when they open and before they close.

func _day(year: int, month: int, day: int) -> int:
	return GameDate.from_ymd(year, month, day)

func test_the_default_window_ends_before_the_season() -> void:
	var windows := TransferWindows.for_nation("VAT")
	check_eq(windows.size(), 1, "one window where nothing is published")
	check(not TransferWindows.open_on(windows, _day(2026, 7, 1)).is_empty(), "open from 1 July")
	check(not TransferWindows.open_on(windows, _day(2026, 9, 30)).is_empty(), "to 30 September")
	check(TransferWindows.open_on(windows, _day(2026, 10, 1)).is_empty(), "shut before the league starts in mid-October")
	check(TransferWindows.open_on(windows, _day(2027, 1, 20)).is_empty(), "and through the season")
	check_eq(TransferWindows.next_opening(windows, _day(2026, 10, 1)), _day(2027, 7, 1), "next July")
	check(TransferWindows.describe(windows, _day(2026, 11, 1)).contains("closed"), "described as closed")

func test_italy_uses_its_published_windows() -> void:
	var windows := TransferWindows.for_nation("ITA")
	check_eq(str(TransferWindows.open_on(windows, _day(2026, 7, 10)).get("name")), "Volley Mercato", "the Volley Mercato to 15 July")
	var late := TransferWindows.open_on(windows, _day(2026, 7, 20))
	check_eq(int(late.get("eligible_from_round", 0)), 4, "late summer registrations play from round 4")
	check(not TransferWindows.open_on(windows, _day(2027, 2, 1)).is_empty(), "the winter window from 19 January")
	check(TransferWindows.open_on(windows, _day(2027, 1, 18)).is_empty(), "not before")
	check_eq(int(TransferWindows.open_on(windows, _day(2027, 3, 1)).get("max_signings", 0)), 1,
		"then one extra registration until 20 March")
	check(TransferWindows.open_on(windows, _day(2027, 3, 21)).is_empty(), "nothing after")
	check_eq(TransferWindows.in_season(windows, 2026).size(), 4, "four windows a season")

func test_a_window_over_the_new_year() -> void:
	var windows := [{"name": "Holiday", "opens": [12, 15], "closes": [1, 15]}]
	check(not TransferWindows.open_on(windows, _day(2027, 1, 3)).is_empty(), "open in January")
	check(not TransferWindows.open_on(windows, _day(2026, 12, 20)).is_empty(), "and December")
	check_eq(TransferWindows.dates(windows[0], _day(2027, 1, 3))["closes"], _day(2027, 1, 15), "closing in the new year")
	check(TransferWindows.open_on(windows, _day(2027, 2, 1)).is_empty(), "shut in February")

func test_signings_wait_for_the_window() -> void:
	var world := SimulationWorldState.new()
	world.generation_settings = WorldGenerationSettings.new()
	world.generation_settings.nation_ids.assign(["VAT"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	SimulationDirector.new().generate_game_world(world, rng)
	var club: ClubData = world.leagues_by_nation["VAT"][0].clubs[0]
	check_eq(world.leagues_by_nation["VAT"][0].transfer_windows, TransferWindows.for_nation("VAT"), "the league keeps its windows")
	var save := WorldSave.create(world)
	var loaded := WorldSave.restore(save)
	check_eq(loaded.leagues[0].transfer_windows, world.leagues[0].transfer_windows, "and saves them")
	var loop := CareerLoop.new()
	loop.detailed_human_leagues = false
	loop.hold_match_days = false
	loop.start(world, [club.id], 2026, 2)
	check(loop.inbox.any(func(item: Dictionary) -> bool: return item["kind"] == "transfer_window"), "the open window is in the news")
	var other: ClubData = world.leagues_by_nation["VAT"][0].clubs[1]
	var target: AthleteData = other.team.match_players[0]
	var command := {"type": "buy", "club": club.id, "athlete": target.athlete_id, "fee": 0.0, "wage": 0.0, "seasons": 1}
	check(not loop.submit(command).contains("window"), "in July the window doesn't stop a bid")
	var news := loop.continue_to_next_stop()
	check(news.any(func(item: Dictionary) -> bool: return item["kind"] == "transfer_window" and str(item["text"]).contains("closes in")),
		"a stop a week before it closes")
	check_eq(loop.current_day(), _day(2026, 9, 23), "on 23 September")
	check(loop.transfer_window_text(club.id).contains("open until"), "the hub says it's open")
	while loop.current_day() < _day(2026, 10, 1):
		loop.continue_to_next_stop()
	check(loop.submit(command).contains("closed"), "after 30 September it's shut")
	check(not loop.submit({"type": "renew", "club": club.id, "athlete": club.team.match_players[0].athlete_id, "wage": 1.0, "seasons": 1}).contains("window"),
		"renewals don't depend on the window")
	check(loop.transfer_window_text(club.id).contains("opens on"), "and says when it opens again")
