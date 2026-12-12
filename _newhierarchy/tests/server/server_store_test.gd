extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N8.2: the dedicated server keeps its accounts, ladder and moderation in a data folder, on a
## clock that carries over restarts. A "restart" here is a new ServerStore on the same folder
## with a fake clock source that starts somewhere else, as a new process's ticks would.

const DAY := 86400.0

var _dir := ""

func before_each() -> void:
	_dir = "user://server_store_test_%d" % OS.get_process_id()
	_remove_dir()

func after_each() -> void:
	_remove_dir()

## A fake time source: set `fake["now"]` to move it.
func _source(fake: Dictionary) -> Callable:
	return func() -> float: return float(fake["now"])

func _open(fake: Dictionary) -> ServerStore:
	var opened := ServerStore.open(_dir, _source(fake))
	check_eq(opened["error"], "", "opens")
	return opened["store"]

func test_a_missing_folder_starts_fresh_and_saves_atomically() -> void:
	var fake := {"now": 40.0}
	var store := _open(fake)
	check(DirAccess.dir_exists_absolute(store.dir), "the folder is made")
	check(store.accounts.accounts.is_empty() and store.ladder.players.is_empty() and store.chat.bans.is_empty(), "everything fresh")
	check_eq(store.clock.now(), 0.0, "a new server's clock starts at 0")
	fake["now"] = 45.0
	check_eq(store.clock.now(), 5.0, "and counts the time since start")
	check_eq(store.save(), "", "saves")
	for file_name in [ServerStore.ACCOUNTS_FILE, ServerStore.LADDER_FILE, ServerStore.MODERATION_FILE]:
		check(FileAccess.file_exists(store.path_of(file_name)), "%s written" % file_name)
		check(not FileAccess.file_exists(store.path_of(file_name) + ".tmp"), "no temporary %s left" % file_name)
	# A crash mid-save leaves a temporary file beside the whole old one: it is ignored, then replaced.
	FileAccess.open(store.path_of(ServerStore.LADDER_FILE) + ".tmp", FileAccess.WRITE).store_string("{half a fi")
	var reopened := _open({"now": 0.0})
	check_eq(reopened.clock.now(), 5.0, "the whole file is read, not the half-written one")
	check_eq(reopened.save(), "", "and the next save replaces the leftover")
	check(not FileAccess.file_exists(store.path_of(ServerStore.LADDER_FILE) + ".tmp"), "leftover gone")

func test_accounts_ratings_and_the_period_carry_over_a_restart() -> void:
	var fake := {"now": 1000.0}
	var store := _open(fake)
	check_eq(store.accounts.register("Ana_1", "correct horse"), "", "registers")
	var login := store.accounts.login("Ana_1", "correct horse", 5000.0)
	store.accounts.register("Bea_2", "battery staple")
	store.accounts.block("Ana_1", "Bea_2")
	store.chat.admins.assign(["ana_1"])
	check_eq(store.chat.ban("ana_1", "bea_2", INF, 5000.0), "", "bans")
	store.ladder.set_period_length(DAY, store.clock.now())
	store.ladder.record("Ana_1", "Bea_2", 100.0)
	store.ladder.record("Ana_1", "Bea_2", DAY + 10.0)  # closes the first day
	store.ladder.join_queue("Bea_2", DAY + 20.0)
	fake["now"] = 1000.0 + DAY + 500.0
	check_eq(store.save(), "", "saves")
	var saved_ladder := store.ladder.to_dict()

	var again := _open({"now": 7.0})
	check_eq(again.clock.now(), DAY + 500.0, "the clock goes on from where it was saved")
	check_eq(again.accounts.account_for_token(str(login["token"]), 6000.0), "Ana_1", "the login token still works")
	check(not again.accounts.login("Ana_1", "correct horse", 6000.0).has("error"), "and the password")
	check(again.accounts.login("Ana_1", "wrong horse!", 6000.0).has("error"), "but not a wrong one")
	check(again.accounts.blocked_between("Bea_2", "Ana_1"), "block lists kept")
	check(again.chat.is_banned("Bea_2", 1.0e9), "a ban for ever stays for ever")
	check(again.chat.is_admin("Ana_1"), "admins kept")
	check(again.ladder.queue.is_empty(), "the queue is not: nobody in it is still connected")
	check_eq(again.ladder.period_length, DAY, "the period's length")
	check_eq(again.ladder.period_start, DAY, "and its start")
	check_eq(again.ladder.period_results, saved_ladder["period_results"], "the open period's results")
	for account in ["Ana_1", "Bea_2"]:
		for field in ["rating", "deviation", "volatility"]:
			check_eq(again.ladder.players[account][field], saved_ladder["players"][account][field], "%s's %s exactly" % [account, field])
		check_eq(typeof(again.ladder.players[account]["games"]), TYPE_INT, "games stay whole numbers")
	check_eq(again.ladder.players["Ana_1"]["games"], 1, "games")

## The same games with a restart in the middle of a period rate exactly as without one, and
## the period closes when the server has run its length, not at the clock's restart.
func test_periods_close_on_time_across_a_restart() -> void:
	var straight := RankedLadder.new()
	straight.set_period_length(DAY, 0.0)

	var fake := {"now": 50.0}
	var store := _open(fake)
	store.ladder.set_period_length(DAY, store.clock.now())
	for ladder in [straight, store.ladder]:
		ladder.record("a", "b", 0.2 * DAY)
		ladder.record("b", "c", 0.3 * DAY)
	fake["now"] = 50.0 + 0.6 * DAY
	store.save()

	var clock_fake := {"now": 3.0}
	var restarted := _open(clock_fake)
	var manager := ServerNode.make_room_manager(restarted, 0.0)
	check_eq(manager.ladder, restarted.ladder, "the server's rooms rate players on the loaded ladder")
	clock_fake["now"] = 3.0 + 0.3 * DAY
	manager.tick(restarted.clock.now())
	check_eq(manager.ladder.period_results.size(), 2, "0.9 days in: the period is still open")
	check(manager.take_changed() == false, "nothing to save yet")
	for ladder in [straight, manager.ladder]:
		ladder.record("c", "a", 0.95 * DAY)
	clock_fake["now"] = 3.0 + 0.45 * DAY
	manager.tick(restarted.clock.now())
	straight.advance(1.05 * DAY)
	check(manager.ladder.period_results.is_empty(), "1.05 days in: the first period has closed")
	check(manager.take_changed(), "and the server knows to save")
	check_eq(manager.ladder.period_start, DAY, "the next one started on time")
	check_eq(manager.ladder.players, straight.players, "rated exactly as without the restart")

func test_ranked_results_and_logins_through_the_server_are_saved() -> void:
	var fake := {"now": 0.0}
	var store := _open(fake)
	var manager := ServerNode.make_room_manager(store, 2.0 * 3600.0)
	var client := LoopbackClient.new("c1", manager)
	client.send("hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION})
	client.send("register", {"name": "Cleo", "password": "long enough"})
	LoopbackClient.deliver([client], client.take_outbox())
	check(manager.take_changed(), "registering asks for a save")
	check(not manager.take_changed(), "once")
	manager.tick(store.clock.now())
	check(manager.take_changed(), "timing the ladder's periods does too")
	check_eq(store.save(), "", "saved")
	var again := _open({"now": 0.0})
	check(again.accounts.accounts.has("cleo"), "the account is there after a restart")
	check_eq(again.ladder.period_length, 2.0 * 3600.0, "and the period setting")

func test_damaged_files_stop_the_server_and_are_left_alone() -> void:
	var store := _open({"now": 0.0})
	store.accounts.register("Dani", "password1")
	store.save()
	var cases := {
		ServerStore.ACCOUNTS_FILE: "{\"format\": \"freevolleyball-server-acc",
		ServerStore.LADDER_FILE: "[1, 2, 3]",
		ServerStore.MODERATION_FILE: JSON.stringify({"format": "freevolleyball-server-moderation", "version": 99, "data": {}}),
	}
	var shapes := [
		[ServerStore.LADDER_FILE, {"clock": 10.0, "ladder": {"players": {"x": {"rating": "high"}}}}],
		[ServerStore.LADDER_FILE, {"ladder": {}}],
		[ServerStore.ACCOUNTS_FILE, {"accounts": {"dani": {"name": "Dani"}}, "tokens": {}}],
		[ServerStore.MODERATION_FILE, {"admins": "everyone"}],
	]
	for file_name in cases:
		_check_refused(store, file_name, cases[file_name])
	for shape in shapes:
		var file_name: String = shape[0]
		var text := JSON.stringify({"format": "freevolleyball-server-" + file_name.get_basename(), "version": 1, "data": shape[1]})
		_check_refused(store, file_name, text)
	_check_refused(store, ServerStore.LADDER_FILE, JSON.stringify({"format": "freevolleyball-server-accounts", "version": 1, "data": {}}))

func _check_refused(store: ServerStore, file_name: String, text: String) -> void:
	var path := store.path_of(file_name)
	var good := FileAccess.get_file_as_string(path)
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	var opened := ServerStore.open(_dir, _source({"now": 0.0}))
	check(opened["store"] == null, "%s %s: refused" % [file_name, text.left(40)])
	check(str(opened["error"]).contains(file_name) and str(opened["error"]).contains("damaged"),
		"with an error naming the file (%s)" % opened["error"])
	check_eq(FileAccess.get_file_as_string(path), text, "and the file is left as it was")
	FileAccess.open(path, FileAccess.WRITE).store_string(good)

func test_a_missing_file_starts_only_that_part_fresh() -> void:
	var store := _open({"now": 0.0})
	store.accounts.register("Eva", "password1")
	store.ladder.record("Eva", "Fran")
	store.save()
	DirAccess.remove_absolute(store.path_of(ServerStore.LADDER_FILE))
	var again := _open({"now": 0.0})
	check(again.accounts.accounts.has("eva"), "accounts kept")
	check(again.ladder.players.is_empty() and again.clock.now() == 0.0, "a new ladder on a new clock")

func _remove_dir() -> void:
	var path := ProjectSettings.globalize_path(_dir)
	if not DirAccess.dir_exists_absolute(path):
		return
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)
