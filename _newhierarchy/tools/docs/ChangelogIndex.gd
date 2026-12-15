extends RefCounted

## Checks CHANGELOG.md (the index) against the entries in docs/changelog/: every phase entry has
## exactly one summary row under its phase's heading, each row links to its entry's anchor, and
## each phase file holds only its phase's IDs. Used by tools/docs/changelog_index.gd and
## tests/docs/changelog_index_test.gd.

const INDEX_PATH := "res://CHANGELOG.md"
const ENTRIES_DIR := "res://docs/changelog"
const COMMAND := "godot --headless -s res://_newhierarchy/tools/docs/changelog_index.gd"
## The ID letter is the phase (ROADMAP.md "IDs"); V (animation) belongs to Phase 2, U (UI) to Phase 8.
const PHASE_OF_LETTER := {"F": 0, "M": 1, "R": 2, "V": 2, "W": 3, "C": 4, "A": 5, "E": 6,
	"G": 7, "P": 8, "U": 8, "N": 9}


## The anchor of an ID: lower case, dots as dashes (M11b.1 -> m11b-1).
static func anchor(id: String) -> String:
	return id.to_lower().replace(".", "-")


static func phase_of(id: String) -> int:
	return int(PHASE_OF_LETTER.get(id.substr(0, 1), -1))


## Every entry: {id: {"file": "phase-1-match-engine.md", "phase": 1 or -1, "anchored": bool}},
## plus problems found in the entry files (wrong phase, duplicate, missing anchor).
static func read_entries(problems: Array[String]) -> Dictionary:
	var entries := {}
	var files := Array(DirAccess.get_files_at(ENTRIES_DIR))
	files.sort()
	var heading := RegEx.create_from_string("^### (\\S+) · ")
	var file_phase := RegEx.create_from_string("^phase-(\\d+)-.*\\.md$")
	for file: String in files:
		if not file.ends_with(".md"):
			continue
		var m := file_phase.search(file)
		var phase := int(m.get_string(1)) if m != null else -1
		var lines := _read(ENTRIES_DIR + "/" + file).split("\n")
		for i in lines.size():
			var h := heading.search(lines[i])
			if h == null:
				continue
			var id := h.get_string(1)
			if entries.has(id):
				problems.append("%s: entry %s is also in %s" % [file, id, entries[id].file])
				continue
			var anchored := i > 0 and lines[i - 1].strip_edges() == '<a id="%s"></a>' % anchor(id)
			if not anchored:
				problems.append("%s: entry %s has no <a id=\"%s\"></a> line above its heading" % [file, id, anchor(id)])
			if phase >= 0 and phase_of(id) != phase:
				problems.append("%s: entry %s belongs to phase %d" % [file, id, phase_of(id)])
			entries[id] = {"file": file, "phase": phase, "anchored": anchored}
	return entries


## Problems with the index, or none. With `fixed` given (an empty Array), also puts the index's
## text with every row's link rewritten into fixed[0].
static func check(fixed: Array = []) -> Array[String]:
	var problems: Array[String] = []
	var entries := read_entries(problems)
	var lines := _read(INDEX_PATH).split("\n")
	var row := RegEx.create_from_string("^\\| (\\[([^\\]]+)\\]\\(([^)]*)\\)|([^ |]+)) \\|(.*)$")
	var phase_heading := RegEx.create_from_string("^### Phase (\\d+)")
	var in_summary := false
	var phase := -1
	var last_phase := -1
	var rows := {}
	for i in lines.size():
		var line := lines[i]
		if line.begins_with("## "):
			in_summary = line == "## Summary"
			continue
		if not in_summary:
			continue
		var ph := phase_heading.search(line)
		if ph != null:
			phase = int(ph.get_string(1))
			if phase <= last_phase:
				problems.append("CHANGELOG.md line %d: Phase %d heading out of order or repeated" % [i + 1, phase])
			last_phase = phase
			continue
		var m := row.search(line)
		if m == null:
			continue
		var id := m.get_string(2) if m.get_string(2) != "" else m.get_string(4)
		if id == "ID" or id == "-":
			continue
		var where := "CHANGELOG.md line %d (%s)" % [i + 1, id]
		if rows.has(id):
			problems.append("%s: a second summary row" % where)
		rows[id] = true
		if phase_of(id) != phase:
			problems.append("%s: row is under Phase %d, belongs to Phase %d" % [where, phase, phase_of(id)])
		if not entries.has(id):
			problems.append("%s: no entry in docs/changelog/" % where)
			continue
		var want := "docs/changelog/%s#%s" % [entries[id].file, anchor(id)]
		if m.get_string(3) != want:
			problems.append("%s: link is '%s', should be '%s'" % [where, m.get_string(3), want])
			lines[i] = "| [%s](%s) |%s" % [id, want, m.get_string(5)]
	for id: String in entries:
		if entries[id].phase >= 0 and not rows.has(id):
			problems.append("%s: entry %s has no summary row in CHANGELOG.md (write one by hand)" % [entries[id].file, id])
	if fixed is Array:
		fixed.append("\n".join(lines))
	return problems


static func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return "" if f == null else f.get_as_text()
