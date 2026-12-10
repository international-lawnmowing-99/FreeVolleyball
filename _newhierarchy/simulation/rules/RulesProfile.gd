class_name RulesProfile
extends Resource

## Every number the rulebook fixes for a match (F8). Competitions differ, so the sim
## reads these from the match's profile and never from a constant. A profile is chosen
## from the world's gender (set once at new game) and the competition; competitions
## (C2) start from one of the presets below and override what they need.
##
## Points for a result and tie-breakers are not here: they belong to the competition
## format (C2), not to the match.
##
## A profile built with new() is the FIVB men's senior profile, which is what the sim
## played before F8, so tools and tests that don't pass one keep their behaviour.

enum Gender { MEN, WOMEN }

## The men's net, the default for a profile built with new() and for static helpers
## called without a profile (tools and tests).
const DEFAULT_NET_HEIGHT := 2.43

## Marks "no limit" for substitutions per set.
const UNLIMITED := -1

## The smallest court `validate()` accepts. The tactics are laid out for the standard
## court (they are not retuned for other sizes), so a much smaller one would leave the
## formations standing outside it.
const MIN_COURT_HALF_LENGTH := 7.0
const MIN_COURT_HALF_WIDTH := 3.5
const MIN_ATTACK_LINE := 2.0

@export var profile_id: String = "fivb_men"
@export var gender: Gender = Gender.MEN

@export_group("Net and court")
## Height of the top of the net at the centre of the court (rule 2.2).
@export var net_height: float = DEFAULT_NET_HEIGHT
## Court dimensions in metres (rule 1.1): from the net to the end line, from the centre
## line to each sideline, and from the net to the attack line. The match plays on
## `court()`, built from these (F8.1). `validate()` keeps them to sizes the sim's tactics
## still make sense on: the standard court or smaller, down to the MIN_ values.
@export var court_half_length: float = CourtGeometry.HALF_LENGTH
@export var court_half_width: float = CourtGeometry.HALF_WIDTH
@export var attack_line: float = CourtGeometry.ATTACK_LINE

@export_group("Squad")
## Players on the score sheet (rule 4.1.1): 12, or 14 at FIVB senior events.
@export var max_squad_size: int = 12
## Liberos a team may designate (rule 19.1.1).
@export var max_liberos: int = 2
## At or above this squad size two liberos are mandatory (rule 19.1.1); 0 means never.
@export var two_liberos_required_from_squad: int = 13
## Whether a libero may serve. FIVB says no; some leagues and school competitions allow it.
@export var libero_may_serve: bool = false

@export_group("Interruptions")
## Regular substitutions per set (rule 15.6.1); UNLIMITED for leagues that allow it.
@export var substitutions_per_set: int = 6
## Whether the starter/substitute pairing and re-entry rules (15.6) apply. With them
## off, any bench player may replace any court player, any number of times.
@export var re_entry_rules: bool = true
@export var timeouts_per_set: int = 2
## Length of a timeout in seconds (rule 15.4.1).
@export var timeout_seconds: float = 30.0
## Scores (leading team's points) at which a technical timeout is taken, in sets that
## aren't the deciding set. Empty for none (FIVB dropped them; some leagues keep them).
@export var technical_timeouts_at: Array[int] = []
## How long a technical timeout lasts, in seconds (60 s when the FIVB had them).
@export var technical_timeout_seconds: float = 60.0

@export_group("Match format")
## Sets needed to win the match: 3 for best of 5, 2 for best of 3.
@export var sets_to_win: int = 3
@export var points_per_set: int = 25
@export var points_deciding_set: int = 15
## The winning margin a set needs (rule 6.1.2).
@export var lead_needed: int = 2
## Teams change ends in the deciding set when the leading team reaches this (rule 18.2.2).
@export var deciding_set_switch_at: int = 8

@export_group("Times")
## The interval between sets, in seconds (rule 18.1).
@export var set_interval_seconds: float = 180.0
## The official warm-up at the net, in seconds (rule 7.2; P8).
@export var warm_up_seconds: float = 600.0


## FIVB senior men's rules: the sim's default.
static func fivb_men() -> RulesProfile:
	return RulesProfile.new()

## FIVB senior women's rules: the same as the men's apart from the net.
static func fivb_women() -> RulesProfile:
	var rules := RulesProfile.new()
	rules.profile_id = "fivb_women"
	rules.gender = Gender.WOMEN
	rules.net_height = 2.24
	return rules

## FIVB senior world and official competitions: 14 on the score sheet, so two liberos
## are mandatory (rule 19.1.1).
static func fivb_senior_event(gender_value: Gender) -> RulesProfile:
	var rules := for_gender(gender_value)
	rules.profile_id = "fivb_senior_event_" + ("women" if gender_value == Gender.WOMEN else "men")
	rules.max_squad_size = 14
	rules.two_liberos_required_from_squad = 13
	return rules

## The base profile for a world's gender, before any competition overrides it.
static func for_gender(gender_value: Gender) -> RulesProfile:
	return fivb_women() if gender_value == Gender.WOMEN else fivb_men()

## The court this profile's matches are played on (F8.1). The standard court is shared;
## any other is built when the dimensions change.
func court() -> CourtGeometry:
	if is_equal_approx(court_half_length, CourtGeometry.HALF_LENGTH) \
			and is_equal_approx(court_half_width, CourtGeometry.HALF_WIDTH) \
			and is_equal_approx(attack_line, CourtGeometry.ATTACK_LINE):
		return CourtGeometry.standard()
	if _court == null or _court.half_length != court_half_length or _court.half_width != court_half_width \
			or _court.attack_line != attack_line:
		_court = CourtGeometry.new(court_half_length, court_half_width, attack_line)
	return _court

var _court: CourtGeometry = null

## The number of the deciding set (5 in a best of 5, 3 in a best of 3).
func deciding_set_number() -> int:
	return sets_to_win * 2 - 1

func is_deciding_set(set_number: int) -> bool:
	return set_number >= deciding_set_number()

## Points needed to win `set_number` (before the lead rule).
func points_for_set(set_number: int) -> int:
	return points_deciding_set if is_deciding_set(set_number) else points_per_set

func has_unlimited_substitutions() -> bool:
	return substitutions_per_set == UNLIMITED

## Why this profile can't be played yet, or "" if it can.
func validate() -> String:
	if net_height <= 0.0:
		return "net height must be positive"
	if court_half_length > CourtGeometry.HALF_LENGTH + 0.001 or court_half_width > CourtGeometry.HALF_WIDTH + 0.001:
		return "the court can't be larger than the standard 18 m x 9 m"
	if court_half_length < MIN_COURT_HALF_LENGTH or court_half_width < MIN_COURT_HALF_WIDTH:
		return "the court can't be smaller than %.0f m x %.0f m" % [MIN_COURT_HALF_LENGTH * 2.0, MIN_COURT_HALF_WIDTH * 2.0]
	if attack_line < MIN_ATTACK_LINE or attack_line > CourtGeometry.ATTACK_LINE + 0.001:
		return "the attack line must be %.0f-%.0f m from the net" % [MIN_ATTACK_LINE, CourtGeometry.ATTACK_LINE]
	if attack_line > court_half_length * 0.5:
		return "the attack line must be in the front half of the court"
	if sets_to_win < 1:
		return "a match needs at least one set to win"
	if points_per_set < 1 or points_deciding_set < 1 or lead_needed < 1:
		return "set targets and the lead must be positive"
	if max_squad_size < 6:
		return "a squad needs at least six players"
	if substitutions_per_set < 0 and substitutions_per_set != UNLIMITED:
		return "substitutions per set must be zero or more, or UNLIMITED"
	if timeouts_per_set < 0:
		return "timeouts per set can't be negative"
	if timeout_seconds < 0.0 or technical_timeout_seconds < 0.0 or set_interval_seconds < 0.0:
		return "timeouts and set intervals can't be negative"
	for at in technical_timeouts_at:
		if at < 1:
			return "technical timeouts come at a positive score"
	return ""
