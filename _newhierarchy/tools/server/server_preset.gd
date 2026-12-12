extends SceneTree

## Writes the "Linux Server (small)" export preset (N1.2): a dedicated-server export of only the
## files the server reaches (ServerFiles), so it leaves out the models, textures, fonts and
## client scenes. `tools/server/build_server.sh` uses it to export; run it alone to see the
## preset or the file list:
##
##   godot --headless -s res://_newhierarchy/tools/server/server_preset.gd -- --out=/tmp/preset.cfg
##   godot --headless -s res://_newhierarchy/tools/server/server_preset.gd -- --list
##
## It refuses (exit code 1) if the server reaches any art, naming how it gets there.

const PRESET_NAME := "Linux Server (small)"

func _initialize() -> void:
	var out := ""
	var list := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg == "--list":
			list = true
	var files := ServerFiles.new()
	var reached := files.reachable()
	var problems: Array[String] = []
	for path in files.art_reached():
		problems.append("art reached: " + " -> ".join(files.chain(path)))
	problems.append_array(files.static_loads_of_not_loaded())
	if not problems.is_empty():
		for problem in problems:
			printerr("server_preset: " + problem)
		quit(1)
		return
	if list:
		for path in reached:
			print(path)
		quit()
		return
	var text := preset_text(reached)
	if out == "":
		print(text)
	else:
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			printerr("server_preset: can't write %s" % out)
			quit(1)
			return
		file.store_string(text)
		file.close()
		print("server_preset: %d files in \"%s\", written to %s" % [reached.size(), PRESET_NAME, out])
	quit()

## The preset as a whole export_presets.cfg holding only it (index 0). Plain-text files (the
## name lists) aren't resources, so they go in through include_filter; the rest are listed.
static func preset_text(reached: Array[String]) -> String:
	var resources := PackedStringArray()
	var plain := PackedStringArray()
	for path in reached:
		if path.get_extension() == "txt":
			plain.append(path.trim_prefix("res://"))
		else:
			resources.append("\"%s\"" % path)
	var lines := PackedStringArray([
		"[preset.0]",
		"",
		"name=\"%s\"" % PRESET_NAME,
		"platform=\"Linux\"",
		"runnable=false",
		"advanced_options=false",
		"dedicated_server=true",
		"custom_features=\"\"",
		"export_filter=\"resources\"",
		"export_files=PackedStringArray(%s)" % ", ".join(resources),
		"include_filter=\"%s\"" % ", ".join(plain),
		"exclude_filter=\"\"",
		"export_path=\"\"",
		"patches=PackedStringArray()",
		"encryption_include_filters=\"\"",
		"encryption_exclude_filters=\"\"",
		"seed=0",
		"encrypt_pck=false",
		"encrypt_directory=false",
		"script_export_mode=2",
		"",
		"[preset.0.options]",
		"",
		"custom_template/debug=\"\"",
		"custom_template/release=\"\"",
		"debug/export_console_wrapper=0",
		"binary_format/embed_pck=false",
		"texture_format/s3tc_bptc=true",
		"texture_format/etc2_astc=false",
		"binary_format/architecture=\"x86_64\"",
		"",
	])
	return "\n".join(lines)
