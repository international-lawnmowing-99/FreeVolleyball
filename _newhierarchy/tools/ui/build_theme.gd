extends SceneTree

## Builds the project theme (U1, docs/ui-design.md §11.1) from ThemeTokens with ThemeBuilder
## and saves it as `res://ui/theme/game_theme.tres`, the project's default theme. Run after
## changing a token: godot --headless -s res://_newhierarchy/tools/ui/build_theme.gd

func _initialize() -> void:
	var theme := ThemeBuilder.build()
	var error := ResourceSaver.save(theme, ThemeBuilder.PATH)
	if error != OK:
		push_error("could not save %s: %s" % [ThemeBuilder.PATH, error_string(error)])
	else:
		print("saved %s" % ThemeBuilder.PATH)
	quit(0 if error == OK else 1)
