extends RefCounted

## Builds the generated section of docs/code-map.md: every directory of scripts with one line per
## `.gd` file (its class_name and the first sentence of its top `##` doc comment). Used by
## tools/docs/code_map.gd and tests/docs/code_map_test.gd.

const MAP_PATH := "res://docs/code-map.md"
const START_MARKER := "<!-- generated: code map (godot --headless -s res://_newhierarchy/tools/docs/code_map.gd) -->"
const END_MARKER := "<!-- end generated -->"
const COMMAND := "godot --headless -s res://_newhierarchy/tools/docs/code_map.gd"
## Roots walked file by file.
const ROOTS := ["_newhierarchy"]
## Legacy roots: one line per directory (its class names), not per file.
const LEGACY_ROOTS := ["Scripts", "Scenes"]
const MAX_LINE := 100


## The generated section, markers included.
static func generate() -> String:
	var lines: Array[String] = [START_MARKER, ""]
	for root: String in ROOTS:
		for dir: String in _dirs("res://" + root):
			var files := _scripts(dir)
			if files.is_empty():
				continue
			lines.append("### `%s/`" % dir.trim_prefix("res://"))
			for file: String in files:
				lines.append(_file_line(dir, file))
			lines.append("")
	lines.append("### Legacy (don't add sim logic; one line per directory: its class names)")
	for root: String in LEGACY_ROOTS:
		for dir: String in _dirs("res://" + root):
			var files := _scripts(dir)
			if files.is_empty():
				continue
			var names: Array[String] = []
			for file: String in files:
				var cls := _class_name(_read(dir + "/" + file))
				if cls != "":
					names.append(cls)
			var line := "- `%s/` · %d scripts" % [dir.trim_prefix("res://"), files.size()]
			if not names.is_empty():
				line += ": " + ", ".join(names)
			lines.append(_trim(line))
	lines.append("")
	lines.append(END_MARKER)
	return "\n".join(lines)


## The map file's text with its generated section replaced. Empty if the markers are missing.
static func updated(text: String) -> String:
	var start := text.find(START_MARKER)
	var end := text.find(END_MARKER)
	if start < 0 or end < start:
		return ""
	return text.substr(0, start) + generate() + text.substr(end + END_MARKER.length())


## Lines that differ between the current generated section and a fresh one (at most `limit`).
static func stale_lines(text: String, limit := 20) -> Array[String]:
	var fresh := updated(text)
	if fresh == "":
		return ["docs/code-map.md has no generated-section markers"] as Array[String]
	var old_set := {}
	for line in text.split("\n"):
		old_set[line] = true
	var new_set := {}
	for line in fresh.split("\n"):
		new_set[line] = true
	var out: Array[String] = []
	for line in fresh.split("\n"):
		if not old_set.has(line) and out.size() < limit:
			out.append("+ " + line)
	for line in text.split("\n"):
		if not new_set.has(line) and out.size() < limit:
			out.append("- " + line)
	if out.is_empty() and fresh != text:
		out.append("(order or blank lines differ)")
	return out


static func _dirs(root: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(root)
	if d == null or FileAccess.file_exists(root + "/.gdignore"):
		return out
	out.append(root)
	var subs := Array(d.get_directories())
	subs.sort()
	for sub: String in subs:
		if not sub.begins_with("."):
			out.append_array(_dirs(root + "/" + sub))
	return out


static func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			out.append(file)
	out.sort()
	return out


static func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return "" if f == null else f.get_as_text()


static func _class_name(text: String) -> String:
	for line in text.split("\n"):
		if line.begins_with("class_name "):
			return line.trim_prefix("class_name ").split(" ")[0].strip_edges()
	return ""


## The top doc comment's first paragraph, cut to its first sentence.
static func _doc(text: String) -> String:
	var parts: Array[String] = []
	var started := false
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("##"):
			var body := line.trim_prefix("##").strip_edges()
			if body == "":
				if started:
					break
				continue
			started = true
			parts.append(body)
		elif started:
			# a paragraph run straight into a declaration documents that member, not the file
			if line != "" and not line.begins_with("extends") and not line.begins_with("class_name"):
				parts.clear()
			break
		elif not (line == "" or line.begins_with("extends") or line.begins_with("class_name")
				or line.begins_with("@") or line.begins_with("#")):
			break
	var doc := " ".join(parts)
	var stop := doc.find(". ")
	if stop >= 0:
		doc = doc.substr(0, stop + 1)
	return doc


static func _file_line(dir: String, file: String) -> String:
	var text := _read(dir + "/" + file)
	var stem := file.trim_suffix(".gd")
	var cls := _class_name(text)
	var line := "- `%s`" % stem
	if cls != "" and cls != stem:
		line += " (%s)" % cls
	var doc := _doc(text)
	if doc != "":
		line += ": " + doc
	return _trim(line)


static func _trim(line: String) -> String:
	if line.length() <= MAX_LINE:
		return line
	var cut := line.substr(0, MAX_LINE - 1)
	# don't leave an odd backtick open
	if cut.count("`") % 2 == 1:
		cut = cut.substr(0, cut.rfind("`"))
	return cut.strip_edges() + "…"
