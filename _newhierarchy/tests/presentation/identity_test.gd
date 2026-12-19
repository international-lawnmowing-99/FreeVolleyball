extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U10 (docs/ui-design.md §6.1, §6.3, §7.4, §7.9, §7.11, §11.1): the identity layer's parts.
## The slant comes from the theme (the primary button, tags), the mesh and light from one
## shader, the wordmark from the font; the poster, the club band and the title's tiles show
## what they are given; the motion's office parts have reduced-motion versions.

func test_the_slant_and_the_shapes_come_from_the_theme() -> void:
	var theme := ThemeBuilder.build()
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		var box := theme.get_stylebox(state, &"ButtonPrimary") as StyleBoxFlat
		check(box != null and is_equal_approx(box.skew.x, ThemeTokens.SLANT) and box.corner_radius_top_left == 0,
			"the primary button is cut on the slant, square (%s)" % state)
	check(is_equal_approx(rad_to_deg(atan(ThemeTokens.SLANT)), ThemeTokens.SLANT_DEGREES) or absf(rad_to_deg(atan(ThemeTokens.SLANT)) - ThemeTokens.SLANT_DEGREES) < 0.1,
		"the slant is about 15°")
	var tile := theme.get_stylebox(&"normal", &"ButtonTile") as StyleBoxFlat
	check(tile.corner_radius_top_right == ThemeTokens.CUT_CORNER and tile.corner_detail == 1 and tile.corner_radius_top_left == 0,
		"a mode tile has one corner cut")
	for bar in [&"PanelSunken", &"PanelSunkenTop"]:
		check_eq((theme.get_stylebox(&"panel", bar) as StyleBoxFlat).bg_color, ThemeTokens.color(&"surface.sunken"), "%s is sunken" % bar)
	var tag := UiKit.tag("Today", Color.WHITE, Color.BLACK)
	var box := tag.get_theme_stylebox(&"panel") as StyleBoxFlat
	check(box != null and is_equal_approx(box.skew.x, ThemeTokens.SLANT), "a tag is cut on the slant")
	check((tag.get_child(0) as Label).uppercase, "in the Section label role")
	tag.free()
	var shadowed := UiKit.identity_shadow(StyleBoxFlat.new())
	check(shadowed.shadow_size == ThemeTokens.SHADOW_SIZE and shadowed.shadow_offset.y == ThemeTokens.SHADOW_OFFSET
		and is_equal_approx(shadowed.shadow_color.a, ThemeTokens.SHADOW_ALPHA), "one large soft shadow")

func test_backdrops_carry_the_mesh_and_gradients() -> void:
	var colours := UiKit.club_colours()
	var texture := UiKit.club_gradient(colours)
	check_eq(texture.gradient.colors[0], colours["deep"], "a club gradient starts at club.deep")
	check_eq(texture.gradient.colors[texture.gradient.colors.size() - 1], colours["mid"], "and ends at its mid colour")
	var back := UiKit.backdrop(texture, UiKit.rounded_box(), {"opacity": 0.07}, true)
	var mesh := back.get_meta(&"mesh") as IdentityLayer
	check(mesh != null and (mesh.material as ShaderMaterial).shader.resource_path == "res://ui/shaders/identity.gdshader",
		"the mesh is the identity shader")
	check(is_equal_approx(float(mesh.parameter(&"opacity")), 0.07) and is_equal_approx(float(mesh.parameter(&"pitch")), ThemeTokens.MESH_PITCH),
		"its opacity and pitch are parameters")
	check_eq(back.get_child_count(), 2, "a shadow and the masked fill")
	check_eq((back.get_child(1) as CanvasItem).clip_children, CanvasItem.CLIP_CHILDREN_ONLY, "the fill is masked to the shape")
	back.free()

func test_the_wordmark_is_set_in_the_font() -> void:
	var full := Wordmark.make()
	check(full.small_word.text == "Free" and full.big_word.text == "Volleyball" and full.big_word.uppercase, "Free over Volleyball, in capitals")
	check_eq(full.big_word.get_theme_font_size(&"font_size"), Wordmark.FULL_SIZE, "Volleyball in Display XL at 124")
	check_eq((full.slash.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color, ThemeTokens.color(&"accent"), "the slash is amber")
	check_eq(full.accessibility_name, "FreeVolleyball", "read as the game's name")
	var mark := Wordmark.make(1.0, true)
	check(mark.small_word == null and mark.big_word.text == "FV", "the rail's mark: the slash and FV")
	full.free()
	mark.free()

func test_the_poster_shows_both_clubs_or_why_not() -> void:
	var poster := MatchPoster.new()
	var ours := {"name": "Valdora Volley", "colours": UiKit.club_colours(), "line": "3rd · 18 pts", "form": ["W", "W", "L"]}
	var theirs := {"name": "Castelmare VC", "colours": UiKit.club_colours(null, true), "line": "2nd · 20 pts", "form": ["W"]}
	poster.show_match(ours, theirs, "Lega Nazionale · Away", true)
	check(poster.name_labels[0].text == "Valdora Volley" and poster.name_labels[1].text == "Castelmare VC", "both names")
	check(poster.name_labels[0].uppercase and poster.versus.visible and poster.tag.visible, "in capitals, VS between them, the Today tag")
	check_eq(poster.pips[0].get_child_count(), 3, "the form as pips")
	check(poster.crests[1].colours["primary"] == theirs["colours"]["primary"], "each crest in its club's colours")
	poster.show_match(ours, {}, "", false, "Your club rests in the next league round.")
	check(poster.message.visible and not poster.versus.visible and not poster.tag.visible, "no opponent: the reason in its place")
	poster.free()

func test_the_title_tiles() -> void:
	var colours := UiKit.club_colours()
	var hero := HeroTile.make(colours, "Valdora Volley", "Continue", "Valdora Volley · Sat 24 Oct", "Match day: away at Castelmare VC", "2 h ago")
	check(hero.headline.uppercase and hero.headline.text == "Continue" and hero.line_two.visible and hero.crest.visible, "the hero tile")
	check_eq(hero.theme_type_variation, &"ButtonHero", "drawn by its backdrop, with the focus ring")
	var tile := ModeTile.make(&"match", "One-off match", "Two teams, one match", colours["glow"])
	check(tile.name_label.text == "One-off match" and tile.theme_type_variation == &"ButtonTile", "a mode tile")
	hero.free()
	tile.free()
	var title := TitleScreen.new()
	title.build([])
	check(title.hero.headline.text == "New career", "first launch: New career is the hero")
	check_eq(title.tiles.size(), 3, "and the other three modes are tiles")
	check(title.quiet[0].disabled and UiButton.disabled_reason(title.quiet[0]) != "", "Load career says why it can't")
	title.free()
	title = TitleScreen.new()
	title.build([{"name": "Valdora", "club_name": "Valdora Volley", "day": GameDate.from_ymd(2026, 10, 24), "season": 2026,
		"next": "Match day: away at Castelmare VC", "modified": int(Time.get_unix_time_from_system()) - 7300}])
	check(title.hero.headline.text == "Continue" and title.hero.line_one.text.contains("Valdora Volley"), "with a save: Continue")
	check_eq(title.hero.since.text, "2 h ago", "and how long ago")
	check_eq(title.tiles.size(), 4, "New career joins the tiles")
	check(title.light.ambient, "the art's light drifts")
	title.free()

func test_motion_has_reduced_versions() -> void:
	var was := UiKit.reduced_motion
	UiKit.reduced_motion = true
	var layer := IdentityLayer.new()
	layer.ambient = true
	check_false(layer.moving(), "no ambient motion under reduced motion")
	layer.free()
	UiKit.reduced_motion = was
	# Outside the tree (and under reduced motion) entrances show at once and the wipe finishes.
	var card := PanelContainer.new()
	card.modulate.a = 0.0
	UiKit.stagger_in([card])
	check_eq(card.modulate.a, 1.0, "an entrance outside the tree shows at once")
	card.free()
	var wipe := SlantWipe.new()
	var covered := [false]
	var done := [false]
	wipe.finished.connect(func() -> void: done[0] = true)
	wipe.play(UiKit.club_colours(), func() -> void: covered[0] = true)
	check(covered[0] and done[0] and not wipe.visible, "the wipe covers and finishes")
	wipe.free()
