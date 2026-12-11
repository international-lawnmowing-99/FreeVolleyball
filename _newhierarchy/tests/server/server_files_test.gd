extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N1.2: the small server export carries only what the server reaches (ServerFiles). These
## check that list: no art, but every file the server loads. The export itself is checked by
## building it (tools/server/build_server.sh) and playing seed 7 with it.

const ServerPreset = preload("res://_newhierarchy/tools/server/server_preset.gd")

var _files: ServerFiles
var _reached: Array[String] = []

func _reach() -> Array[String]:
	if _files == null:
		_files = ServerFiles.new()
		_reached = _files.reachable()
	return _reached

func test_the_server_needs_no_art() -> void:
	_reach()
	var chains: Array[String] = []
	for path in _files.art_reached():
		chains.append(" -> ".join(_files.chain(path)))
	check(chains.is_empty(), "the server reaches no models, textures or fonts: %s" % str(chains))
	for path in _reached:
		for folder in ServerFiles.ART_FOLDERS:
			check(not path.begins_with(folder), "%s is in an art folder" % path)

func test_files_left_out_are_only_loaded_at_run_time() -> void:
	_reach()
	check_eq(_files.static_loads_of_not_loaded(), [] as Array[String], "nothing preloads a file left out")
	for path in ServerFiles.NOT_LOADED.keys():
		check(not _reached.has(path), "%s is left out" % path)

func test_the_list_holds_what_the_server_loads() -> void:
	var reached := _reach()
	for path in ServerFiles.ENTRY_POINTS + ServerFiles.autoload_paths():
		check(reached.has(path), "%s (entry point or autoload)" % path)
	# Every script in the server folder but a client's and one nothing uses yet, the data files
	# and the classes the sim builds a world and a match from.
	var not_server := ["WebSocketMatchClient.gd", "TeamUpload.gd"]
	for name in DirAccess.get_files_at("res://_newhierarchy/server"):
		if (name.ends_with(".gd") or name.ends_with(".tscn")) and not name in not_server:
			check(reached.has("res://_newhierarchy/server/" + name), "server/%s" % name)
	for name in DirAccess.get_files_at("res://Data"):
		if name.get_extension() in ["txt", "json"]:
			check(reached.has("res://Data/" + name), "Data/%s" % name)
	for name in ["MatchSimulation", "RallyEngine", "TeamData", "AthleteData", "RulesProfile", "MatchTimeline", "SimEnums"]:
		var path := _class_path(name)
		check(path != "" and reached.has(path), "class %s (%s)" % [name, path])

func test_the_preset_lists_resources_and_plain_text_apart() -> void:
	var reached := _reach()
	var text: String = ServerPreset.preset_text(reached)
	check(text.contains("name=\"%s\"" % ServerPreset.PRESET_NAME), "named")
	check(text.contains("dedicated_server=true"), "a dedicated-server export, so ServerMain.tscn is the main scene")
	check(text.contains("export_filter=\"resources\""), "only the listed resources and what they depend on")
	check(text.contains("\"res://_newhierarchy/server/ServerMain.tscn\""), "the main scene is listed")
	check(text.contains("Data/firstNames.txt"), "the name lists go in through the include filter")
	check(not text.contains("\"res://Data/firstNames.txt\""), "and not as resources")

func test_comments_and_strings_name_no_classes() -> void:
	check_eq(ServerFiles._strip_comment("var a := \"# not a comment\" # a comment"), "var a := \"# not a comment\" ")
	var files := ServerFiles.new()
	# RallyRecorder says "Unknown Athlete" in a string; the legacy Athlete scene must not follow.
	var refs := files.references("res://_newhierarchy/simulation/rally/RallyRecorder.gd")
	check(not refs.has(_class_path("Athlete")), "a class name inside a string is not a reference")

func _class_path(name: String) -> String:
	for entry in ProjectSettings.get_global_class_list():
		if str(entry["class"]) == name:
			return str(entry["path"])
	return ""
