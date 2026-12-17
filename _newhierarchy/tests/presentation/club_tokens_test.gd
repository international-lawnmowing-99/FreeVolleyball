extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U7 (docs/ui-design.md §7.2, §8.8, §8.13): the club tokens (deep and glow), the rule that
## keeps two teams' colours apart, its colour-vision version, ClubCrest at 16 and 160 px, and
## the match graphics taking the clubs' colours.

const PALE := Color("#F2EAD0")
const DARK := Color("#14213D")

func test_glow_holds_three_to_one_on_surface_0() -> void:
	var surface := ThemeTokens.color(&"surface.0")
	for primary in [PALE, DARK, Color("#0B2545"), Color("#1B1B1F"), Color("#C8213A"), Color("#4B2A86"), Color.BLACK]:
		var tokens := ClubTokens.for_colours(primary, Color.WHITE)
		check(ColourMetrics.contrast(tokens["glow"], surface) >= 3.0, "glow of %s holds 3:1" % primary.to_html(false))
		check(ColourMetrics.contrast(tokens["glow"], Color("#0B1220")) >= 3.0, "and on the ink-blue surface.0 (U10)")
		check(absf(ColourMetrics.to_hsl(tokens["deep"]).z - ClubTokens.DEEP_LIGHTNESS) < 0.01, "deep is at 15 %% lightness")
	check_eq(ClubTokens.for_club(null), ClubTokens.neutral(), "no club: the neutral tokens")
	check_eq(ClubTokens.for_club(ClubData.new()), ClubTokens.neutral(), "a club without identity: neutral too")

func test_close_colours_send_the_away_side_to_its_secondary() -> void:
	var home := ClubTokens.for_colours(Color("#C8213A"), Color("#F4F4F0"))
	var close := ClubTokens.for_colours(Color("#B5223F"), Color("#0B2545"))
	check(ColourMetrics.delta_e(home["primary"], close["primary"]) < 20.0, "two reds are close")
	check_eq(ClubTokens.match_colours(home, close), [home["primary"], close["secondary"]] as Array[Color], "the away side plays in its secondary")
	var far := ClubTokens.for_colours(Color("#1F4FA8"), Color("#F5C518"))
	check_eq(ClubTokens.match_colours(home, far), [home["primary"], far["primary"]] as Array[Color], "far apart: both primaries")
	var both_close := ClubTokens.for_colours(Color("#B5223F"), Color("#D02A40"))
	var colours := ClubTokens.match_colours(home, both_close)
	check(ColourMetrics.delta_e(colours[0], colours[1]) >= 20.0, "both close: still told apart (%s)" % colours[1].to_html(false))

func test_colour_vision_modes_swap_colours_that_look_alike() -> void:
	# Red and green: far apart to typical vision, close to a deuteranope.
	var home := ClubTokens.for_colours(Color("#D52B1E"), Color("#FFFFFF"))
	var away := ClubTokens.for_colours(Color("#5A8A00"), Color("#15161A"))
	check_eq(ClubTokens.match_colours(home, away, "")[1], away["primary"], "typical vision: the away primary")
	check(ColourMetrics.delta_e_seen(home["primary"], away["primary"], "deutan") < 20.0, "a deuteranope sees them close")
	check_eq(ClubTokens.match_colours(home, away, "deutan")[1], away["secondary"], "deutan: the away side swaps")
	check_eq(ColourMetrics.simulate_vision(Color.WHITE, "protan"), Color.WHITE, "white stays white")
	ClubTokens.vision_mode = "deutan"
	check_eq(ClubTokens.match_colours(home, away)[1], away["secondary"], "the mode set for the game is the default")
	ClubTokens.vision_mode = ""

func test_crest_builds_at_16_and_160_px() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in range(20):
		var identity := ClubIdentity.generate(rng, "ITA")
		var geometry := ClubCrest.geometry(identity.crest)
		check((geometry["shape"] as PackedVector2Array).size() >= 4, "an outline")
		check(not (geometry["emblem_fills"] as Array).is_empty() or not (geometry["emblem_strokes"] as Array).is_empty(),
			"an emblem (%s)" % identity.crest["emblem"])
		var bounds := Rect2(Vector2(-1, -1), ClubCrest.VIEW + Vector2(2, 2))
		for part in geometry["division"]:
			for point in part:
				check(bounds.has_point(point), "the division is clipped to the crest")
	for crest_size in [16, 160]:
		var crest := ClubCrest.new()
		crest.crest_size = crest_size
		crest.set_recipe(ClubIdentity.generate(rng, "BRA").crest, "Valdora Volley")
		check_eq(crest.custom_minimum_size.y, float(crest_size), "%d px tall" % crest_size)
		check_eq(crest.accessibility_name, "Valdora Volley crest", "its accessible name")
		crest.decorative = true
		check_eq(crest.accessibility_name, "", "none when the name is beside it")
		crest.free()
	var tiny := ClubCrest.new()
	tiny.crest_size = 4
	check_eq(tiny.crest_size, 16.0, "never under 16 px")
	tiny.free()

func test_match_graphics_take_the_set_colours() -> void:
	var before := TimelineCourt2D.match_colours
	TimelineCourt2D.match_colours = {"a": Color("#C8213A"), "b": Color("#0B2545")}
	check_eq(TimelineCourt2D.team_colour("a"), Color("#C8213A"), "the court's home colour")
	check_eq(TimelineCourt2D.team_colour("b"), Color("#0B2545"), "and away")
	TimelineCourt2D.match_colours = {}
	check_eq(TimelineCourt2D.team_colour("a"), TimelineCourt2D.TEAM_COLOURS["a"], "cleared: the defaults")
	TimelineCourt2D.match_colours = before
