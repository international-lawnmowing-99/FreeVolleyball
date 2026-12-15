extends "res://_newhierarchy/tests/framework/TestCase.gd"

## U2 (docs/ui-design.md §7.6–7.8, §8, §9.4, §11.2, §11.5): the components in presentation/ui/
## reach every state from a test, the data table sorts, switches column sets, selects and
## builds only the rows in view, badges have accessible names, and a rating bar never shows a
## value it isn't given for the state it shows.

func before_each() -> void:
	DataTable.forget_all()

func test_button_kinds_and_states() -> void:
	for kind in UiButton.VARIATIONS:
		check_eq(UiButton.make("Go", kind).theme_type_variation, UiButton.VARIATIONS[kind], "kind %d's variation" % kind)
	var button := UiButton.primary("Continue")
	button.tooltip_text = "Plays to Saturday"
	UiButton.disable_with_reason(button, "Pick a six first")
	check(button.disabled, "disabled")
	check_eq(button.text, "Continue", "keeps its label")
	check_eq(button.tooltip_text, "Pick a six first", "the reason on hover")
	check_eq(button.accessibility_description, "Pick a six first", "and read out")
	check_eq(button.focus_mode, Control.FOCUS_ALL, "still reachable by focus")
	check_eq(UiButton.disabled_reason(button), "Pick a six first", "the reason kept")
	UiButton.disable_with_reason(button, "")
	check(not button.disabled and button.tooltip_text == "Plays to Saturday", "enabled again, its own tooltip back")
	UiButton.set_loading(button, true)
	check(button.disabled and UiButton.is_loading(button) and button.text == "Continue…", "loading")
	UiButton.set_loading(button, false)
	check(not button.disabled and button.text == "Continue", "and back")
	for state in UiButton.PREVIEW_STATES:
		UiButton.preview_state(button, state)
		check(button.has_theme_stylebox_override(&"normal"), "the %s state can be shown" % state)
	UiButton.preview_state(button, &"")
	check_false(button.has_theme_stylebox_override(&"normal"), "and the default again")
	var icon := UiButton.icon_button(&"settings", "Settings")
	check(icon.accessibility_name == "Settings" and icon.tooltip_text == "Settings" and icon.icon != null, "an icon button is named")
	for item in [button, icon]:
		item.free()

func test_status_badges_have_icon_colour_and_words() -> void:
	for kind in StatusBadge.KINDS:
		var badge := StatusBadge.make(kind, "until 6 October")
		check_not_null(badge._icon.texture, "%s has its icon" % kind)
		check_eq(badge._icon.modulate, ThemeTokens.color(Icons.STATUS_TONES[kind]), "and its colour")
		check(badge.accessibility_name.begins_with(StatusBadge.WORDS[kind]) and badge.accessibility_name.contains("until 6 October"),
			"%s's accessible name says the word and the detail (%s)" % [kind, badge.accessibility_name])
		check_eq(badge.tooltip_text, badge.accessibility_name, "as does its tooltip")
		check_false(badge._word.visible, "the icon alone in tables")
		badge.setup(kind, "", true)
		check(badge._word.visible and badge._word.text == StatusBadge.WORDS[kind], "icon and word in profiles")
		badge.free()
	check(StatusBadge.statuses_of(null, null).is_empty(), "no player, no badges")
	var fit := AthleteData.new()
	check(StatusBadge.statuses_of(null, fit).is_empty(), "a fit player has none")

func test_player_chip_and_card_states() -> void:
	var chip := PlayerChip.make("A. Barahona", "Setter (5-1)", [{"kind": &"injured", "detail": "until 6 October"}], 4)
	check_eq(chip.role_label.text, "S", "the role abbreviated")
	check(chip.accessibility_name.contains("Injured: until 6 October") and chip.accessibility_name.begins_with("4, A. Barahona"), "the chip is named")
	check_eq(chip.badges.get_child_count(), 1, "with its badge")
	chip.free()
	var card := PlayerCard.new()
	card.setup("bench", "L. Bianchi", "Middle blocker", "MB · 74")
	for state in PlayerCard.Legality.values():
		card.set_legality(state, "Can't: replaced by the libero" if state == PlayerCard.Legality.CANNOT else "")
		check_eq(card.theme_type_variation, PlayerCard.VARIATIONS[state], "state %d's variation" % state)
		check_eq(card._legality_row.visible, state != PlayerCard.Legality.NONE, "a word and badge for a choice")
		if state != PlayerCard.Legality.NONE:
			check_not_null(card._legality_icon.texture, "with an icon")
			check(card.summary().ends_with(card.legality_word) and card.accessibility_name.contains(card.legality_word), "the word is said")
	check(card.summary().contains("replaced by the libero") == false, "the last state's own word")
	card.set_legality(PlayerCard.Legality.CANNOT, "Can't: replaced by the libero")
	check(card.summary().ends_with("Can't: replaced by the libero"), "a refusal in the sim's words")
	card.setup_empty("P6")
	check(card.disabled and card.summary() == "P6", "an empty spot")
	card.free()

func test_rating_bar_states_and_fog_of_war() -> void:
	var bar := RatingBar.new()
	bar.show_exact(87, "Spike")
	check_eq(bar.shown_text(), "87", "exact: the plain number")
	bar.show_scouted(60, 72, "Scouted 12 Sep, 3 matches watched", "Spike")
	check_eq(bar.shown_text(), "≈66", "scouted: the midpoint with the estimate mark")
	check(bar.tooltip_text.contains("60–72") and bar.tooltip_text.contains("Scouted 12 Sep"), "the range and the scout's last look")
	check_eq(bar._number.theme_type_variation, &"LabelEstimate", "in the estimate colour")
	for hidden in ["87"]:
		check_false(bar.shown_text().contains(hidden) or bar.tooltip_text.contains(hidden) or bar.accessibility_name.contains(hidden),
			"a scouted bar never shows the exact value it held before")
	bar.show_exact(87)
	bar.show_unknown("Spike")
	check_eq(bar.shown_text(), "Not scouted", "unknown: the words")
	check(bar.value == 0.0 and bar.low == 0.0 and bar.high == 0.0, "and forgets every value")
	for text in [bar.shown_text(), bar.tooltip_text, bar.accessibility_name]:
		check_false(text.contains("87") or text.contains("0"), "nothing hidden or guessed in its words (%s)" % text)
	bar.free()

func test_empty_state_kinds() -> void:
	var state := EmptyState.make("No free agents match these filters.", "Clear filters")
	check(state.action.visible and state.action.text == "Clear filters" and state.kind == EmptyState.Kind.EMPTY, "empty, with its action")
	var pressed := [false]
	state.action_pressed.connect(func() -> void: pressed[0] = true)
	state.action.pressed.emit()
	check(pressed[0], "the action reaches the screen")
	state.show_state(EmptyState.Kind.LOADING, "Generating 4,200 players…")
	check(not state.action.visible and state.message.text.begins_with("Generating"), "loading says what it is doing")
	state.show_state(EmptyState.Kind.ERROR, "The save could not be read.", "Choose another save")
	check_eq(state.kind, EmptyState.Kind.ERROR, "an error")
	state.free()

func test_dialog_sheet_and_toast() -> void:
	var host := Control.new()
	var confirmed := [false]
	var dialog := ConfirmDialog.ask(host, "Release Marco Rossi?", "You pay $45k.", "Release", func() -> void: confirmed[0] = true)
	check_eq(dialog.title_label.text, "Release Marco Rossi?", "the title is the action")
	check_eq(dialog.body_label.text, "You pay $45k.", "the body is the cost")
	check_eq(dialog.action_button.theme_type_variation, &"ButtonDanger", "the action is Danger")
	check_eq(dialog.initial_focus(), dialog.cancel_button, "the safe choice is focused first")
	dialog.confirm()
	check(confirmed[0], "confirming runs the action")
	var sheet := Sheet.new()
	host.add_child(sheet)
	sheet.place(UiLayout.LayoutClass.WIDE)
	check(sheet.side and sheet.panel.anchor_left == 1.0, "a side sheet on Wide")
	sheet.place(UiLayout.LayoutClass.COMPACT)
	check(not sheet.side and sheet.panel.anchor_top > 0.0 and sheet.panel.anchor_bottom == 1.0, "a bottom sheet on Compact")
	var closed := [false]
	sheet.closed.connect(func() -> void: closed[0] = true)
	sheet.close()
	check(closed[0], "it closes")
	var toast := Toast.show_in(host, "Lineup saved")
	check(toast.timer.one_shot and toast.timer.wait_time == 4.0 and Toast.DURATION == 4.0, "a toast stays 4 s")
	check_eq(toast.label.text, "Lineup saved", "and says what happened")
	host.free()

func _table(rows: int = 5) -> DataTable:
	var table := DataTable.new()
	table.table_id = "test"
	table.size = Vector2(900, 600)
	table.set_columns([
		{"id": "name", "title": "Name"}, {"id": "age", "title": "Age", "numeric": true},
		{"id": "role", "title": "Role"}, {"id": "status", "title": "", "badges": true}, {"id": "wage", "title": "Wage", "numeric": true},
	], {"Overview": ["age", "role", "status"], "Contract": ["wage"]})
	var data := []
	for i in range(rows):
		data.append({"id": "p%d" % i, "cells": {"name": "Player %c" % (65 + i % 26), "age": str(20 + (i * 7) % 13), "role": ["Setter", "Libero"][i % 2],
			"wage": "$%dk" % (10 + i)}, "sort": {"wage": 10 + i}, "own": i == 2,
			"badges": [{"kind": &"injured", "detail": "until 6 October"}] if i == 1 else []})
	table.set_rows(data)
	return table

func test_data_table_sorts_by_any_column() -> void:
	var table := _table()
	table.sort_by(&"age")
	check_eq(table.sort_descending, true, "numbers sort high first")
	var ages := range(table.row_count()).map(func(i: int) -> int: return int(table.cell_text(i, &"age")))
	var sorted := ages.duplicate()
	sorted.sort()
	sorted.reverse()
	check_eq(ages, sorted, "by age")
	check(table.header_button(&"age").text.ends_with(DataTable.ARROW_DOWN), "an arrow shows it")
	check_eq(table.header_button(&"age").accessibility_description, "Sorted, highest first", "and it is announced")
	table.sort_by(&"age")
	check(table.header_button(&"age").text.ends_with(DataTable.ARROW_UP) and not table.sort_descending, "again flips it")
	table.sort_by(&"name")
	check_eq(table.cell_text(0, &"name"), "Player A", "text sorts A first")
	check_false(table.header_button(&"age").text.ends_with(DataTable.ARROW_UP), "one arrow at a time")
	table.sort_by(&"wage", 1)
	check_eq(table.row_at(0)["id"], "p4", "by its sort value, not its text")
	table.sort_by(&"status", 1)
	check_eq(table.row_at(0)["id"], "p1", "badges sort by how many")
	# Confirm on a focused header is the Button's own press.
	table.header_button(&"role").pressed.emit()
	check_eq(table.sort_column, &"role", "a header press sorts")
	table.free()

func test_data_table_column_sets_and_chooser() -> void:
	var table := _table()
	check_eq(table.column_set_names(), ["Overview", "Contract"], "its sets")
	check_eq(table.shown, [&"age", &"role", &"status"] as Array[StringName], "the first set to start")
	check_eq(table._header.get_child_count(), 3, "a header cell each (the name frozen apart)")
	table.use_column_set("Contract")
	check_eq(table.shown, [&"wage"] as Array[StringName], "another set")
	table.set_column_shown(&"age", true)
	check_eq(table.shown, [&"age", &"wage"] as Array[StringName], "the chooser adds a column in its place")
	check_eq(table.current_set, "", "the manager's own set")
	table.set_column_shown(&"name", false)
	check(table.columns[0]["id"] == &"name", "the frozen column stays")
	table.sort_by(&"wage", 1)
	table.free()
	var again := _table()
	check_eq(again.shown, [&"age", &"wage"] as Array[StringName], "remembered for the table this session")
	check_eq(again.sort_column, &"wage", "with its sort")
	again.free()

func test_data_table_selection_and_keyboard() -> void:
	var table := _table()
	var picked := []
	table.row_selected.connect(func(id: Variant) -> void: picked.append(id))
	table.select_id("p3")
	check_eq(picked, ["p3"], "row_selected with the row's id")
	check_eq(table.selected_id, "p3", "kept")
	table.focused_index = 0
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	table._on_key(down)
	check_eq(table.focused_index, 1, "down moves the focused row")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	table._on_key(accept)
	check_eq(table.selected_id, table.row_at(1)["id"], "Confirm selects it")
	table.set_rows([{"id": "p1", "cells": {"name": "Only"}}])
	check_eq(table.selected_id, "p1", "a selection still there is kept")
	table.set_rows([{"id": "zz", "cells": {"name": "Other"}}])
	check(table.selected_id == null, "a gone one is dropped")
	table.free()

func test_data_table_marks_the_clubs_row_and_numbers() -> void:
	var table := _table()
	table._bind_rows()
	var own_slot := -1
	for k in range(table._pool.size()):
		if table.row_at(k)["own"]:
			own_slot = k
	check(own_slot >= 0 and (table._pool[own_slot]["edge"] as Panel).visible, "the club's row has the accent edge")
	var age_cell: Label = table._pool[0]["cells"][&"age"]
	check(age_cell.theme_type_variation == &"LabelNumeric" and age_cell.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"numbers right-aligned in tabular figures")
	var badges: Control = table._pool[1]["cells"][&"status"]
	check(table.row_at(1)["badges"].is_empty() or badges.get_child_count() > 0, "badges in their column")
	table.free()

func test_data_table_builds_only_the_rows_in_view() -> void:
	var table := _table(1000)
	check_eq(table.row_count(), 1000, "a thousand rows")
	var limit := table.rows_in_view() + DataTable.VIRTUAL_MARGIN
	check(table.built_row_count() <= limit and table.built_row_count() < 40,
		"only %d built (%d in view)" % [table.built_row_count(), table.rows_in_view()])
	table.scroll_to_pixels(500 * DataTable.ROW_HEIGHT)
	var first: Label = table._pool[0]["first"]
	check_eq(first.text, table.cell_text(500, &"name"), "scrolling binds the built rows to the rows in view")
	table.select_index(990)
	check(table._vbar.value >= (991 * DataTable.ROW_HEIGHT) - table._view_height() - 0.5, "selecting scrolls to it")
	check(table.built_row_count() <= limit, "still no more built")
	table.free()
	var fit := _table(12)
	fit.fit_content = true
	check_eq(fit.built_row_count(), 12, "a table that fits its rows builds them all")
	fit.free()

func test_data_table_empty_state() -> void:
	var table := _table(0)
	table.set_empty_text("No free agents match these filters.", "Clear filters")
	check(table.is_empty_shown() and not table._frame.visible, "the empty state instead of the rows")
	check_eq(table._empty.message.text, "No free agents match these filters.", "saying why")
	table.set_rows([{"id": 1, "cells": {"name": "A"}}])
	check_false(table.is_empty_shown(), "and gone with a row")
	table.free()
