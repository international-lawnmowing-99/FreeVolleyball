class_name ServerStore
extends RefCounted

## What a dedicated server keeps between runs (N8.2): its accounts (N3), its ranked ladder
## (N8) with the server clock it runs on, and its moderation data (N14: admins, bans,
## reports). One folder holds them, `--data-dir=PATH` (default `user://server/`), as three
## JSON files an admin can read: accounts.json, ladder.json (with the clock) and
## moderation.json. Beside them the admin may put `wordfilter.txt` (N14.1, WordFilter): the
## words free text masks. The server only reads it (at start), never writes it.
##
## Loading: a missing folder or file starts that part fresh. A file that is there but can't
## be read (not JSON, the wrong format, a newer version, the wrong shape) stops the server
## with an error naming it, and nothing is overwritten: a bad file is left for the admin to
## fix or move aside, never silently replaced by an empty one.
##
## Saving writes each file to `<name>.tmp`, then renames it over the old one, so a crash
## mid-save leaves the previous file whole. The ladder and the clock share a file so a
## period's start and the clock it is measured on are always saved together.

const DEFAULT_DIR := "user://server"
const VERSION := 1
const ACCOUNTS_FILE := "accounts.json"
const LADDER_FILE := "ladder.json"
const MODERATION_FILE := "moderation.json"
const WORD_FILTER_FILE := "wordfilter.txt"
const FORMAT_PREFIX := "freevolleyball-server-"

var dir: String = ""
var accounts: AccountStore
var ladder: RankedLadder
var chat: ChatModeration
var clock: ServerClock

## Opens (or starts) the store in `data_dir`; `time_source` is the clock's source (see
## ServerClock), the engine's ticks by default. Returns {"store": ServerStore or null,
## "error": "" or why the server must not start}.
static func open(data_dir: String, time_source: Callable = Callable()) -> Dictionary:
	var store := ServerStore.new()
	store.dir = ProjectSettings.globalize_path(data_dir)
	if not DirAccess.dir_exists_absolute(store.dir):
		var made := DirAccess.make_dir_recursive_absolute(store.dir)
		if made != OK:
			return {"store": null, "error": "can't make the data folder %s (%s)" % [store.dir, error_string(made)]}
	var read := store._read(ACCOUNTS_FILE)
	if read.has("error"):
		return {"store": null, "error": read["error"]}
	var data: Dictionary = read["data"]
	var problem := _accounts_problem(data)
	if problem != "":
		return {"store": null, "error": store._bad(ACCOUNTS_FILE, problem)}
	store.accounts = AccountStore.from_dict(data)

	read = store._read(LADDER_FILE)
	if read.has("error"):
		return {"store": null, "error": read["error"]}
	data = read["data"]
	problem = _ladder_problem(data)
	if problem != "":
		return {"store": null, "error": store._bad(LADDER_FILE, problem)}
	store.ladder = RankedLadder.from_dict(data.get("ladder", {}))
	# Nobody waiting in the queue is still connected after a restart.
	store.ladder.queue.clear()
	store.clock = ServerClock.new(float(data.get("clock", 0.0)), time_source)

	read = store._read(MODERATION_FILE)
	if read.has("error"):
		return {"store": null, "error": read["error"]}
	data = read["data"]
	problem = _moderation_problem(data)
	if problem != "":
		return {"store": null, "error": store._bad(MODERATION_FILE, problem)}
	store.chat = ChatModeration.from_dict(data)

	var filter := WordFilter.load_file(store.path_of(WORD_FILTER_FILE))
	if filter["filter"] == null:
		return {"store": null, "error": filter["error"]}
	store.chat.word_filter = filter["filter"]
	return {"store": store, "error": ""}

## Gives a room manager this store's accounts, ladder and moderation.
func attach(manager: RoomManager) -> void:
	manager.accounts = accounts
	manager.ladder = ladder
	manager.chat = chat

## Saves everything, the clock at its reading now. Returns "" or what went wrong (the old
## files are then still whole).
func save() -> String:
	var problem := _write(ACCOUNTS_FILE, accounts.to_dict())
	if problem == "":
		var ladder_data := ladder.to_dict()
		ladder_data["queue"] = {}
		problem = _write(LADDER_FILE, {"clock": clock.now(), "ladder": ladder_data})
	if problem == "":
		problem = _write(MODERATION_FILE, chat.to_dict())
	return problem

func path_of(file_name: String) -> String:
	return dir.path_join(file_name)

## {"data": Dictionary} (empty when the file is missing), or {"error"}.
func _read(file_name: String) -> Dictionary:
	var path := path_of(file_name)
	if not FileAccess.file_exists(path):
		return {"data": {}}
	var text := FileAccess.get_file_as_string(path)
	if text == "" and FileAccess.get_open_error() != OK:
		return {"error": "can't read %s (%s)" % [path, error_string(FileAccess.get_open_error())]}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"error": _bad(file_name, "not JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])}
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		return {"error": _bad(file_name, "not a JSON object")}
	var wrapper: Dictionary = parsed
	if str(wrapper.get("format", "")) != FORMAT_PREFIX + file_name.get_basename():
		return {"error": _bad(file_name, "not a FreeVolleyball server %s file" % file_name.get_basename())}
	var version: Variant = wrapper.get("version")
	if not (version is float or version is int) or int(version) < 1:
		return {"error": _bad(file_name, "no version")}
	if int(version) > VERSION:
		return {"error": _bad(file_name, "saved by a newer server (version %d; this one reads %d)" % [int(version), VERSION])}
	if not wrapper.get("data") is Dictionary:
		return {"error": _bad(file_name, "no data")}
	return {"data": wrapper["data"]}

func _bad(file_name: String, why: String) -> String:
	return "%s is damaged: %s. The server won't start over it; fix it, or move it aside to start that part fresh" % [
		path_of(file_name), why]

func _write(file_name: String, data: Dictionary) -> String:
	var path := path_of(file_name)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "can't write %s (%s)" % [temp, error_string(FileAccess.get_open_error())]
	var wrapper := {"format": FORMAT_PREFIX + file_name.get_basename(), "version": VERSION, "data": data}
	file.store_string(JSON.stringify(wrapper, "\t", true, true))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp)
		return "can't write %s (%s)" % [temp, error_string(write_error)]
	var renamed := DirAccess.rename_absolute(temp, path)
	if renamed != OK:
		return "can't replace %s (%s)" % [path, error_string(renamed)]
	return ""

static func _accounts_problem(data: Dictionary) -> String:
	if not data.get("accounts", {}) is Dictionary or not data.get("tokens", {}) is Dictionary:
		return "accounts and tokens must be objects"
	for key in data.get("accounts", {}):
		var account: Variant = data["accounts"][key]
		if not account is Dictionary:
			return "account %s is not an object" % key
		for field in ["name", "salt", "hash"]:
			if not account.get(field) is String:
				return "account %s has no %s" % [key, field]
		if not _is_number(account.get("iterations")):
			return "account %s has no iterations" % key
		if not account.get("muted", []) is Array or not account.get("blocked", []) is Array:
			return "account %s: muted and blocked must be lists" % key
	for key in data.get("tokens", {}):
		var token: Variant = data["tokens"][key]
		if not token is Dictionary or not _is_number(token.get("expires")) \
				or not (data.get("accounts", {}) as Dictionary).has(str(token.get("account", ""))):
			return "token %s is not a valid login" % str(key).left(8)
	return ""

static func _ladder_problem(data: Dictionary) -> String:
	if data.is_empty():
		return ""
	if not _is_number(data.get("clock")) or float(data["clock"]) < 0.0:
		return "no clock"
	if not data.get("ladder") is Dictionary:
		return "no ladder"
	var ladder_data: Dictionary = data["ladder"]
	if not ladder_data.get("players", {}) is Dictionary or not ladder_data.get("period_results", []) is Array:
		return "players must be an object and period_results a list"
	for account in ladder_data.get("players", {}):
		var entry: Variant = ladder_data["players"][account]
		if not entry is Dictionary:
			return "player %s is not an object" % account
		for field in ["rating", "deviation", "volatility", "games", "wins"]:
			if not _is_number(entry.get(field)):
				return "player %s has no %s" % [account, field]
	for result in ladder_data.get("period_results", []):
		if not result is Dictionary or not (ladder_data.get("players", {}) as Dictionary).has(str(result.get("winner", ""))) \
				or not (ladder_data.get("players", {}) as Dictionary).has(str(result.get("loser", ""))):
			return "a result names a player who isn't on the ladder"
	for field in ["period_length", "period_start"]:
		if ladder_data.has(field) and not _is_number(ladder_data[field]):
			return "%s is not a number" % field
	if RankedLadder.period_length_error(float(ladder_data.get("period_length", 0.0))) != "":
		return "period_length out of range"
	return ""

static func _moderation_problem(data: Dictionary) -> String:
	if not data.get("admins", []) is Array or not data.get("bans", {}) is Dictionary or not data.get("reports", []) is Array:
		return "admins and reports must be lists and bans an object"
	for admin in data.get("admins", []):
		if not admin is String:
			return "an admin is not a name"
	for account in data.get("bans", {}):
		if not _is_number(data["bans"][account]):
			return "the ban on %s has no end" % account
	var ids := {}
	for report in data.get("reports", []):
		if not report is Dictionary or not report.get("from") is String or not report.get("about") is String:
			return "a report is not a report"
		if report.has("id"):
			if not _is_number(report["id"]) or ids.has(int(report["id"])):
				return "report ids must be numbers, each once"
			ids[int(report["id"])] = true
		if report.has("status") and not str(report["status"]) in [ChatModeration.OPEN, ChatModeration.RESOLVED, ChatModeration.DISMISSED]:
			return "report %s has an unknown status" % str(report.get("id", "?"))
	if data.has("next_report_id") and not _is_number(data["next_report_id"]):
		return "next_report_id is not a number"
	return ""

static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and not is_nan(float(value))
