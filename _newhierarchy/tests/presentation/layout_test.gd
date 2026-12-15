extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U0 (docs/ui-design.md §11.5): the main screens hold at the four window sizes of U0's "done
## when" (1280×800, 1920×1080, 2560×1080, 844×390): every visible control inside its parent,
## no two visible siblings overlapping (LayoutCheck says what counts); the layout classes and
## the UI scale and text size settings.

const LayoutCheck = preload("res://_newhierarchy/tests/framework/LayoutCheck.gd")
const PROBE := "res://_newhierarchy/tests/framework/layout_probe.gd"

func test_layout_classes_from_the_width_in_base_px() -> void:
	check_eq(UiLayout.class_for_width(390), UiLayout.LayoutClass.COMPACT, "phone portrait")
	check_eq(UiLayout.class_for_width(599), UiLayout.LayoutClass.COMPACT, "under 600")
	check_eq(UiLayout.class_for_width(600), UiLayout.LayoutClass.MEDIUM, "600 is Medium")
	check_eq(UiLayout.class_for_width(1099), UiLayout.LayoutClass.MEDIUM, "to 1099")
	check_eq(UiLayout.class_for_width(1100), UiLayout.LayoutClass.EXPANDED, "1100 is Expanded")
	check_eq(UiLayout.class_for_width(1600), UiLayout.LayoutClass.WIDE, "1600 is Wide")
	# No stretch (U0.1): base px are the window's px divided by the UI scale (§4.3's table).
	var cases := [[Vector2i(1920, 1080), 1.0, UiLayout.LayoutClass.WIDE], [Vector2i(1280, 800), 1.0, UiLayout.LayoutClass.EXPANDED],
		[Vector2i(844, 390), 1.0, UiLayout.LayoutClass.MEDIUM], [Vector2i(2560, 1080), 1.0, UiLayout.LayoutClass.WIDE],
		[Vector2i(1920, 1080), 1.25, UiLayout.LayoutClass.EXPANDED], [Vector2i(1920, 1080), 2.0, UiLayout.LayoutClass.MEDIUM]]
	for c in cases:
		check_eq(UiLayout.class_for_width(LayoutCheck.base_size(c[0], c[1]).x), c[2], "%s at %d %%" % [c[0], int(c[1] * 100)])
	check_eq(LayoutCheck.base_size(Vector2i(1920, 1080), 1.5), Vector2(1280, 720), "1080p at 150 % shows 1280×720 base px")
	check_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "disabled", "the project does not stretch")

func test_the_ui_scale_and_text_size_are_kept_and_applied() -> void:
	var path := "user://layout_test_settings.cfg"
	var settings := GameSettings.load_or_default(path)
	check_eq([settings.ui_scale, settings.text_size], [100, 100], "100 % by default (headless reports no display scale)")
	check_eq([GameSettings.default_ui_scale(1.0), GameSettings.default_ui_scale(1.5), GameSettings.default_ui_scale(2.0), GameSettings.default_ui_scale(3.0), GameSettings.default_ui_scale(1.2)],
		[100, 150, 200, 200, 125], "the default follows the display scale, to the nearest step")
	settings.ui_scale = 150
	settings.text_size = 125
	settings.save(path)
	var loaded := GameSettings.load_or_default(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check_eq([loaded.ui_scale, loaded.text_size], [150, 125], "read back")
	var window := Window.new()
	loaded.apply_display(window)
	check_eq(window.content_scale_factor, 1.5, "the UI scale is the window's content scale")
	check_eq(UiLayout.text_scale, 1.25, "the text size is kept")
	check_eq(ThemeTokens.project_theme().default_font_size, 19, "and scales the project theme's type (U1)")
	UiLayout.apply_ui_scale(window, 5.0)
	check_eq(window.content_scale_factor, UiLayout.UI_SCALE_MAX, "clamped")
	window.free()
	UiLayout.apply_text_scale(1.0)
	check_eq(ThemeTokens.project_theme().default_font_size, 15, "back to 100 %")

## The screens, at each size, in a process of its own (layout_probe.gd says why and what).
func test_the_main_screens_hold_at_the_four_sizes() -> void:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", PROBE], output, true)
	var text := "\n".join(output)
	check_eq(code, 0, "probe exit code")
	check(text.contains("LAYOUT_DONE"), "the probe went through every screen")
	check(text.contains("SIGNAL_OK"), "the layout class signal fires once per class crossed")
	check(text.count("\nLAYOUT ") >= 56, "and checked them at each size (%d checks)" % text.count("\nLAYOUT "))
	check_false(text.contains("SCRIPT ERROR"), "no script errors")
	for line in text.split("\n"):
		if line.begins_with("PROBLEM"):
			fail(line)
