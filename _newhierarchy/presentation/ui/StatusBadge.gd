class_name StatusBadge
extends HBoxContainer

## A player's status badge (U2, docs/ui-design.md §7.7): an icon in the status's colour, and
## its word, in the tooltip and the accessible name always and beside the icon in profiles
## (tables show the icon alone). `statuses_of` is the one source of which statuses a player
## has, so the squad, the lineup choices and the live panels agree.

## The statuses, in the order badges are shown.
const KINDS: Array[StringName] = [&"injured", &"suspended", &"niggle", &"national_duty", &"on_loan",
	&"transfer_listed", &"new_signing"]
const WORDS := {
	&"injured": "Injured", &"niggle": "Niggle", &"suspended": "Suspended", &"national_duty": "National duty",
	&"on_loan": "On loan", &"transfer_listed": "Transfer listed", &"new_signing": "New signing",
}
const ICON_SIZE := 16

var kind: StringName = &""
var detail := ""
var show_word := false
var _icon: TextureRect
var _word: Label

## A badge for `kind` (one of KINDS), `detail` saying what and until when.
static func make(badge_kind: StringName, badge_detail: String = "", with_word: bool = false) -> StatusBadge:
	var badge := StatusBadge.new()
	badge.setup(badge_kind, badge_detail, with_word)
	return badge

## A row of badges for `statuses` (as statuses_of gives them).
static func row(statuses: Array, with_word: bool = false) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.theme_type_variation = &"HBoxTight"
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	for status in statuses:
		box.add_child(make(status["kind"], str(status.get("detail", "")), with_word))
	return box

func _init() -> void:
	theme_type_variation = &"HBoxTight"
	mouse_filter = Control.MOUSE_FILTER_PASS
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_word = UiKit.label("", &"caption")
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_word)

func setup(badge_kind: StringName, badge_detail: String = "", with_word: bool = false) -> void:
	assert(WORDS.has(badge_kind), "unknown status %s" % badge_kind)
	kind = badge_kind
	detail = badge_detail
	show_word = with_word
	var tone: StringName = Icons.STATUS_TONES.get(kind, &"text.secondary")
	_icon.texture = Icons.icon(kind)
	_icon.modulate = ThemeTokens.color(tone)
	_word.text = word()
	_word.visible = show_word
	UiKit.set_tone(_word, tone, &"text.secondary")
	tooltip_text = spoken()
	accessibility_name = spoken()

## The status's word, translated ("Injured").
func word() -> String:
	return tr(str(WORDS.get(kind, kind)))

## What the badge says in its tooltip and to a screen reader: "Injured: bruised hand, until
## 6 October".
func spoken() -> String:
	return word() if detail == "" else "%s: %s" % [word(), detail]

## The statuses `athlete` has now: [{"kind", "detail"}], in KINDS order. `career` may be null
## (a one-off or a head-to-head match): then only what the athlete's own record says shows.
static func statuses_of(career: CareerLoop, athlete: AthleteData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if athlete == null:
		return out
	if Injuries.is_injured(athlete):
		out.append({"kind": &"injured", "detail": Injuries.describe(athlete)})
	var suspended := suspension_detail(career, athlete)
	if suspended != "":
		out.append({"kind": &"suspended", "detail": suspended})
	if InjuryModel.is_niggled(athlete):
		out.append({"kind": &"niggle", "detail": Injuries.describe_niggle(athlete)})
	if career != null:
		var duty := NationalDuty.duty_of(career.world, athlete)
		if not duty.is_empty():
			out.append({"kind": &"national_duty", "detail": "%s, until %s" % [
				InternationalCircuit.title_of(str(duty["competition"])), Fmt.date_long(int(duty["until"]))]})
		var loan := Loans.loan_of(career.world, athlete.athlete_id)
		if not loan.is_empty():
			out.append({"kind": &"on_loan", "detail": "from %s" % club_name(career, str(loan["parent"]))})
	return out

## "the league's next match, after a disqualification", or "" (P6.2).
static func suspension_detail(career: CareerLoop, athlete: AthleteData) -> String:
	if career == null:
		return ""
	var parts: Array[String] = []
	for entry in Suspensions.of(career.world, athlete):
		var matches := int(entry["matches"])
		var info: Dictionary = career.season.info.get(str(entry["competition"]), {}) if career.season != null else {}
		parts.append("the %s's next %s" % [str(info.get("kind", entry["competition"])),
			"match" if matches == 1 else "%d matches" % matches])
	if parts.is_empty():
		return ""
	return "%s, after a disqualification" % " and ".join(parts)

static func club_name(career: CareerLoop, club_id: String) -> String:
	for club in career.world.clubs:
		if club.id == club_id:
			return club.name
	return club_id
