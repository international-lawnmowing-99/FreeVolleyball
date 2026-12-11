class_name ServerFiles
extends RefCounted

## The files the dedicated server can reach (N1.2), worked out from the source rather than kept
## by hand, so the small server export follows the code as it changes. Starting from the
## server's entry scene and script and the project's autoloads, it follows every `res://` path
## a file names in quotes (preload, load, FileAccess, ext_resource) and every global class a
## script names outside comments and strings (`class_name`, which Godot resolves at run time,
## so an export's own dependency scan misses it). It over-approximates: a class named in code
## that never runs on the server is still kept, which costs a few kilobytes, never a missing
## file. NOT_LOADED is the one way to leave a named file out.
##
## `server_preset.gd` writes the "Linux Server (small)" export preset from this list, and
## `tests/server/server_files_test.gd` checks the list holds no art and everything the server
## loads.

const ENTRY_POINTS: Array[String] = [
	"res://_newhierarchy/server/ServerMain.tscn",
	"res://_newhierarchy/server/server_main.gd",
]

## Files a reachable script names but the server never loads, with why. Only a run-time
## `load()` may name them: the test fails if one is preloaded or is a scene's ext_resource,
## since Godot would then load it with the script.
const NOT_LOADED := {
	"res://Scenes/MatchScene/MatchUI/ConsoleLine.tscn":
		"the Console autoload loads it on its first line, and the server writes none",
}

## Extensions of art the server must never need: models, textures, fonts, audio, shaders.
const ART_EXTENSIONS: Array[String] = [
	"glb", "gltf", "fbx", "obj", "dae", "blend", "mesh", "png", "jpg", "jpeg", "webp", "svg",
	"tga", "bmp", "exr", "hdr", "ktx", "dds", "ttf", "otf", "woff", "woff2", "fnt", "wav",
	"ogg", "mp3", "gdshader", "shader",
]

## Folders that hold only art.
const ART_FOLDERS: Array[String] = ["res://Models/", "res://Textures/", "res://Fonts/"]

## Resource types the server never needs (checked on `.tres`/`.tscn` headers).
const ART_TYPES: Array[String] = [
	"FontFile", "FontVariation", "SystemFont", "Texture2D", "ImageTexture", "CompressedTexture2D",
	"ArrayMesh", "Material", "StandardMaterial3D", "ShaderMaterial", "Shader", "Environment",
	"Theme", "AudioStream",
]

## For each reached file, the file that first named it (empty for a starting point).
var reached_from := {}
var _class_paths := {}
var _class_regex := RegEx.new()
var _path_regex := RegEx.new()
var _string_regex := RegEx.new()

func _init() -> void:
	for entry in ProjectSettings.get_global_class_list():
		_class_paths[str(entry["class"])] = str(entry["path"])
	_class_regex.compile("\\b[A-Z][A-Za-z0-9_]*\\b")
	_string_regex.compile("\"(?:[^\"\\\\\\n]|\\\\.)*\"|'(?:[^'\\\\\\n]|\\\\.)*'")
	_path_regex.compile("(?<=[\"'])res://[^\"']+(?=[\"'])")

## The project's autoloads, by path (the leading `*` that marks a singleton is dropped).
static func autoload_paths() -> Array[String]:
	var paths: Array[String] = []
	for property in ProjectSettings.get_property_list():
		var name := str(property["name"])
		if name.begins_with("autoload/"):
			paths.append(str(ProjectSettings.get_setting(name)).trim_prefix("*"))
	return paths

## Every file the server can reach, sorted. Includes the autoloads, because an exported build
## loads them before the main scene whatever it is.
func reachable() -> Array[String]:
	reached_from.clear()
	var queue: Array[String] = []
	for start in ENTRY_POINTS + autoload_paths():
		if FileAccess.file_exists(start) and not reached_from.has(start):
			reached_from[start] = ""
			queue.append(start)
	while not queue.is_empty():
		var path: String = queue.pop_front()
		for next in references(path):
			if not reached_from.has(next) and not NOT_LOADED.has(next):
				reached_from[next] = path
				queue.append(next)
	var result: Array[String] = []
	for path in reached_from.keys():
		result.append(str(path))
	result.sort()
	return result

## The files one file names: its `res://` paths, and the scripts of the global classes a
## script names. Comments are dropped first, so a class only mentioned in a doc comment
## doesn't pull its script in. Binary and art files name nothing.
func references(path: String) -> Array[String]:
	var extension := path.get_extension().to_lower()
	if not extension in ["gd", "tscn", "tres", "cfg", "godot"]:
		return []
	var text := FileAccess.get_file_as_string(path)
	if extension == "gd":
		text = _without_comments(text)
	var found: Array[String] = []
	for match in _path_regex.search_all(text):
		var target := match.get_string()
		if FileAccess.file_exists(target):
			found.append(target)
	if extension == "gd":
		for match in _class_regex.search_all(_string_regex.sub(text, "\"\"", true)):
			var name := match.get_string()
			if _class_paths.has(name) and _class_paths[name] != path:
				found.append(_class_paths[name])
	return found

## How the server reaches a file, from a starting point down to it (after `reachable()`).
func chain(path: String) -> Array[String]:
	var links: Array[String] = []
	var at := path
	while at != "" and links.size() < 64:
		links.push_front(at)
		at = str(reached_from.get(at, ""))
	return links

## Whether a reachable file is art the server should not carry.
static func is_art(path: String) -> bool:
	for folder in ART_FOLDERS:
		if path.begins_with(folder):
			return true
	if path.get_extension().to_lower() in ART_EXTENSIONS:
		return true
	if path.get_extension() in ["tres", "tscn"]:
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var header := file.get_line()
			for type in ART_TYPES:
				if header.contains("type=\"%s\"" % type):
					return true
	return false

## Reachable files that preload, or hold as an ext_resource, a file in NOT_LOADED (after
## `reachable()`), so the exception no longer holds.
func static_loads_of_not_loaded() -> Array[String]:
	var found: Array[String] = []
	for path in reached_from.keys():
		var text := FileAccess.get_file_as_string(str(path))
		for skipped in NOT_LOADED.keys():
			if text.contains("preload(\"%s\")" % skipped) or text.contains("path=\"%s\"" % skipped):
				found.append("%s loads %s" % [path, skipped])
	return found

## The reachable files that are art, for the test and the preset tool to report.
func art_reached() -> Array[String]:
	var art: Array[String] = []
	for path in reachable():
		if is_art(path):
			art.append(path)
	return art

static func _without_comments(source: String) -> String:
	var lines := PackedStringArray()
	for line in source.split("\n"):
		lines.append(_strip_comment(line))
	return "\n".join(lines)

## Drops a line's `#` comment, leaving a `#` inside a string alone.
static func _strip_comment(line: String) -> String:
	var quote := ""
	var i := 0
	while i < line.length():
		var c := line[i]
		if quote != "":
			if c == "\\":
				i += 1
			elif c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return line.substr(0, i)
		i += 1
	return line
