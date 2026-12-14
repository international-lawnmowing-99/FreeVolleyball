class_name MovementModel
extends RefCounted

## How players move (M12 change 2, docs/movement-review.md): one model for the movement
## planner and for every reach the engine judges (a first contact, a hitter adjusting to the
## set, a blocker moving along the net, a hitter's approach), so that a contact the engine
## allows is one the replay can show.
##
## Agreed with the user (2026-12-03):
## - A player reacts first: REACTION_BASE, plus up to REACTION_POOR_READER for a poor
##   reader (0.2–0.3 s), plus REACTION_UNREADABLE for a ball they can't read.
## - Then they accelerate at ACCELERATION up to their top speed (`AthleteData.speed`).
## - Footwork: a short move is a shuffle, facing the ball, at SHUFFLE_SHARE of top speed; a
##   longer one is a turn (TURN_TIME) and a run at full speed. The faster of the two counts,
##   so the switch falls where running starts to pay (about 2–2.5 m).
## - A lunge or dive reaches LUNGE_REACH further, at a cost to the touch (the engine reads
##   `lunge_share`).
## Players arrive early and wait where they can (the planner's choice, not this model's).
##
## Momentum and commitment (M14): a player told to go somewhere new carries on with what they
## were doing through their reaction, and can't change anything while in the air: they come
## down, take LANDING_RECOVERY to get balanced, then move. One already moving that way
## (within about 45°) carries their speed on; one moving any other way first brakes to a
## stop at ACCELERATION, sliding on meanwhile, then sets off from standing.

const ACCELERATION: float = 10.0
const REACTION_BASE: float = 0.2
const REACTION_POOR_READER: float = 0.1
const REACTION_UNREADABLE: float = 0.25
const SHUFFLE_SHARE: float = 0.55
const TURN_TIME: float = 0.15
const LUNGE_REACH: float = 1.6
const DEFAULT_SPEED: float = 6.0
const LANDING_RECOVERY: float = 0.2
## Cosine of the widest turn a moving player makes without braking first.
const CARRY_ON_COSINE: float = 0.7
## Below this speed (m/s) a player counts as standing.
const STANDING_SPEED: float = 0.3

static func top_speed(athlete: AthleteData) -> float:
	return float(athlete.speed) if athlete != null and athlete.speed > 0.0 else DEFAULT_SPEED

## Seconds before the player moves: longer for a poor reader and an unreadable ball.
static func reaction_time(athlete: AthleteData, readability: float = 1.0) -> float:
	var read: float = clampf(float(athlete.game_read), 0.0, 1.0) if athlete != null else 0.5
	return REACTION_BASE + REACTION_POOR_READER * (1.0 - read) \
		+ REACTION_UNREADABLE * (1.0 - clampf(readability, 0.0, 1.0))

## "shuffle" or "run": the faster way to cover `distance`.
static func footwork(athlete: AthleteData, distance: float) -> String:
	return "shuffle" if shuffle_time(athlete, distance) <= run_time(athlete, distance) else "run"

## Seconds to cover `distance` from standing, once moving (no reaction), by the faster
## footwork.
static func cover_time(athlete: AthleteData, distance: float) -> float:
	return minf(shuffle_time(athlete, distance), run_time(athlete, distance))

## Metres covered from standing in `time` once moving (no reaction), by the faster footwork.
static func distance_in(athlete: AthleteData, time: float) -> float:
	if time <= 0.0:
		return 0.0
	var shuffle: float = _accelerated(top_speed(athlete) * SHUFFLE_SHARE, time)
	var run: float = _accelerated(top_speed(athlete), time - TURN_TIME)
	return maxf(shuffle, run)

## Metres covered in `time` once moving while still facing the play: shuffling only (a
## blocker along the net, who can't turn their back on it).
static func shuffle_distance_in(athlete: AthleteData, time: float) -> float:
	return _accelerated(top_speed(athlete) * SHUFFLE_SHARE, time)

## How far from where they stand a player can play a ball that arrives in `time`: react,
## move, then lunge.
static func reach_in(athlete: AthleteData, time: float, readability: float = 1.0) -> float:
	return distance_in(athlete, time - reaction_time(athlete, readability)) + LUNGE_REACH

## How much of the lunge a ball `distance` away, arriving in `time`, needs: 0 when they get
## there on their feet, 1 at the full lunge (or beyond it).
static func lunge_share(athlete: AthleteData, distance: float, time: float, readability: float = 1.0) -> float:
	var on_feet: float = distance_in(athlete, time - reaction_time(athlete, readability))
	return clampf((distance - on_feet) / LUNGE_REACH, 0.0, 1.0)

## Metres covered towards a goal `distance` away after `elapsed` seconds of moving (no
## reaction), with the footwork for that distance; never past the goal.
static func covered_after(athlete: AthleteData, distance: float, elapsed: float) -> float:
	if elapsed <= 0.0:
		return 0.0
	return covered_with(athlete, distance, elapsed, footwork(athlete, distance) == "shuffle")

## covered_after with the footwork already known (`shuffles`: footwork() is "shuffle"), for
## a caller that has worked it out (P2).
static func covered_with(athlete: AthleteData, distance: float, elapsed: float, shuffles: bool) -> float:
	if elapsed <= 0.0:
		return 0.0
	var covered: float
	if shuffles:
		covered = _accelerated(top_speed(athlete) * SHUFFLE_SHARE, elapsed)
	else:
		covered = _accelerated(top_speed(athlete), elapsed - TURN_TIME)
	return minf(covered, distance)

## A whole ground move at once, for the movement planner (P2: it plans one for every player
## at nearly every contact, and asking reaction_time, shuffle_time, run_time and
## covered_with in turn worked out the top speed four times). For a goal `distance` away
## and a window of `elapsed` seconds, with a reaction first if `react` (and the move is more
## than a millimetre): [reaction, seconds to arrive including the reaction (0 for no
## move), metres covered in the window, 1.0 if the footwork is a shuffle else 0.0]. The
## same numbers, to the bit, as those functions give.
static func ground_move(athlete: AthleteData, distance: float, elapsed: float, react: bool) -> PackedFloat64Array:
	var moves: bool = distance > 0.001
	var reaction: float = reaction_time(athlete) if moves and react else 0.0
	var speed: float = top_speed(athlete)
	var shuffle_time: float = _time_for(speed * SHUFFLE_SHARE, distance)
	var run_time: float = TURN_TIME + _time_for(speed, distance) if distance > 0.0 else 0.0
	var shuffles: bool = shuffle_time <= run_time
	var travel_time: float = reaction + minf(shuffle_time, run_time) if moves else 0.0
	var moving: float = elapsed - reaction
	var travelled: float = 0.0
	if moving > 0.0:
		if shuffles:
			travelled = minf(_accelerated(speed * SHUFFLE_SHARE, moving), distance)
		else:
			travelled = minf(_accelerated(speed, moving - TURN_TIME), distance)
	return PackedFloat64Array([reaction, travel_time, travelled, 1.0 if shuffles else 0.0])

## Metres covered towards a goal `distance` away after `elapsed` seconds of running,
## starting at `initial_speed` already in that direction (M14: no turn, no reaction).
static func carried_after(athlete: AthleteData, initial_speed: float, distance: float, elapsed: float) -> float:
	if elapsed <= 0.0:
		return 0.0
	var speed: float = top_speed(athlete)
	var u: float = clampf(initial_speed, 0.0, speed)
	var to_top: float = (speed - u) / ACCELERATION
	var covered: float
	if elapsed <= to_top:
		covered = u * elapsed + 0.5 * ACCELERATION * elapsed * elapsed
	else:
		covered = u * to_top + 0.5 * ACCELERATION * to_top * to_top + speed * (elapsed - to_top)
	return minf(covered, distance)

## Seconds to cover `distance` running, starting at `initial_speed` in that direction.
static func carried_time(athlete: AthleteData, initial_speed: float, distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	var speed: float = top_speed(athlete)
	var u: float = clampf(initial_speed, 0.0, speed)
	var to_top: float = (speed - u) / ACCELERATION
	var during: float = u * to_top + 0.5 * ACCELERATION * to_top * to_top
	if distance <= during:
		return (-u + sqrt(u * u + 2.0 * ACCELERATION * distance)) / ACCELERATION
	return to_top + (distance - during) / speed

## M14: whether a player going at `speed` with `along` of it towards their new goal keeps
## going (a turn of up to about 45°) rather than braking to a stop first.
static func carries_on(speed: float, along: float) -> bool:
	return speed >= STANDING_SPEED and along >= CARRY_ON_COSINE * speed

## M14: reach_in for a player who isn't standing ready: going at `speed` with `along` of it
## towards the ball, and unable to change anything for `busy` seconds (in the air, plus
## LANDING_RECOVERY). The same rules the planner moves them by: they react (or come down)
## first, then carry their speed on, or brake to a stop and set off from standing.
static func reach_moving(athlete: AthleteData, time: float, readability: float, speed: float, along: float, busy: float) -> float:
	var free_after: float = maxf(reaction_time(athlete, readability), busy)
	var moving: float = time - free_after
	if speed < STANDING_SPEED:
		return distance_in(athlete, moving) + LUNGE_REACH
	if carries_on(speed, along):
		return carried_after(athlete, along, INF, moving) + LUNGE_REACH
	var brake: float = braking_time(speed)
	var slide: float = braking_distance(speed) * along / speed
	return maxf(distance_in(athlete, moving - brake) + slide, 0.0) + LUNGE_REACH

## Seconds to stop from `speed`, and the metres slid meanwhile.
static func braking_time(speed: float) -> float:
	return maxf(speed, 0.0) / ACCELERATION

static func braking_distance(speed: float) -> float:
	return maxf(speed, 0.0) * maxf(speed, 0.0) / (2.0 * ACCELERATION)

# --- internals ---------------------------------------------------------------

## Distance from standing after `time` accelerating at ACCELERATION up to `speed`.
static func _accelerated(speed: float, time: float) -> float:
	if time <= 0.0:
		return 0.0
	var to_top: float = speed / ACCELERATION
	if time <= to_top:
		return 0.5 * ACCELERATION * time * time
	return 0.5 * speed * to_top + speed * (time - to_top)

## Time from standing to cover `distance` accelerating up to `speed`.
static func _time_for(speed: float, distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	var to_top: float = speed / ACCELERATION
	var during: float = 0.5 * speed * to_top
	if distance <= during:
		return sqrt(2.0 * distance / ACCELERATION)
	return to_top + (distance - during) / speed

static func shuffle_time(athlete: AthleteData, distance: float) -> float:
	return _time_for(top_speed(athlete) * SHUFFLE_SHARE, distance)

static func run_time(athlete: AthleteData, distance: float) -> float:
	return TURN_TIME + _time_for(top_speed(athlete), distance) if distance > 0.0 else 0.0
