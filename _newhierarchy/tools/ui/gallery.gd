extends SceneTree

## The component gallery (U2, docs/ui-design.md §11.3): every component of presentation/ui/ in
## every state (§7.6), and from U10 the identity components (the wordmark, tags, the club band,
## the poster, the title's tiles, the wipe) for two clubs with very different colours (a pale
## and a dark one, so a club's colours can't break contrast unseen), at the window size given (`--size=WxH` picks the layout class, §4.3),
## for reviewing component changes and their screenshots (one theme ships, dark, so one theme
## shows). Needs a display (in the cloud, wrap it in xvfb-run -a):
##   godot -s res://_newhierarchy/tools/ui/gallery.gd -- --size=1920x1080 --screenshot=/tmp/gallery.png
## `--first=crests` puts the crests' card (U7) first, so it is in the screenshot.
## One card alone (buttons, badges, players, ratings, tables, overlays, identity, crests): --only=identity

var _screenshot := ""
var _frames := 0
var _previews: Array[Button] = []
var _first := ""

func _initialize() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
		elif arg.begins_with("--first="):
			_first = arg.trim_prefix("--first=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	UiLayout.size_window(root, UiLayout.size_arg(Vector2i(1920, 1080)))
	root.title = "FreeVolleyball: component gallery"
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(screen)
	screen.add_child(UiKit.background())
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(scroll)
	var page := MarginContainer.new()
	page.theme_type_variation = &"MarginPage"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(flow)
	var cards := {"buttons": _buttons, "badges": _badges, "players": _players, "ratings": _ratings_and_states,
		"tables": _tables, "overlays": _overlays, "identity": _identity, "crests": _crests}
	if cards.has(_first):
		flow.add_child((cards[_first] as Callable).call())
	for key in cards:
		if key != _first and (only == "" or only == key):
			flow.add_child((cards[key] as Callable).call())
	# The previewed states read the theme, so they are set once the buttons are in the tree
	# (the root joins it after _initialize).
	_apply_previews.call_deferred()

## A card titled `title` (a section of the guide).
static func _card(title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelCard"
	var column := VBoxContainer.new()
	card.add_child(column)
	column.add_child(UiKit.label(title, &"heading"))
	column.set_meta(&"card", card)
	return column

static func _caption(text: String) -> Label:
	return UiKit.label(text, &"caption")

func _buttons() -> Control:
	var column := _card("Buttons §8.1 · states §7.6")
	var grid := GridContainer.new()
	grid.columns = 8
	column.add_child(grid)
	for heading in ["", "default", "hover", "pressed", "focused", "selected", "disabled", "loading"]:
		grid.add_child(_caption(heading))
	for kind in [UiButton.Kind.PRIMARY, UiButton.Kind.SECONDARY, UiButton.Kind.QUIET, UiButton.Kind.DANGER]:
		grid.add_child(_caption(["Primary", "Secondary", "Quiet", "Danger"][kind]))
		grid.add_child(UiButton.make("Continue", kind))
		for state in UiButton.PREVIEW_STATES:
			var button := UiButton.make("Continue", kind)
			grid.add_child(button)
			button.set_meta(&"preview", state)
			_previews.append(button)
		var toggled := UiButton.make("Continue", kind)
		toggled.toggle_mode = true
		toggled.button_pressed = true
		grid.add_child(toggled)
		var disabled := UiButton.make("Continue", kind)
		UiButton.disable_with_reason(disabled, "Pick a six first")
		grid.add_child(disabled)
		var loading := UiButton.make("Continue", kind)
		UiButton.set_loading(loading, true)
		grid.add_child(loading)
	column.add_child(_caption("Disabled says why on hover and focus: \"Pick a six first\". Icon button:"))
	var row := HBoxContainer.new()
	column.add_child(row)
	row.add_child(UiButton.icon_button(&"settings", "Settings"))
	row.add_child(UiButton.icon_button(&"save", "Save the career", UiButton.Kind.SECONDARY))
	column.add_child(_caption("Segmented control §8.2"))
	var segments := HBoxContainer.new()
	segments.theme_type_variation = &"HBoxTight"
	column.add_child(segments)
	var group := ButtonGroup.new()
	for name in ["Overview", "Skills", "Physical", "Contract"]:
		var segment := Button.new()
		segment.text = name
		segment.toggle_mode = true
		segment.button_group = group
		segment.theme_type_variation = &"ButtonSegment"
		segment.button_pressed = name == "Overview"
		segments.add_child(segment)
	return column.get_meta(&"card")

func _badges() -> Control:
	var column := _card("Status badges §7.7")
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	var details := {&"injured": "bruised hand, until 6 October", &"niggle": "sore back, until 10 October",
		&"suspended": "the league's next match", &"national_duty": "Volleyball Nations League, until 30 September",
		&"on_loan": "from Modena", &"transfer_listed": "for $120k", &"new_signing": "joined 1 September"}
	for kind in StatusBadge.KINDS:
		grid.add_child(StatusBadge.make(kind, details[kind]))
		grid.add_child(StatusBadge.make(kind, details[kind], true))
	column.add_child(_caption("Tables show the icon; profiles the icon and word.\nBoth say the word and detail in the tooltip and to a screen reader."))
	return column.get_meta(&"card")

func _players() -> Control:
	var column := _card("Player chip and card §8.11")
	column.add_child(PlayerChip.make("A. Barahona", "Setter", [], 4))
	column.add_child(PlayerChip.make("M. Rossi", "Outside hitter", [{"kind": &"injured", "detail": "until 6 October"}, {"kind": &"niggle", "detail": "sore back"}], 11))
	var grid := GridContainer.new()
	grid.columns = 3
	column.add_child(grid)
	var states := [[PlayerCard.Legality.NONE, "P4", ""], [PlayerCard.Legality.CAN, "bench", ""],
		[PlayerCard.Legality.CANNOT, "bench", "Can't: replaced by the libero"], [PlayerCard.Legality.CHOSEN, "P2", "Coming off"],
		[PlayerCard.Legality.OUT, "disqualified", "Out for the rest of the match"]]
	for state in states:
		var card := PlayerCard.new()
		card.setup(state[1], "L. Bianchi", "Middle blocker", "MB · 74 · 2.01 m · fresh 88 %", [{"kind": &"niggle", "detail": "sore back"}] if state[0] == PlayerCard.Legality.CAN else [])
		card.set_legality(state[0], state[2])
		card.disabled = state[0] in [PlayerCard.Legality.CANNOT, PlayerCard.Legality.OUT]
		grid.add_child(card)
	var empty := PlayerCard.new()
	empty.setup_empty("P6")
	grid.add_child(empty)
	return column.get_meta(&"card")

func _ratings_and_states() -> Control:
	var column := _card("Ratings §7.8, §9.4 · empty, loading, error §8.12")
	for entry in [["exact", 72.0], ["scouted", 0.0], ["unknown", 0.0]]:
		var row := HBoxContainer.new()
		column.add_child(row)
		var label := _caption(str(entry[0]))
		label.custom_minimum_size = Vector2(70, 0)
		row.add_child(label)
		var bar := RatingBar.new()
		bar.custom_minimum_size = Vector2(260, 0)
		row.add_child(bar)
		match entry[0]:
			"exact":
				bar.show_exact(entry[1], "Spike")
			"scouted":
				bar.show_scouted(61, 71, "Scouted 12 Sep, 3 matches watched", "Spike")
			_:
				bar.show_unknown("Spike")
	column.add_child(HSeparator.new())
	column.add_child(EmptyState.make("No free agents match these filters.", "Clear filters"))
	column.add_child(EmptyState.make("Generating 4,200 players…", "", EmptyState.Kind.LOADING))
	column.add_child(EmptyState.make("The save could not be read: the file is damaged.", "Choose another save", EmptyState.Kind.ERROR))
	return column.get_meta(&"card")

func _tables() -> Control:
	var column := _card("Data table §8.4")
	var table := DataTable.new()
	table.fit_content = true
	table.custom_minimum_size = Vector2(620, 0)
	table.set_columns([
		{"id": "name", "title": "Name", "width": 170},
		{"id": "status", "title": "", "tooltip": "Status", "badges": true, "width": 56},
		{"id": "role", "title": "Role", "width": 120},
		{"id": "overall", "title": "Ovr", "tooltip": "Overall rating", "numeric": true, "width": 56},
		{"id": "spike", "title": "Spk", "tooltip": "Spike", "numeric": true, "width": 56},
		{"id": "wage", "title": "Wage", "numeric": true, "width": 80},
		{"id": "height", "title": "Height", "numeric": true, "width": 76},
	], {"Overview": ["status", "role", "overall", "wage"], "Skills": ["status", "overall", "spike"], "Physical": ["height"]})
	var rows := []
	var names := ["A. Barahona", "M. Rossi", "L. Bianchi", "K. Sato", "J. Silva", "P. Novak"]
	for i in range(names.size()):
		rows.append({"id": i, "own": i == 2, "cells": {"name": names[i], "role": ["Setter", "Outside hitter", "Middle blocker", "Opposite", "Libero", "Outside hitter"][i],
			"overall": str(80 - i * 3), "spike": str(70 + i), "wage": Fmt.money(120000 - i * 9000), "height": Fmt.height(1.9 + i * 0.02)},
			"sort": {"wage": 120000 - i * 9000}, "badges": [{"kind": &"injured", "detail": "until 6 October"}] if i == 1 else ([{"kind": &"suspended", "detail": "next match"}] if i == 4 else [])})
	table.set_rows(rows)
	table.sort_by(&"overall", 1)
	table.select_id(0)
	table.focused_index = 3
	table.preview_focus = true
	table.hovered_index = 4
	column.add_child(table)
	column.add_child(_caption("Sorted by Ovr (arrow), first row selected, the club's row with the accent edge, row 4 focused, row 5 hovered."))
	var empty := DataTable.new()
	empty.fit_content = true
	empty.set_columns([{"id": "name", "title": "Name", "width": 200}, {"id": "age", "title": "Age", "numeric": true, "width": 60}])
	empty.set_empty_text("No free agents match these filters.", "Clear filters")
	empty.set_rows([])
	column.add_child(empty)
	var big := DataTable.new()
	big.custom_minimum_size = Vector2(620, 160)
	big.set_columns([{"id": "name", "title": "Name", "width": 200}, {"id": "n", "title": "Row", "numeric": true, "width": 80}])
	var many := []
	for i in range(1000):
		many.append({"id": i, "cells": {"name": "Player %d" % (i + 1), "n": str(i + 1)}})
	big.set_rows(many)
	column.add_child(big)
	column.add_child(_caption("1,000 rows: only those in view are built."))
	return column.get_meta(&"card")

func _overlays() -> Control:
	var column := _card("Dialogs, sheets and toasts §8.6–8.7")
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	var dialog_host := _host(Vector2(400, 230))
	grid.add_child(dialog_host)
	ConfirmDialog.ask(dialog_host, "Release Marco Rossi?", "He leaves as a free agent. You pay $45k, half the wages left on his contract.", "Release")
	var toast_host := _host(Vector2(270, 230))
	grid.add_child(toast_host)
	var toast := Toast.show_in(toast_host, "Lineup saved")
	toast.timer.stop()
	var side_host := _host(Vector2(400, 230))
	grid.add_child(side_host)
	var side := Sheet.open(side_host, "Filters", _caption("A side sheet on Expanded and Wide."))
	side.place(UiLayout.LayoutClass.WIDE)
	side.panel.offset_left = -240
	var bottom_host := _host(Vector2(270, 230))
	grid.add_child(bottom_host)
	var bottom := Sheet.open(bottom_host, "Player profile", _caption("A bottom sheet on Compact and Medium."))
	bottom.place(UiLayout.LayoutClass.COMPACT)
	return column.get_meta(&"card")

## U7: a dozen generated crests, one at every size, the club tokens of a pale and a dark club,
## and two clubs whose colours are too close (the away side takes its secondary).
func _crests() -> Control:
	var column := _card("Crests and club tokens §7.2, §7.12, §8.13")
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	var identities: Array[ClubIdentity] = []
	for nation_id in ["ITA", "BRA", "POL", "JPN", "USA", "FRA", "SRB", "TUR", "ARG", "CAN", "NED", "IRI"]:
		identities.append(ClubIdentity.generate(rng, nation_id))
	var grid := GridContainer.new()
	grid.columns = 6
	column.add_child(grid)
	for identity in identities:
		var crest := ClubCrest.new()
		crest.crest_size = 72
		crest.set_recipe(identity.crest, "%s · %s" % [identity.crest["shape"], identity.crest["emblem"]])
		grid.add_child(crest)
	var sizes := HBoxContainer.new()
	sizes.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_child(sizes)
	for crest_size in [16, 30, 60, 120, 160]:
		var crest := ClubCrest.new()
		crest.crest_size = crest_size
		crest.set_recipe(identities[0].crest, "Valdora Volley")
		crest.size_flags_vertical = Control.SIZE_SHRINK_END
		sizes.add_child(crest)
	var fallback := ClubCrest.new()
	fallback.crest_size = 60
	fallback.size_flags_vertical = Control.SIZE_SHRINK_END
	sizes.add_child(fallback)
	column.add_child(_caption("16, 30, 60, 120 and 160 px, then the fallback shield (no recipe)."))
	for pair in [["Pale club", Color("#F2EAD0"), Color("#1F4FA8")], ["Dark club", Color("#14213D"), Color("#E8742A")]]:
		column.add_child(_swatches(str(pair[0]), ClubTokens.for_colours(pair[1], pair[2])))
	var home := ClubTokens.for_colours(Color("#C8213A"), Color("#F4F4F0"))
	var away := ClubTokens.for_colours(Color("#B5223F"), Color("#0B2545"))
	var colours := ClubTokens.match_colours(home, away)
	var row := HBoxContainer.new()
	column.add_child(row)
	for i in range(2):
		var block := ColorRect.new()
		block.custom_minimum_size = Vector2(48, 24)
		block.color = colours[i]
		row.add_child(block)
	row.add_child(_caption("Two reds (CIEDE2000 %.0f): the away side plays in its secondary." % ColourMetrics.delta_e(home["primary"], away["primary"])))
	return column.get_meta(&"card")

## A row of a club's four tokens with their names.
static func _swatches(title: String, tokens: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_child(_caption(title))
	for key in ["primary", "secondary", "deep", "glow"]:
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(40, 24)
		swatch.color = tokens[key]
		row.add_child(swatch)
		row.add_child(_caption(key))
	return row

## U10: the identity layer for a pale and a dark club (§7.11, §11.3).
func _identity() -> Control:
	var column := _card("Identity §7.4, §7.11 · a pale and a dark club")
	var pale := UiKit.club_colours_from(Color("#F4E04D"), Color("#2B2B2B"))
	var dark := UiKit.club_colours_from(Color("#14213D"), Color("#C0C0C0"))
	var top := HBoxContainer.new()
	top.theme_type_variation = &"HBoxGroups"
	column.add_child(top)
	top.add_child(Wordmark.make(0.45))
	top.add_child(Wordmark.make(1.0, true))
	var tags := VBoxContainer.new()
	tags.add_child(UiKit.tag("Today", ThemeTokens.color(&"text.primary"), ThemeTokens.color(&"surface.0")))
	var you := HBoxContainer.new()
	you.add_child(UiKit.you_tag(pale))
	you.add_child(UiKit.you_tag(dark))
	tags.add_child(you)
	top.add_child(tags)
	var pips := FormPips.make(["W", "W", "L", "W", "L"])
	top.add_child(pips)
	for club in [[pale, "Gialla Volley"], [dark, "Notte VC"]]:
		top.add_child(CrestPlaceholder.make(club[0], club[1], 48))
		top.add_child(AvatarPlaceholder.make(club[0], "Giulia", "Ferrandi", [], false))
	top.add_child(AvatarPlaceholder.make(dark, "Martina", "Deluca", [{"kind": &"injured", "detail": "until Tue 6 Oct"}], true))
	var money := FigureLink.make("Balance", Callable())
	money.show_figure("$419k", "Balance $419k")
	top.add_child(money)
	for club in [[pale, "Gialla Volley"], [dark, "Notte VC"]]:
		var band := ClubBand.new()
		band.custom_minimum_size.x = 900
		band.show_club(club[0], club[1])
		band.name_label.text = club[1]
		band.sub_label.text = "Lega Nazionale · 3rd of 12 · 18 points"
		band.date_label.text = "Sat 24 Oct 2026"
		band.kind_label.text = "Match day"
		column.add_child(band)
	var poster := MatchPoster.new()
	poster.custom_minimum_size.x = 900
	poster.show_match({"name": "Gialla Volley", "colours": pale, "line": "3rd · 18 pts", "form": ["W", "W", "L", "W", "W"]},
		{"name": "Notte VC", "colours": dark, "line": "2nd · 20 pts", "form": ["W", "W", "W", "L", "W"]},
		"Lega Nazionale · Round 7 · Away · 20:30", true)
	poster.actions.add_child(UiButton.secondary("Prepare"))
	poster.actions.add_child(UiButton.quiet("Opponent plan"))
	column.add_child(poster)
	var tiles := HBoxContainer.new()
	tiles.theme_type_variation = &"HBoxLoose"
	tiles.custom_minimum_size.x = 900
	column.add_child(tiles)
	var hero := HeroTile.make(dark, "Notte VC", "Continue", "Notte VC · Season 2026/27 · Sat 24 Oct", "Match day: away at Gialla Volley", "2 h ago")
	hero.custom_minimum_size.x = 520
	tiles.add_child(hero)
	tiles.add_child(ModeTile.make(&"competitions", "Tournament", "Pools and a bracket, a title in an evening", pale["glow"]))
	# The wipe (§7.9), frozen half across a host so it can be seen; Play runs it.
	var wipe_host := _host(Vector2(900, 120))
	column.add_child(wipe_host)
	var wipe := SlantWipe.new()
	wipe_host.add_child(wipe)
	var play := UiButton.secondary("Play the wipe", func() -> void: wipe.play(dark))
	column.add_child(play)
	(func() -> void:
		wipe.visible = true
		var band := wipe._make_band(dark)
		wipe.add_child(band)
		band.position.x = -band.size.x * 0.45).call_deferred()
	return column.get_meta(&"card")

func _apply_previews() -> void:
	for button in _previews:
		UiButton.preview_state(button, button.get_meta(&"preview"))

static func _host(size: Vector2) -> Control:
	var host := Control.new()
	host.custom_minimum_size = size
	host.clip_contents = true
	var frame := Panel.new()
	frame.theme_type_variation = &"PanelInset"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(frame)
	return host

func _process(_delta: float) -> bool:
	if _screenshot.is_empty():
		return false
	_frames += 1
	if _frames < 8:
		return false
	root.get_texture().get_image().save_png(_screenshot)
	print("saved ", _screenshot)
	return true
