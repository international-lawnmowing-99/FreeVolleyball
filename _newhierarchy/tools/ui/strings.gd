extends SceneTree

## Writes the source strings table (U1, docs/ui-design.md §10.2): every `tr("...")` literal in
## presentation code, as `translations/strings.csv` (columns `keys`, `en`; for now the key is
## the Australian English source text), and one Translation resource per column
## (`strings.<locale>.translation`, listed in project.godot), built here rather than by Godot's CSV
## importer so a headless checkout needs no import step.
## U9 adds the pseudo-locale (accented, 35 % longer: a generated column) and keys for long text.
## Run after adding tr() strings: godot --headless -s res://_newhierarchy/tools/ui/strings.gd
## (the quick tests fail while the table is out of step).

const CSV_PATH := "res://translations/strings.csv"
const SOURCE_DIR := "res://_newhierarchy/presentation"

func _initialize() -> void:
	var file := FileAccess.open(CSV_PATH, FileAccess.WRITE)
	file.store_string(csv_text(source_strings()))
	file.close()
	for translation in translations(CSV_PATH):
		ResourceSaver.save(translation, translation_path(translation.locale))
	print("wrote %s (%d strings)" % [CSV_PATH, source_strings().size()])
	quit()

## Every tr("...") literal under presentation/, sorted, once each.
static func source_strings() -> PackedStringArray:
	var found := {}
	var regex := RegEx.create_from_string("\\btr(?:_n)?\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	for path in _scripts(SOURCE_DIR):
		for m in regex.search_all(FileAccess.get_file_as_string(path)):
			found[m.get_string(1).c_unescape()] = true
	var keys := PackedStringArray(found.keys())
	keys.sort()
	return keys

static func translation_path(locale: String) -> String:
	# Binary (.translation, as Godot's CSV importer makes): the project's translations load
	# before the text resource loader is registered.
	return CSV_PATH.get_basename() + ".%s.translation" % locale

## One Translation per locale column of the CSV at `path`.
static func translations(path: String) -> Array[Translation]:
	var out: Array[Translation] = []
	var file := FileAccess.open(path, FileAccess.READ)
	var header := file.get_csv_line()
	for column in range(1, header.size()):
		var translation := Translation.new()
		translation.locale = header[column]
		out.append(translation)
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() < header.size() or row[0] == "":
			continue
		for column in range(1, header.size()):
			out[column - 1].add_message(row[0], row[column])
	return out

static func csv_text(keys: PackedStringArray) -> String:
	var lines := PackedStringArray(["keys,en"])
	for key in keys:
		var quoted := "\"%s\"" % key.replace("\"", "\"\"")
		lines.append("%s,%s" % [quoted, quoted])
	return "\n".join(lines) + "\n"

static func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	return out
