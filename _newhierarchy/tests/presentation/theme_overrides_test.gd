extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U1 (docs/ui-design.md §11.1, §11.5): no per-node theme overrides outside presentation/ui/.
## Screens style themselves with the project theme's type variations; only components in
## presentation/ui/ set overrides, from tokens. The overrides left are frozen here, per file,
## so a new one fails, and a file that loses some must lower its count (the list only shrinks).
## U1 moved the screens over: 124 calls outside presentation/ui/ before, 8 after (the debug
## harness and the replay tool), plus the debug scenes' 39 in .tscn files. U2: 45 (the
## replay tool's and the harness's margins became MarginPanel).

const ROOT := "res://_newhierarchy"
const EXEMPT := ["res://_newhierarchy/tests", "res://_newhierarchy/presentation/ui"]

## File -> overrides allowed (add_theme_*_override calls in .gd, theme_override_* in .tscn).
const ALLOWLIST := {
	"res://_newhierarchy/presentation/debug/CourtLineupView.gd": 4,
	"res://_newhierarchy/presentation/debug/CourtLineupView.tscn": 34,
	"res://_newhierarchy/presentation/debug/SimulationScene.tscn": 5,
	"res://_newhierarchy/presentation/debug/simulation_scene.gd": 2,
}

func test_no_new_theme_overrides_outside_the_ui_folder() -> void:
	var counts := override_counts()
	for path in counts:
		var allowed := int(ALLOWLIST.get(path, 0))
		if counts[path] > allowed:
			fail("%s has %d theme overrides (allowed %d): use a theme type variation, or a component in presentation/ui/" % [path, counts[path], allowed])
		elif counts[path] < allowed:
			fail("%s now has %d theme overrides: lower its ALLOWLIST entry from %d" % [path, counts[path], allowed])
	for path in ALLOWLIST:
		if not counts.has(path):
			fail("%s has no theme overrides left: remove it from ALLOWLIST" % path)
	var total := 0
	for path in counts:
		total += counts[path]
	check_eq(total, 45, "the frozen total")

## File -> overrides it sets.
static func override_counts() -> Dictionary:
	var counts := {}
	var call := RegEx.create_from_string("add_theme_[a-z_]+_override\\(")
	var property := RegEx.create_from_string("(?m)^theme_override_")
	for path in _files(ROOT):
		var text := FileAccess.get_file_as_string(path)
		var n := 0
		if path.ends_with(".gd"):
			for line in text.split("\n"):
				if not line.strip_edges().begins_with("#") and call.search(line) != null:
					n += 1
		else:
			n = property.search_all(text).size()
		if n > 0:
			counts[path] = n
	return counts

static func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if dir in EXEMPT:
		return out
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(sub)))
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd") or name.ends_with(".tscn"):
			out.append(dir.path_join(name))
	return out
