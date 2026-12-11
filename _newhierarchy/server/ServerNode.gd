class_name ServerNode
extends Node

## Runs the dedicated server from its command-line arguments (N1, N1.1): serves rooms with
## `--listen=PORT` (and `--bind=ADDRESS`), or plays one loopback match with `--seed=N` and quits.
## With `--tls-cert=FILE --tls-key=FILE` (PEM; N2.1) it serves `wss://` instead of `ws://`.
## `--rating-period-days=N` or `--rating-period-hours=N` (N8.1) sets how long the ranked
## ladder's rating periods are; without either, a ladder keeps its own (by hand, by default).
## server_main.gd adds it when run from the project, ServerMain.tscn in an exported server.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

var _transport: WebSocketServerTransport

func _ready() -> void:
	var seed_value := 7
	var listen_port := 0
	var bind := "127.0.0.1"
	var tls_cert := ""
	var tls_key := ""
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
		var manager := RoomManager.new(ServerMain.teams_for_seed)
		manager.rating_period = float(period["seconds"])
		_transport = WebSocketServerTransport.new(manager)
		var error := _transport.listen(listen_port, bind, tls)
		print("FreeVolleyball server: %s on %s://%s:%d (protocol %d)" % [
			"listening" if error == OK else error_string(error), "wss" if tls != null else "ws", bind,
			_transport.port, ServerMessages.PROTOCOL_VERSION])
		if error != OK:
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

func _process(_delta: float) -> void:
	if _transport != null:
		_transport.poll()
