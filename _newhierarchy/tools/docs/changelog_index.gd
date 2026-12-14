extends SceneTree

## Checks CHANGELOG.md's summary rows against the entries in docs/changelog/ and exits 1 if they
## are out of step. With --fix, rewrites each row's link to its entry; it never writes a missing
## row or entry (those are reported, to be written by hand).
##
##   godot --headless -s res://_newhierarchy/tools/docs/changelog_index.gd
##   godot --headless -s res://_newhierarchy/tools/docs/changelog_index.gd -- --fix

const Index := preload("res://_newhierarchy/tools/docs/ChangelogIndex.gd")


func _initialize() -> void:
	var fix := "--fix" in OS.get_cmdline_user_args()
	var fixed := []
	var problems := Index.check(fixed)
	if fix:
		var before := FileAccess.get_file_as_string(Index.INDEX_PATH)
		if fixed[0] != before:
			var w := FileAccess.open(Index.INDEX_PATH, FileAccess.WRITE)
			w.store_string(fixed[0])
			w.close()
			print("CHANGELOG.md: row links rewritten")
		problems = Index.check()
	for p in problems:
		print(p)
	if problems.is_empty():
		print("CHANGELOG.md index matches docs/changelog/")
	quit(1 if not problems.is_empty() else 0)
