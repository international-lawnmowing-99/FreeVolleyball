class_name MatchInjuries
extends RefCounted

## Injuries during a match (A3b, decision 72; the model is InjuryModel's, docs/injuries.md).
## Before each point each athlete on court has a roll on the match's own injury generator
## (MatchSimulation.injury_rng, seeded from the match's seed), so a match in which nobody is
## hurt plays exactly as it would without them. The roll is compared with InjuryModel's
## chance per point (brittleness, and tiredness in this match), shared out over what the
## athlete did in the point: landings near the net (attacks and blocks, M6b) and dives carry
## more of it than the rest of the point, and the shares are scaled so that an average point
## carries the model's chance (the total is unchanged).
##
## An injury of SERIOUS_DAYS or more stops the rally, which is replayed (rule 17.1.1), and the
## player leaves through M7d's chain (ForcedRemoval), with no recovery: an injury that keeps
## him out for days doesn't pass in three minutes. A lesser one (a knock of a day or two) is
## played through. Either way the injury and its days go with the result into the career
## (Injuries.start) and he misses what he would have.
##
## The quick model (no points) rolls once a match per athlete instead (`match_chance`).

## An attack hit within this distance of the net, or a block, ends in a landing near it.
const NET_ZONE := 2.0
## A pass at this share of the full lunge or more (MovementModel) is a dive.
const DIVE_LUNGE := 0.5
## How the chance of a point is shared out: what an average point's net landings carry, its
## dives, and the rest (moving, jumping away from the net). They add up to 1. First guesses.
const NET_SHARE := 0.35
const DIVE_SHARE := 0.25
const REST_SHARE := 0.4
## An athlete's average net landings and dives per point on court (measured over seeded
## matches, 2026-12-12; `the_total_rate_holds` checks the total stays the model's).
const MEAN_NET_LANDINGS := 0.126
const MEAN_DIVES := 0.054
## Days out from which an injury stops the rally and the player off (a first guess: the
## 1–2 day knocks, about half of all injuries, are played through).
const SERIOUS_DAYS := 3
## A point on court, rally and break, for injuries per hour (MatchConditionTracker's).
const SECONDS_PER_POINT := MatchConditionTracker.BENCH_SECONDS_PER_RALLY
## The quick model's in-match tiredness (docs/injuries.md held it at a typical 0.25).
const QUICK_MATCH_TIREDNESS := 0.25

const DURING_NET := "landing at the net"
const DURING_DIVE := "diving"
const DURING_PLAY := "in play"

## What each athlete did in `rally` that counts: athlete key -> {"net": landings near the
## net, "dives": dives}. Reads the rally's record only.
static func exposure(rally: RallyState) -> Dictionary:
	var found := {}
	if rally == null or rally.event_log == null:
		return found
	for outcome in rally.event_log.events:
		var action := str(outcome.metadata.get("action", ""))
		match action:
			"spike":
				var contact: Vector3 = VectorData.from_dict(outcome.metadata.get("flight_origin", {}), Vector3(99.0, 0.0, 0.0))
				if outcome.actor != null and absf(contact.x) < NET_ZONE:
					_add(found, MatchStatsRecorder.athlete_key(outcome.actor), "net")
			"block":
				for id in outcome.metadata.get("blocker_ids", []):
					_add(found, str(id), "net")
			"receive", "dig":
				if outcome.actor != null and float(outcome.metadata.get("lunge", 0.0)) >= DIVE_LUNGE:
					_add(found, MatchStatsRecorder.athlete_key(outcome.actor), "dives")
	return found

static func _add(found: Dictionary, key: String, what: String) -> void:
	if key.is_empty():
		return
	if not found.has(key):
		found[key] = {"net": 0, "dives": 0}
	found[key][what] = int(found[key][what]) + 1

## The parts of a point's chance (each times the model's chance per point) for an athlete
## with `net` landings near the net and `dives` dives: {"net", "dives", "rest"}. They average
## 1 over an average point.
static func parts(net: int, dives: int) -> Dictionary:
	return {"net": NET_SHARE * float(net) / MEAN_NET_LANDINGS, "dives": DIVE_SHARE * float(dives) / MEAN_DIVES,
		"rest": REST_SHARE}

static func weight(net: int, dives: int) -> float:
	var p := parts(net, dives)
	return float(p["net"]) + float(p["dives"]) + float(p["rest"])

## The chance of an injury in a point for `athlete` (brittleness -1, never drawn, counts as
## average), `jump_capacity` left in this match, before the point's weight; a niggle (A3.1)
## raises it.
static func point_chance(athlete: AthleteData, jump_capacity: float) -> float:
	var brittleness := athlete.brittleness if athlete.brittleness >= 0.0 else InjuryModel.AVERAGE
	return InjuryModel.chance(InjuryModel.BASE_PER_POINT,
		InjuryModel.effective(brittleness, 0.0, InjuryModel.match_term(jump_capacity))) * InjuryModel.niggle_factor(athlete)

## What he was doing when it happened, drawn by the parts' weight from `pick` (0–1).
static func during(net: int, dives: int, pick: float) -> String:
	var p := parts(net, dives)
	var total := float(p["net"]) + float(p["dives"]) + float(p["rest"])
	var at := pick * total
	if at < float(p["net"]):
		return DURING_NET
	if at < float(p["net"]) + float(p["dives"]):
		return DURING_DIVE
	return DURING_PLAY

## The quick model's chance for a whole match of `points` points: 1 − (1 − p)^points, with p
## the point's chance at brittleness × (1 + 0.5 × week + 0.25 × QUICK_MATCH_TIREDNESS).
static func match_chance(athlete: AthleteData, day: int, points: int) -> float:
	var effective := InjuryModel.effective(maxf(athlete.brittleness, 0.0), InjuryModel.week_on(athlete, day), QUICK_MATCH_TIREDNESS) \
		* InjuryModel.niggle_factor(athlete)
	var per_point := minf(InjuryModel.chance(InjuryModel.BASE_PER_POINT, effective), 1.0)
	return 1.0 - pow(1.0 - per_point, float(points))
