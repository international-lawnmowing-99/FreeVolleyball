class_name ServerNode
extends Node

## Runs the dedicated server from its command-line arguments (N1, N1.1): serves rooms with
## `--listen=PORT` (and `--bind=ADDRESS`), or plays one loopback match with `--seed=N` and quits.
## With `--tls-cert=FILE --tls-key=FILE` (PEM; N2.1) it serves `wss://` instead of `ws://`.
## `--rating-period-days=N` or `--rating-period-hours=N` (N8.1) sets how long the ranked
## ladder's rating periods are; without either, a ladder keeps its own (by hand, by default).
## A listening server keeps its accounts, ladder and moderation in `--data-dir=PATH` (N8.2;
## default `user://server/`, see ServerStore): loaded at start, saved after every change, every
## SAVE_INTERVAL seconds (so the clock's reading stays close) and when it quits cleanly. A
## damaged file there stops the server with an error instead of being overwritten.
## server_main.gd adds it when run from the project, ServerMain.tscn in an exported server.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

## How often a running server saves even when nothing changed (seconds). Godot quits at once
## on SIGTERM or Ctrl-C without telling the scene, so this bounds how much of the clock a
## server stopped that way (or crashed) loses; changes themselves are saved as they happen.
const SAVE_INTERVAL := 60.0

var _transport: WebSocketServerTransport
var _manager: RoomManager
var _store: ServerStore
var _last_save: float = 0.0

func _ready() -> void:
	var seed_value := 7
	var listen_port := 0
	var bind := "127.0.0.1"
	var tls_cert := ""
	var tls_key := ""
	var data_dir := ServerStore.DEFAULT_DIR
	var period := rating_period_from_args(OS.get_cmdline_user_args())
	if str(period["error"]) != "":
		printerr("FreeVolleyball server: %s" % period["error"])
		get_tree().quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--listen="):
			listen_port = int(arg.trim_prefix("--listen="))
		elif arg.begins_with("--bind="):
			bind = arg.trim_prefix("--bind=")
		elif arg.begins_with("--tls-cert="):
			tls_cert = arg.trim_prefix("--tls-cert=")
		elif arg.begins_with("--tls-key="):
			tls_key = arg.trim_prefix("--tls-key=")
		elif arg.begins_with("--data-dir="):
			data_dir = arg.trim_prefix("--data-dir=")
	if data_dir.strip_edges() == "":
		printerr("FreeVolleyball server: --data-dir needs a folder")
		get_tree().quit(1)
		return
	if listen_port > 0:
		var tls: TLSOptions = null
		if tls_cert != "" or tls_key != "":
			if tls_cert == "" or tls_key == "":
				printerr("FreeVolleyball server: --tls-cert and --tls-key go together")
				get_tree().quit(1)
				return
			tls = WebSocketServerTransport.tls_from_files(tls_cert, tls_key)
			if tls == null:
				get_tree().quit(1)
				return
		var opened := ServerStore.open(data_dir)
		if str(opened["error"]) != "":
			printerr("FreeVolleyball server: %s" % opened["error"])
			get_tree().quit(1)
			return
		_store = opened["store"]
		_manager = make_room_manager(_store, float(period["seconds"]))
		_transport = WebSocketServerTransport.new(_manager)
		_transport.clock = _store.clock.now
		_last_save = _store.clock.now()
		var error := _transport.listen(listen_port, bind, tls)
		print("FreeVolleyball server: %s on %s://%s:%d (protocol %d)" % [
			"listening" if error == OK else error_string(error), "wss" if tls != null else "ws", bind,
			_transport.port, ServerMessages.PROTOCOL_VERSION])
		print("FreeVolleyball server: data in %s (%d accounts, %d on the ladder)" % [
			_store.dir, _store.accounts.accounts.size(), _store.ladder.players.size()])
		if error != OK:
			_store = null  # nothing ran, so nothing to save
			get_tree().quit(1)
		return
	var started := Time.get_ticks_msec()
	var result := ServerMain.play_loopback_match(seed_value)
	print("room %s: sets %d-%d, %d events streamed to each client, %d messages, %.1f s" % [
		result["room"], result["sets"][0], result["sets"][1], result["events"], result["messages"],
		(Time.get_ticks_msec() - started) / 1000.0])
	get_tree().quit(0)

## The rating period from the command line (N8.1): {"seconds": length, or 0 if not given,
## "error": "" or why the arguments were refused}. Takes whole days or whole hours, one or
## the other, within RankedLadder's limits (1 hour to 365 days).
static func rating_period_from_args(args: PackedStringArray) -> Dictionary:
	var seconds := 0.0
	var given := ""
	for arg in args:
		if not arg.begins_with("--rating-period"):
			continue
		var unit := 0.0
		var value := ""
		if arg.begins_with("--rating-period-days="):
			unit = 86400.0
			value = arg.trim_prefix("--rating-period-days=")
		elif arg.begins_with("--rating-period-hours="):
			unit = 3600.0
			value = arg.trim_prefix("--rating-period-hours=")
		else:
			return {"seconds": 0.0, "error": "unknown option %s (use --rating-period-days=N or --rating-period-hours=N)" % arg}
		if given != "":
			return {"seconds": 0.0, "error": "give the rating period once (%s and %s)" % [given, arg]}
		given = arg
		if not value.is_valid_int() or int(value) <= 0:
			return {"seconds": 0.0, "error": "%s: the rating period must be a whole number above 0" % arg}
		seconds = int(value) * unit
		var error := RankedLadder.period_length_error(seconds)
		if error != "":
			return {"seconds": 0.0, "error": "%s: %s" % [arg, error]}
	return {"seconds": seconds, "error": ""}

## The room manager a listening server runs: the store's accounts, ladder and moderation, and
## the rating period from the command line (0 keeps the ladder's own).
static func make_room_manager(store: ServerStore, rating_period: float) -> RoomManager:
	var manager := RoomManager.new(ServerMain.teams_for_seed)
	store.attach(manager)
	manager.rating_period = rating_period
	return manager

func _process(_delta: float) -> void:
	if _transport != null:
		_transport.poll()
	if _store != null and (_manager.take_changed() or _store.clock.now() - _last_save >= SAVE_INTERVAL):
		_save()

func _save() -> void:
	_last_save = _store.clock.now()
	var problem := _store.save()
	if problem != "":
		printerr("FreeVolleyball server: %s" % problem)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _store != null:
			_save()
			if what == NOTIFICATION_EXIT_TREE:
				_store = null
