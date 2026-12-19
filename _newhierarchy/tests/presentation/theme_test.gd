extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U1 (docs/ui-design.md §7, §10, §11.1, §11.5): the tokens' contrast pairs pass §10.1
## (computed), the saved project theme is the one ThemeBuilder makes from the tokens, the text
## size rescales the type roles, the icons load, Fmt formats, and the source strings table is
## in step with the tr() calls.

const Strings = preload("res://_newhierarchy/tools/ui/strings.gd")

func test_token_contrast_pairs_meet_section_10_1() -> void:
	for theme_name in ThemeTokens.THEMES:
		for pair in ThemeTokens.CONTRAST_PAIRS:
			var ratio := ThemeTokens.contrast_ratio(ThemeTokens.color(pair[0], theme_name), ThemeTokens.color(pair[1], theme_name))
			check(ratio >= float(pair[2]), "%s: %s on %s is %.2f:1, needs %.1f:1" % [theme_name, pair[0], pair[1], ratio, pair[2]])
	check_eq(snappedf(ThemeTokens.contrast_ratio(Color.WHITE, Color.BLACK), 0.01), 21.0, "white on black is 21:1")
	# The live panels' name cards: their text on their state colours (ThemeBuilder).
	var theme := ThemeBuilder.build()
	for card in [&"ButtonCard", &"ButtonCardChosen", &"ButtonCardOut"]:
		var box := theme.get_stylebox(&"normal", card) as StyleBoxFlat
		var ratio := ThemeTokens.contrast_ratio(theme.get_color(&"font_color", card), box.bg_color)
		check(ratio >= 4.5, "%s text is %.2f:1" % [card, ratio])

func test_every_theme_has_every_token() -> void:
	var keys: Array = ThemeTokens.THEMES[&"dark"].keys()
	for theme_name in ThemeTokens.THEMES:
		check_eq(ThemeTokens.THEMES[theme_name].keys(), keys, "%s has the dark theme's tokens" % theme_name)

func test_the_project_theme_is_the_generated_one() -> void:
	check_eq(ProjectSettings.get_setting("gui/theme/custom"), ThemeBuilder.PATH, "the project's default theme")
	var saved: Theme = load(ThemeBuilder.PATH)
	var built := ThemeBuilder.build()
	check_not_null(saved, "the saved theme loads")
	if saved == null:
		return
	var out_of_step := []
	for type in built.get_type_list():
		if saved.get_type_variation_base(type) != built.get_type_variation_base(type):
			out_of_step.append("%s's base" % type)
		for item in built.get_color_list(type):
			if not saved.get_color(item, type).is_equal_approx(built.get_color(item, type)):
				out_of_step.append("%s/%s" % [type, item])
		for item in built.get_constant_list(type):
			if saved.get_constant(item, type) != built.get_constant(item, type):
				out_of_step.append("%s/%s" % [type, item])
		for item in built.get_font_size_list(type):
			if saved.get_font_size(item, type) != built.get_font_size(item, type):
				out_of_step.append("%s/%s" % [type, item])
		for item in built.get_stylebox_list(type):
			var a := saved.get_stylebox(item, type)
			var b := built.get_stylebox(item, type)
			if a.get_class() != b.get_class() or (b is StyleBoxFlat and not (a as StyleBoxFlat).bg_color.is_equal_approx((b as StyleBoxFlat).bg_color)):
				out_of_step.append("%s/%s" % [type, item])
	check_eq(saved.get_type_list().size(), built.get_type_list().size(), "the same types")
	check(out_of_step.is_empty(), "res://ui/theme/game_theme.tres is out of step with ThemeTokens (run tools/ui/build_theme.gd): %s" % [out_of_step.slice(0, 8)])
	for variation in [&"ButtonPrimary", &"ButtonQuiet", &"ButtonDanger", &"LabelCaption", &"LabelHeading", &"LabelTitle",
			&"LabelNumeric", &"PanelCard", &"PanelSheet", &"TableHeader"]:
		check(built.is_type_variation(variation, built.get_type_variation_base(variation)) and built.get_type_variation_base(variation) != &"",
			"§11.1's %s is a type variation" % variation)
	var numeric := built.get_font(&"font", &"LabelNumeric") as FontVariation
	check(numeric != null and numeric.opentype_features.has(TextServerManager.get_primary_interface().name_to_tag("tnum")), "numbers use tabular figures")
	check(ResourceLoader.exists(ThemeTokens.FONT_REGULAR) and ResourceLoader.exists(ThemeTokens.FONT_DISPLAY)
		and ResourceLoader.exists(ThemeTokens.FONT_DISPLAY_ITALIC), "Inter and Saira (and its italic) are in ui/fonts")
	check(FileAccess.file_exists("res://ui/fonts/Saira-OFL.txt"), "with Saira's licence beside it")

## U10 (§7.3): the display roles are Saira at width 75 with the role's weight, Display XL from
## the italic file, the Section label spaced +12 %, each trimmed to its line; labels in a
## display role are in capitals (from the label, not the string), and nothing else is.
func test_the_display_roles_are_saira_in_capitals() -> void:
	var theme := ThemeBuilder.build()
	var tags := TextServerManager.get_primary_interface()
	var weights := {&"LabelDisplayXL": 800, &"LabelDisplay": 700, &"LabelTitle": 700, &"LabelSection": 600}
	for variation in weights:
		var font := theme.get_font(&"font", variation) as FontVariation
		check(font != null and font.base_font != null, "%s has a font" % variation)
		if font == null:
			continue
		check_eq(font.variation_opentype.get(tags.name_to_tag("wdth")), ThemeTokens.DISPLAY_WIDTH, "%s is Saira Condensed (width 75)" % variation)
		check_eq(font.variation_opentype.get(tags.name_to_tag("wght")), float(weights[variation]), "%s's weight" % variation)
		check_eq(font.base_font.resource_path, ThemeTokens.FONT_DISPLAY_ITALIC if variation == &"LabelDisplayXL" else ThemeTokens.FONT_DISPLAY,
			"italic only in Display XL (%s)" % variation)
	check_eq((theme.get_font(&"font", &"LabelSection") as FontVariation).spacing_glyph, 2, "the Section label is spaced +12 % (2 px at 16)")
	check_eq([theme.get_font_size(&"font_size", &"LabelDisplayXL"), theme.get_font_size(&"font_size", &"LabelDisplay"),
		theme.get_font_size(&"font_size", &"LabelSection")], [48, 40, 16], "§7.3's display sizes")
	# A 40 px Display label is trimmed to its 44 px line around the capitals.
	var trim := ThemeTokens.display_trim(40, 44)
	check(trim.x < 0 and trim.y < 0 and absi(trim.x - trim.y) <= 1, "the line box is trimmed evenly around the capitals (%s)" % trim)
	for role in ThemeTokens.DISPLAY_ROLES:
		var made := UiKit.label("Needs you", role)
		check(made.uppercase and made.text == "Needs you", "%s is in capitals from the label, the string unchanged" % role)
		made.free()
	for role in [&"body", &"heading", &"label", &"caption", &"numeric"]:
		var made := UiKit.label("Needs you", role)
		check_false(made.uppercase, "%s is not in capitals" % role)
		made.free()
	var big := UiKit.display_label("Volleyball", &"display_xl", 124, 112)
	check_eq(big.get_theme_font_size(&"font_size"), 124, "Display XL at the wordmark's size")
	big.free()

## U10 (§7.2, §12): club colours keep text legible at both ends of their gradient and the
## glow visible on the window surface, for the fallback clubs and for a pale and a dark club.
func test_club_colours_pass_contrast_with_a_pale_and_a_dark_club() -> void:
	var text := ThemeTokens.color(&"text.primary")
	var clubs := {"fallback": UiKit.club_colours(), "rival": UiKit.club_colours(null, true),
		"pale": UiKit.club_colours_from(Color("#F4E04D"), Color("#FFFFFF")), "dark": UiKit.club_colours_from(Color("#14213D"), Color("#000000"))}
	for name in clubs:
		var club: Dictionary = clubs[name]
		for key in ["primary", "secondary", "deep", "mid", "glow", "on_glow"]:
			check(club.has(key), "%s has %s" % [name, key])
		for end in ["deep", "mid"]:
			var ratio := ThemeTokens.contrast_ratio(text, club[end])
			check(ratio >= 4.5, "%s: text on its gradient's %s end is %.2f:1" % [name, end, ratio])
		var glow := ThemeTokens.contrast_ratio(club["glow"], ThemeTokens.color(&"surface.0"))
		check(glow >= 3.0, "%s: its glow on surface.0 is %.2f:1" % [name, glow])
		var tag := ThemeTokens.contrast_ratio(club["on_glow"], club["glow"])
		check(tag >= 4.5, "%s: the You tag's text is %.2f:1" % [name, tag])
	check(UiKit.club_colours()["primary"] != UiKit.club_colours(null, true)["primary"], "the two sides of a poster differ until U7")

func test_the_text_size_rescales_the_type_roles() -> void:
	var theme := ThemeBuilder.build()
	check_eq([theme.default_font_size, theme.get_font_size(&"font_size", &"LabelTitle"), theme.get_font_size(&"font_size", &"LabelCaption")],
		[15, 28, 12], "§7.3's sizes at 100 % (U10: the Title role is Saira at 28)")
	ThemeTokens.apply_text_scale(theme, 1.5)
	check_eq([theme.default_font_size, theme.get_font_size(&"font_size", &"LabelTitle"), theme.get_font_size(&"font_size", &"Button")],
		[23, 42, 23], "150 %")
	ThemeTokens.apply_text_scale(theme, 0.9)
	check_eq(theme.get_font_size(&"font_size", &"LabelCaption"), ThemeTokens.MIN_TEXT_SIZE, "never under the minimum")

func test_icons_load_and_badges_have_tones() -> void:
	for name in Icons.FILES:
		check(Icons.icon(name) != null, "icon %s loads" % name)
	for status in Icons.STATUS_TONES:
		check(Icons.FILES.has(status), "status %s has an icon" % status)
		check(ThemeTokens.THEMES[&"dark"].has(Icons.STATUS_TONES[status]), "status %s's tone is a token" % status)

func test_fmt() -> void:
	check_eq([Fmt.money(1234567.0), Fmt.money(450000.0), Fmt.money(-800.0), Fmt.money(1234567.0, false)],
		["$1.2m", "$450k", "-$800", "$1,234,567"], "money")
	check_eq([Fmt.number(0), Fmt.number(999), Fmt.number(1000), Fmt.number(-1234567)], ["0", "999", "1,000", "-1,234,567"], "numbers")
	check_eq([Fmt.percent(0.456), Fmt.percent(1.0), Fmt.percent(0.4567, 1)], ["46%", "100%", "45.7%"], "percentages")
	check_eq([Fmt.ordinal(1), Fmt.ordinal(2), Fmt.ordinal(3), Fmt.ordinal(11), Fmt.ordinal(22), Fmt.ordinal(113)],
		["1st", "2nd", "3rd", "11th", "22nd", "113th"], "ordinals")
	var day := GameDate.from_ymd(2026, 10, 25)
	check_eq([Fmt.date_long(day), Fmt.date_short(day), Fmt.date_short(day, true)],
		["Sunday 25 October 2026", "Sun 25 Oct", "25 Oct 2026"], "dates")
	check_eq(Fmt.height(1.98), "198 cm", "heights in cm")
	Fmt.imperial = true
	check_eq([Fmt.height(1.98), Fmt.height(1.83)], ["6 ft 6 in", "6 ft 0 in"], "and in feet and inches")
	Fmt.imperial = false
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("de")
	check_eq([Fmt.number(1234567), Fmt.money(1260000.0), Fmt.percent(0.5)], ["1.234.567", "$1,3m", "50 %"], "German separators")
	TranslationServer.set_locale(locale)

func test_the_strings_table_is_in_step_with_tr_calls() -> void:
	var expected := Strings.csv_text(Strings.source_strings())
	check_eq(FileAccess.get_file_as_string(Strings.CSV_PATH), expected, "translations/strings.csv is out of step (run tools/ui/strings.gd)")
	check(Strings.source_strings().size() >= 100, "the main screens' strings go through tr() (%d)" % Strings.source_strings().size())
	var english: Translation = load(Strings.translation_path("en"))
	check(english != null and english.get_message_count() == Strings.source_strings().size(), "strings.en.tres holds every string")
	check(ProjectSettings.get_setting("internationalization/locale/translations").has(Strings.translation_path("en")), "and is the project's translation")
