class_name ReceiverCall
extends RefCounted

## Who takes a serve when it comes between two receivers (M3c). Pure static: the engine
## passes the receivers the role resolver allows for the landing spot
## (`TeamReceiveStrategy.receiver_candidates_for_ball`) and its injected RNG.
##
## A serve well inside one receiver's area is theirs: no call is needed. A serve in the
## seam, where the two nearest receivers are about equally far, needs a call. Each of the
## two judges "mine or yours" from their own read of the distances, off by an amount that
## shrinks with game_read. If their calls agree (one says mine, the other yours), that
## player takes it. If they clash (both "mine", or both "yours"), talking can still sort
## it out: the chance grows with communication and familiarity, and then the nearer
## player takes it. If it isn't sorted out, both going for it is a collision (one of them
## plays it, much harder), and both leaving it lets it land.
##
## Communication and familiarity have no data yet (familiarity is A2b; there is no
## communication rating until F4), so the engine passes NEUTRAL for both.

const CLEAN := "clean"
const CALLED := "called"
const SORTED := "sorted_out"
const COLLISION := "collision"
const BOTH_LEAVE := "both_leave"

## Two receivers this close in distance to the ball (metres) are in each other's seam.
const SEAM_WIDTH: float = 1.2
## A player's misjudgement of the two distances (standard deviation, metres): the best
## reader (game_read 1) to the worst.
const MISREAD_BEST: float = 0.15
const MISREAD_SPREAD: float = 0.6
## Chance a clash is sorted out by talking, from communication and familiarity (0..1).
## M10b: raised from 0.35, at which about one serve in thirty dropped between two receivers
## who both left it (real teams lose a serve in the seam perhaps one time in a hundred).
const SORT_BASE: float = 0.55
const SORT_PER_COMMUNICATION: float = 0.35
const SORT_PER_FAMILIARITY: float = 0.25
const MAX_SORT_CHANCE: float = 0.95
const NEUTRAL: float = 0.5
## How much harder the pass is for the player who wins a collision.
const COLLISION_DIFFICULTY: float = 0.35

## `candidates`: [{"athlete": AthleteData, "distance": float}, ...] in any order.
## Returns {"taker": AthleteData or null, "call": CLEAN | CALLED | SORTED | COLLISION |
## BOTH_LEAVE, "contested": [the two receivers in the seam], "extra_difficulty": float}.
## `rows` (RallyState.trace_rows) gets the reads and rolls as text.
static func resolve(candidates: Array, rng: RandomNumberGenerator, communication: float = NEUTRAL, familiarity: float = NEUTRAL,
		rows: Variant = null) -> Dictionary:
	var sorted: Array = candidates.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	if sorted.is_empty():
		return {"taker": null, "call": CLEAN, "contested": [], "extra_difficulty": 0.0}
	var nearest: Dictionary = sorted[0]
	if sorted.size() < 2 or float(sorted[1]["distance"]) - float(nearest["distance"]) >= SEAM_WIDTH:
		return {"taker": nearest["athlete"], "call": CLEAN, "contested": [], "extra_difficulty": 0.0}

	var other: Dictionary = sorted[1]
	var contested: Array = [nearest["athlete"], other["athlete"]]
	var nearest_says_mine: bool = _says_mine(nearest, other, rng, rows)
	var other_says_mine: bool = _says_mine(other, nearest, rng, rows)
	if nearest_says_mine != other_says_mine:
		var caller: AthleteData = nearest["athlete"] if nearest_says_mine else other["athlete"]
		return {"taker": caller, "call": CALLED, "contested": contested, "extra_difficulty": 0.0}
	var sort_roll: float = rng.randf()
	if rows != null:
		rows.append("their calls clash; talking sorts it out? " + RallyTrace.against(sort_roll, sort_chance(communication, familiarity)))
	if sort_roll < sort_chance(communication, familiarity):
		return {"taker": nearest["athlete"], "call": SORTED, "contested": contested, "extra_difficulty": 0.0}
	if nearest_says_mine:
		# Both go for it: whoever gets there first plays it, nearer more often.
		var near_share: float = float(other["distance"]) / maxf(float(nearest["distance"]) + float(other["distance"]), 0.01)
		var taker_roll: float = rng.randf()
		if rows != null:
			rows.append("they collide; the nearer one plays it? " + RallyTrace.against(taker_roll, near_share))
		var taker: AthleteData = nearest["athlete"] if taker_roll < near_share else other["athlete"]
		return {"taker": taker, "call": COLLISION, "contested": contested, "extra_difficulty": COLLISION_DIFFICULTY}
	return {"taker": null, "call": BOTH_LEAVE, "contested": contested, "extra_difficulty": 0.0}

static func sort_chance(communication: float, familiarity: float) -> float:
	return clampf(
		SORT_BASE + SORT_PER_COMMUNICATION * clampf(communication, 0.0, 1.0) + SORT_PER_FAMILIARITY * clampf(familiarity, 0.0, 1.0),
		0.0, MAX_SORT_CHANCE)

## A receiver's own call: their read of the two distances, each off by their misjudgement.
static func _says_mine(me: Dictionary, teammate: Dictionary, rng: RandomNumberGenerator, rows: Variant = null) -> bool:
	var athlete: AthleteData = me["athlete"]
	var read: float = clampf(float(athlete.game_read), 0.0, 1.0) if athlete != null else 0.5
	var misread: float = MISREAD_BEST + MISREAD_SPREAD * (1.0 - read)
	var mine: float = float(me["distance"]) + rng.randfn(0.0, misread)
	var theirs: float = float(teammate["distance"]) + rng.randfn(0.0, misread)
	if rows != null:
		rows.append("%s calls \"%s\": reads %.2f m for themselves (really %.2f) and %.2f m for %s (really %.2f)" % [RallyTrace.name_of(athlete),
			"mine" if mine <= theirs else "yours", mine, float(me["distance"]), theirs, RallyTrace.name_of(teammate["athlete"]), float(teammate["distance"])])
	return mine <= theirs
