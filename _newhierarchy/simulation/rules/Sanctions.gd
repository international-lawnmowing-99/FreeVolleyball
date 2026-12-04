extends RefCounted
class_name Sanctions

## Misconduct, delays and the referee's sanction scale (rules 16 and 21, P6).
##
## Very occasionally a player loses their temper: more often when hot-headed (the hidden
## `AthleteData.temperament`), late in a close set and during a long run against. What
## they did (the conduct) is drawn, and the FIVB scale turns it into a sanction, heavier
## for a team member who has already been sanctioned in the match (21.4.2):
##
## - minor misconduct (21.1): a verbal warning to the team, then a misconduct warning
##   (yellow card) for any later one; recorded, no sanction;
## - rude conduct (21.2.1): a penalty, a point and service to the opponents;
## - offensive conduct (21.2.2): expulsion for the rest of the set;
## - aggression (21.2.3): disqualification for the rest of the match.
##
## Delays (16) are the team's: the first is a delay warning, every later one a delay
## penalty. They come from temperament too (slow back to court) and from requests the
## command queue rejects at the decision point (an illegal substitution, 16.1.3; any other
## improper request after the first, 15.11).
##
## Everything here is pure: the match supplies the records and the random numbers.

const MINOR := "minor_misconduct"
const RUDE := "rude_conduct"
const OFFENSIVE := "offensive_conduct"
const AGGRESSION := "aggression"
const DELAY := "delay"
const CONDUCTS: Array[String] = [MINOR, DELAY, RUDE, OFFENSIVE, AGGRESSION]

const VERBAL_WARNING := "verbal_warning"
const MISCONDUCT_WARNING := "misconduct_warning"
const PENALTY := "penalty"
const EXPULSION := "expulsion"
const DISQUALIFICATION := "disqualification"
const DELAY_WARNING := "delay_warning"
const DELAY_PENALTY := "delay_penalty"
## The scale from the lightest sanction that costs anything to the heaviest (21.3).
const SCALE: Array[String] = [PENALTY, EXPULSION, DISQUALIFICATION]

const RULES := {
	VERBAL_WARNING: "21.1", MISCONDUCT_WARNING: "21.1", PENALTY: "21.2.1", EXPULSION: "21.2.2",
	DISQUALIFICATION: "21.2.3", DELAY_WARNING: "16.2.1", DELAY_PENALTY: "16.2.2",
}

## Chance per court player per decision point at temperament 0.5 with no pressure and no
## run against, and how pressure and a run against raise it. Temperament counts steeply
## (cubed about 0.5): a calm player almost never blows up. First guesses, for P3: over 30
## seeded full matches they gave 7 sanctions (4 verbal warnings, a delay warning, a
## penalty and a delay penalty), so each one is a talking point.
const OUTBURST_BASE: float = 0.00005
const PRESSURE_WEIGHT: float = 4.0
const RUN_WEIGHT: float = 0.4
const RUN_CAP: int = 6
## Relative weights of what an outburst is, at temperament 0.5. The severe ones scale
## with (0.5 + temperament).
const CONDUCT_WEIGHTS := {MINOR: 0.6, DELAY: 0.15, RUDE: 0.18, OFFENSIVE: 0.06, AGGRESSION: 0.01}

## Being stuffed repeatedly (the GDD's trigger): each kill block a hitter has run into in
## the last STUFF_WINDOW rallies after the first adds STUFF_WEIGHT, up to STUFF_CAP of them.
## First guesses, like the rest.
## A bench player's share of a court player's outburst chance (same temper and score).
const BENCH_SHARE: float = 0.3
const STUFF_WEIGHT: float = 1.5
const STUFF_CAP: int = 3
const STUFF_WINDOW: int = 8

## The chance a member with `temperament` loses their temper before a rally: score
## `pressure` (0-1), the opponents' run against their team, and (players only) how often
## they have just been stuffed.
static func outburst_chance(temperament: float, pressure: float, run_against: int, stuffed: int = 0) -> float:
	var temper: float = pow(clampf(temperament, 0.0, 1.0) / 0.5, 3.0)
	return OUTBURST_BASE * temper * (1.0 + PRESSURE_WEIGHT * clampf(pressure, 0.0, 1.0)
		+ RUN_WEIGHT * float(mini(run_against, RUN_CAP)) + STUFF_WEIGHT * float(clampi(stuffed - 1, 0, STUFF_CAP)))

static func draw_conduct(rng: RandomNumberGenerator, temperament: float) -> String:
	var severe: float = 0.5 + clampf(temperament, 0.0, 1.0)
	var weights := {}
	var total: float = 0.0
	for conduct in CONDUCTS:
		var weight: float = float(CONDUCT_WEIGHTS[conduct]) * (severe if conduct in [RUDE, OFFENSIVE, AGGRESSION] else 1.0)
		weights[conduct] = weight
		total += weight
	var roll: float = rng.randf() * total
	for conduct in CONDUCTS:
		roll -= float(weights[conduct])
		if roll < 0.0:
			return conduct
	return MINOR

## The sanction for `conduct` by `member` (an athlete key, or "" for the team), updating
## the team's record: {"minor": int, "delays": int, "members": {key: highest sanction}}.
static func sanction_for(conduct: String, member: String, record: Dictionary) -> String:
	match conduct:
		MINOR:
			record["minor"] = int(record.get("minor", 0)) + 1
			return VERBAL_WARNING if int(record["minor"]) == 1 else MISCONDUCT_WARNING
		DELAY:
			record["delays"] = int(record.get("delays", 0)) + 1
			return DELAY_WARNING if int(record["delays"]) == 1 else DELAY_PENALTY
	var base: int = {RUDE: 0, OFFENSIVE: 1, AGGRESSION: 2}.get(conduct, 0)
	var members: Dictionary = record.get("members", {})
	record["members"] = members
	var level: int = base
	if members.has(member):
		# A repeat by the same member is sanctioned more heavily than before (21.4.2).
		level = maxi(base, SCALE.find(str(members[member])) + 1)
	level = mini(level, SCALE.size() - 1)
	members[member] = SCALE[level]
	return SCALE[level]

## Whether the sanction gives the opponents a point and the service.
static func costs_a_point(sanction: String) -> bool:
	return sanction == PENALTY or sanction == DELAY_PENALTY

## The removal reason (ForcedRemoval) a sanction calls for, or "".
static func removal_for(sanction: String) -> String:
	if sanction == EXPULSION or sanction == DISQUALIFICATION:
		return sanction
	return ""
