class_name TeamSetLedger
extends RefCounted

## One team's substitutions and timeouts in one set (M7), and the legality rules
## for them. A new ledger starts every set.
##
## Substitution rules (FIVB 15.5–15.7, regular substitutions only):
## - At most SUBSTITUTIONS_PER_SET players come in per set.
## - A starter (one of the six that began the set) may leave once and come back
##   once, and only in place of the player who replaced them, so they return to
##   their own spot in the rotation.
## - A substitute may come in once per set, only for a starter who hasn't left
##   yet, and may only be replaced by that same starter.
## - Liberos are never part of a regular substitution.
##
## validate_substitution() returns a reason string, "" when legal, so callers
## (the UI, the AI, tests) can show why. M6 extends it with libero and rotation
## checks; exceptional (injury) substitutions are not modelled yet.

## Per-set limits. F8's RulesProfile will supply these per competition.
const SUBSTITUTIONS_PER_SET := 6
const TIMEOUTS_PER_SET := 2

var set_number: int = 1
var substitutions_used: int = 0
var timeouts_used: int = 0
## Athlete keys of the six that started the set.
var starters: Array[String] = []
## Starter key <-> substitute key, both ways, once they have been paired.
var partner: Dictionary = {}
## Starter keys that have left the court this set, and those that came back.
var starters_left: Dictionary = {}
var starters_returned: Dictionary = {}
## Substitute keys that have come on this set.
var substitutes_entered: Dictionary = {}

func _init(_set_number: int = 1, starting_six: Array[AthleteStats] = []) -> void:
	set_number = _set_number
	for athlete in starting_six:
		starters.append(MatchStatsRecorder.athlete_key(athlete))

func substitutions_left() -> int:
	return SUBSTITUTIONS_PER_SET - substitutions_used

func timeouts_left() -> int:
	return TIMEOUTS_PER_SET - timeouts_used

func is_starter(key: String) -> bool:
	return starters.has(key)

## Why `incoming` may not replace `outgoing` right now, or "" if it may. Takes the
## rosters rather than TeamMatchData so a multi-player command can be checked
## against copies, one swap after another.
func validate_substitution(court: Array[AthleteStats], bench: Array[AthleteStats], liberos: Array[AthleteStats],
		outgoing: AthleteStats, incoming: AthleteStats) -> String:
	if outgoing == null or incoming == null:
		return "unknown player"
	if substitutions_left() <= 0:
		return "no substitutions left this set"
	if not court.has(outgoing):
		return "%s is not on court" % _name(outgoing)
	if court.has(incoming):
		return "%s is already on court" % _name(incoming)
	if not bench.has(incoming):
		return "%s is not on the bench" % _name(incoming)
	if liberos.has(outgoing) or liberos.has(incoming):
		return "liberos are replaced by libero changes, not substitutions"

	var out_key := MatchStatsRecorder.athlete_key(outgoing)
	var in_key := MatchStatsRecorder.athlete_key(incoming)
	if is_starter(out_key):
		if starters_left.has(out_key):
			return "%s has already been substituted this set" % _name(outgoing)
		if is_starter(in_key):
			# Only possible for a starter who left and whose substitute is the one going off.
			return "%s can only return for the player who replaced them" % _name(incoming)
		if substitutes_entered.has(in_key):
			return "%s has already come on this set" % _name(incoming)
		return ""

	# Outgoing is a substitute: only their starter may replace them.
	var expected: String = str(partner.get(out_key, ""))
	if in_key != expected:
		return "%s can only be replaced by the starter they replaced" % _name(outgoing)
	if starters_returned.has(in_key):
		return "%s has already returned this set" % _name(incoming)
	return ""

## Records a substitution that validate_substitution() accepted.
func record_substitution(outgoing: AthleteStats, incoming: AthleteStats) -> void:
	var out_key := MatchStatsRecorder.athlete_key(outgoing)
	var in_key := MatchStatsRecorder.athlete_key(incoming)
	substitutions_used += 1
	if is_starter(out_key):
		starters_left[out_key] = true
		substitutes_entered[in_key] = true
		partner[out_key] = in_key
		partner[in_key] = out_key
	else:
		starters_returned[in_key] = true

func validate_timeout() -> String:
	if timeouts_left() <= 0:
		return "no timeouts left this set"
	return ""

func record_timeout() -> void:
	timeouts_used += 1

func copy() -> TeamSetLedger:
	var other := TeamSetLedger.new(set_number)
	other.substitutions_used = substitutions_used
	other.timeouts_used = timeouts_used
	other.starters = starters.duplicate()
	other.partner = partner.duplicate()
	other.starters_left = starters_left.duplicate()
	other.starters_returned = starters_returned.duplicate()
	other.substitutes_entered = substitutes_entered.duplicate()
	return other

static func _name(athlete: AthleteStats) -> String:
	return "%s %s" % [athlete.firstName, athlete.lastName]
