extends SceneTree

## Rewrites the generated section of docs/code-map.md (every script with its class_name and first
## doc sentence). With --check, writes nothing: prints what is stale and exits 1 if anything is.
##
##   godot --headless -s res://_newhierarchy/tools/docs/code_map.gd
##   godot --headless -s res://_newhierarchy/tools/docs/code_map.gd -- --check

const Generator := preload("res://_newhierarchy/tools/docs/CodeMapGenerator.gd")


func _initialize() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var f := FileAccess.open(Generator.MAP_PATH, FileAccess.READ)
	if f == null:
		printerr("can't read docs/code-map.md")
		quit(1)
		return
	var text := f.get_as_text()
	f.close()
	var fresh := Generator.updated(text)
	if fresh == "":
		printerr("docs/code-map.md: generated-section markers not found")
		quit(1)
		return
	if fresh == text:
		print("docs/code-map.md is up to date")
		quit(0)
		return
	if check:
		print("docs/code-map.md is stale; run: " + Generator.COMMAND)
		for line in Generator.stale_lines(text):
			print("  " + line)
		quit(1)
		return
	var w := FileAccess.open(Generator.MAP_PATH, FileAccess.WRITE)
	w.store_string(fresh)
	w.close()
	print("docs/code-map.md updated (%d lines)" % fresh.split("\n").size())
	quit(0)
