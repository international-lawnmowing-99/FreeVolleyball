class_name Scorebug
extends PanelContainer

## The scorebug (U4, docs/ui-design.md §8.8): each team's code and colour block, its points
## in the display face, the serving team's marker, the sets won and the set being played, and
## each team's timeouts and substitutions left as pips (a word beside them too, so colour is
## never the only signal). A point pulses the points for 400 ms (§7.9), not under reduced
## motion. It shows what it is given: the live screen gives it the moment being played back
## (`state_at`), never the sim's state ahead of it (§6.11, one score source). Compact: one
## line, without the pips. The order is fixed, team a (home) left, across sets; the court shows
## the ends as played, and each team's colour is the court's (`TimelineCourt2D.team_colour`).

const PULSE_SECONDS := 0.4
## Pip size and gap, in base px.
const PIP := Vector2(7, 12)
const PIP_GAP := 3.0

var compact := false: set = set_compact
## The state shown last (see `state_at` for its keys).
var state: Dictionary = {}
## Per side ("a", "b"): {"block", "code", "points", "serve", "timeouts", "subs", "pips"}.
var sides: Dictionary = {}
var set_label: Label
var sets_label: Label
## The pulse running, or null; how many have started (tests read it).
var pulses_started := 0
var _pulse: Tween

func _init() -> void:
	theme_type_variation = &"PanelBar"
	accessibility_name = "Score"
	var row := HBoxContainer.new()
	row.theme_type_variation = &"HBoxLoose"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	row.add_child(_side("a", false))
	var centre := VBoxContainer.new()
	centre.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.custom_minimum_size.x = 120
	set_label = UiKit.label("", &"label", &"", HORIZONTAL_ALIGNMENT_CENTER)
	centre.add_child(set_label)
	sets_label = UiKit.label("", &"heading", &"", HORIZONTAL_ALIGNMENT_CENTER)
	centre.add_child(sets_label)
	row.add_child(centre)
	row.add_child(_side("b", true))

## A team's block: colour, code and points, and under them its pips; `mirror` puts the points
## on the inside for the right-hand team.
func _side(slot: String, mirror: bool) -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_BEGIN if mirror else BoxContainer.ALIGNMENT_END
	column.add_child(top)
	var block := ColorRect.new()
	block.custom_minimum_size = Vector2(10, 36)
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var code := UiKit.label("", &"heading")
	# U7: the club's crest beside its code (§8.8), shown when the state brings one.
	var crest := ClubCrest.new()
	crest.crest_size = 30
	crest.decorative = true
	crest.visible = false
	var points := UiKit.label("0", &"display", &"", HORIZONTAL_ALIGNMENT_CENTER)
	points.custom_minimum_size.x = 64
	var serve := Marker.new()
	serve.tooltip_text = "Serving"
	var parts: Array[Control] = [block, crest, code, serve, points]
	if mirror:
		parts.reverse()
	for part in parts:
		top.add_child(part)
	var pips := HBoxContainer.new()
	pips.alignment = top.alignment
	var timeouts := Pips.new()
	var subs := Pips.new()
	var to_word := UiKit.label("TO", &"caption")
	var sub_word := UiKit.label("SUB", &"caption")
	for part in [to_word, timeouts, sub_word, subs]:
		pips.add_child(part)
	column.add_child(pips)
	sides[slot] = {"block": block, "crest": crest, "code": code, "points": points, "serve": serve, "timeouts": timeouts,
		"subs": subs, "pips": pips, "sub_word": sub_word}
	return column

func set_compact(on: bool) -> void:
	compact = on
	for slot in sides:
		(sides[slot]["pips"] as Control).visible = not on
		(sides[slot]["points"] as Label).theme_type_variation = &"LabelTitle" if on else &"LabelDisplay"
		(sides[slot]["crest"] as ClubCrest).crest_size = 20 if on else 30
	if not state.is_empty():
		show_state(state)

## Shows `state`: {"codes", "names", "colours", "points", "sets" (each [a, b]), "set",
## "serving" ("a", "b" or ""), "timeouts_left", "subs_left" ([a, b]; -1 unlimited),
## "timeouts_max", "subs_max"; optional "crests": [recipe, recipe] (ClubIdentity.crest, U7)}.
func show_state(new_state: Dictionary) -> void:
	var before: Array = state.get("points", [])
	state = new_state
	var points: Array = state.get("points", [0, 0])
	for i in range(2):
		var slot := "a" if i == 0 else "b"
		var side: Dictionary = sides[slot]
		(side["block"] as ColorRect).color = state.get("colours", [Color.GRAY, Color.GRAY])[i]
		(side["code"] as Label).text = str(state.get("codes", ["", ""])[i])
		var recipe: Dictionary = state.get("crests", [{}, {}])[i]
		(side["crest"] as ClubCrest).visible = not recipe.is_empty()
		if (side["crest"] as ClubCrest).recipe != recipe:
			(side["crest"] as ClubCrest).set_recipe(recipe, str(state.get("names", ["", ""])[i]))
		(side["code"] as Label).tooltip_text = str(state.get("names", ["", ""])[i])
		(side["code"] as Label).mouse_filter = Control.MOUSE_FILTER_PASS
		(side["points"] as Label).text = str(int(points[i]))
		(side["serve"] as Marker).on = str(state.get("serving", "")) == slot
		var timeouts: Pips = side["timeouts"]
		timeouts.set_count(int(state.get("timeouts_left", [0, 0])[i]), int(state.get("timeouts_max", 0)))
		timeouts.tooltip_text = "%d timeout%s left" % [timeouts.left, "" if timeouts.left == 1 else "s"]
		var subs: Pips = side["subs"]
		var subs_left := int(state.get("subs_left", [0, 0])[i])
		subs.set_count(subs_left, int(state.get("subs_max", 0)))
		subs.tooltip_text = "unlimited substitutions" if subs_left < 0 else "%d substitution%s left" % [subs_left, "" if subs_left == 1 else "s"]
		(side["sub_word"] as Label).text = "SUB ∞" if subs_left < 0 else "SUB"
	var sets: Array = state.get("sets", [0, 0])
	set_label.text = ("S%d" if compact else "SET %d") % int(state.get("set", 1))
	sets_label.text = "%d–%d" % [int(sets[0]), int(sets[1])]
	sets_label.tooltip_text = "sets won"
	accessibility_description = "%s %d, %s %d, set %d, sets %d–%d" % [str(state.get("names", ["", ""])[0]), int(points[0]),
		str(state.get("names", ["", ""])[1]), int(points[1]), int(state.get("set", 1)), int(sets[0]), int(sets[1])]
	if before.size() == 2 and points.size() == 2 and (int(before[0]) < int(points[0]) or int(before[1]) < int(points[1])):
		_pulse_points(0 if int(before[0]) < int(points[0]) else 1)

## The 400 ms pulse on the side that scored (§7.9): its points flash in the accent colour and
## fade back (colour, not size, so nothing moves); none under reduced motion.
func _pulse_points(index: int) -> void:
	if UiKit.reduced_motion:
		return
	pulses_started += 1
	if not is_inside_tree():
		return
	var label: Label = sides["a" if index == 0 else "b"]["points"]
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	label.self_modulate = ThemeTokens.color(&"accent")
	_pulse = create_tween()
	_pulse.tween_property(label, "self_modulate", Color.WHITE, PULSE_SECONDS).set_ease(Tween.EASE_IN)

## The scorebug's state for the moment at event `index` of `timeline` (-1: before the first),
## with `score` and `set_number` as the playback shows them: sets won, the server, and the
## timeouts and substitutions each team has used in this set, all from the events up to there.
static func state_at(timeline: MatchTimeline, index: int, score: Array, set_number: int, rules: RulesProfile) -> Dictionary:
	var sets := [0, 0]
	var timeouts := [0, 0]
	var subs := [0, 0]
	var serving := ""
	for i in range(mini(index + 1, timeline.events.size())):
		var event: TimelineEvent = timeline.events[i]
		var side := 0 if event.team == "a" else 1
		match event.type:
			"set_end":
				sets[side] += 1
			"coin_toss":
				serving = str(event.details.get("first_server", ""))
			"rally_start":
				serving = event.team
			"timeout":
				if event.set_number == set_number:
					timeouts[side] += 1
			"substitution":
				if event.set_number == set_number:
					subs[side] += maxi((event.details.get("players_out", []) as Array).size(), 1)
	var unlimited := rules != null and rules.has_unlimited_substitutions()
	var timeouts_max := rules.timeouts_per_set if rules != null else 2
	var subs_max := rules.substitutions_per_set if rules != null and not unlimited else 6
	var names := [str(timeline.team_names.get("a", "")), str(timeline.team_names.get("b", ""))]
	return {"names": names, "codes": codes_for(names), "points": [int(score[0]), int(score[1])], "sets": sets, "set": set_number,
		"serving": serving, "colours": [TimelineCourt2D.team_colour("a"), TimelineCourt2D.team_colour("b")],
		"timeouts_left": [maxi(timeouts_max - timeouts[0], 0), maxi(timeouts_max - timeouts[1], 0)], "timeouts_max": timeouts_max,
		"subs_left": [-1, -1] if unlimited else [maxi(subs_max - subs[0], 0), maxi(subs_max - subs[1], 0)], "subs_max": subs_max}

## Three-letter codes for two team names ("Vatican VC" -> "VAT"), told apart when they match by
## the first word that differs: a number in full ("Italy VC 1", "Italy VC 5" -> "IT1", "IT5";
## "Italy VC 12" -> "I12"), else its initial ("Vatican VC", "Vatican Roma" -> "VAV", "VAR"), else
## that word's own code ("Roma", "Rovigo" -> "ROM", "ROV"). Only identical names get 1 and 2.
static func codes_for(names: Array) -> Array:
	var codes := [code_for(str(names[0])), code_for(str(names[1]))]
	if codes[0] != codes[1]:
		return codes
	var words := [_differing_word(str(names[0]), str(names[1])), _differing_word(str(names[1]), str(names[0]))]
	var stem: String = codes[0]
	if words[0].is_valid_int() or words[1].is_valid_int():
		codes = [_with_number(stem, words[0]), _with_number(stem, words[1])]
	else:
		codes = [stem.left(2) + code_for(words[0]).left(1), stem.left(2) + code_for(words[1]).left(1)]
		if codes[0] == codes[1]:
			codes = [code_for(words[0]), code_for(words[1])]
	if codes[0] == codes[1]:
		codes = [stem.left(2) + "1", stem.left(2) + "2"]
	return codes

## The first word of `team_name` that differs from `other`'s word in the same place ("" if none).
static func _differing_word(team_name: String, other: String) -> String:
	var mine := team_name.split(" ", false)
	var theirs := other.split(" ", false)
	for i in range(mine.size()):
		if i >= theirs.size() or mine[i] != theirs[i]:
			return mine[i]
	return ""

static func _with_number(stem: String, word: String) -> String:
	if word == "" or not word.is_valid_int():
		return stem
	var digits := word.right(2)
	return stem.left(3 - digits.length()) + digits

static func code_for(team_name: String) -> String:
	var letters := ""
	for c in team_name:
		if c.to_upper() != c.to_lower():
			letters += c
	return letters.left(3).to_upper() if letters != "" else "—"

## Pips: `left` filled, the rest of `total` drawn as outlines (shape, not only colour).
class Pips:
	extends Control
	var left := 0
	var total := 0

	func set_count(left_now: int, total_now: int) -> void:
		left = left_now
		total = total_now if left_now >= 0 else 0
		visible = left_now >= 0
		custom_minimum_size = Vector2(maxf(total * (PIP.x + PIP_GAP), 1.0), PIP.y)
		queue_redraw()

	func _draw() -> void:
		var y := (size.y - PIP.y) / 2.0
		for i in range(total):
			var rect := Rect2(Vector2(i * (PIP.x + PIP_GAP), y), PIP)
			if i < left:
				draw_rect(rect, ThemeTokens.color(&"text.primary"))
			else:
				draw_rect(rect, ThemeTokens.color(&"text.disabled"), false, 1.0)

## The serving marker: a ball drawn beside the serving team's points (its tooltip says so).
class Marker:
	extends Control
	var on := false:
		set(value):
			on = value
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		if on:
			draw_circle(size / 2.0, 6.0, ThemeTokens.color(&"accent"))
