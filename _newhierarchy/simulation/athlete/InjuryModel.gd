class_name InjuryModel
extends RefCounted

## Brittleness and injuries as pure functions (A3, decisions 72 and 74; the formulae and
## their numbers are docs/injuries.md's). Brittleness is a visible 0–100 stat, 50 average,
## and the injury chance is proportional to it; age, major injuries and (for a while) load
## and tiredness raise it. Before each training session (and, with A3b, each point) there is
## a roll: an athlete who comes in under it is injured, and how far under sets the days out.
## The numbers are first guesses from research for P3 to tune (decision 64).
##
## `Injuries` applies this to a world day by day; everything here only reads its inputs, or
## changes the one athlete it is given.

# --- Brittleness --------------------------------------------------------------------------

const AVERAGE := 50.0
## At 17: normal around START_MEAN, kept within START_MIN..START_MAX.
const START_AGE := 17
const START_MEAN := 48.0
const START_SPREAD := 10.0
const START_MIN := 20.0
const START_MAX := 80.0
const MAX := 100.0
## The hidden ageing rate: log-normal around 1.
const AGEING_RATE_SPREAD := 0.35
## Age gain per year: nothing before GAIN_FROM, GAIN_STEADY a year to GAIN_RISES_AFTER, then
## GAIN_RISE more for each year after it.
const GAIN_FROM := 24
const GAIN_STEADY := 0.5
const GAIN_RISES_AFTER := 29
const GAIN_RISE := 0.25
## Major injuries (permanent, on return).
const MAJOR_DAYS := 29
const SEVERE_DAYS := 180
const MAJOR_BRITTLENESS := 6.0
const SEVERE_BRITTLENESS := 12.0

# --- Fatigue (temporary) ------------------------------------------------------------------

const WEEK_WEIGHT := 0.5
const MATCH_WEIGHT := 0.25
## A session's load; a match adds the share of its points played.
const SESSION_LOAD := 0.2
## Load fades by e^(−days / LOAD_FADE_DAYS).
const LOAD_FADE_DAYS := 7.0
## The usual load from five sessions a week.
const USUAL_SESSIONS_LOAD := 1.0
## In-match tiredness reaches 1 at this much jump capacity lost (JumpDecayModel).
const MATCH_TIREDNESS_SPAN := 0.15
## How quickly the usual share of a match follows the shares played (a moving average).
const MATCH_SHARE_MEMORY := 0.1

# --- The roll -----------------------------------------------------------------------------

const BASE_PER_POINT := 0.000044
const BASE_PER_SESSION := 0.004
## Days out by depth, interpolated on the logarithm of the days and rounded down (so 0–0.54
## gives 1–2 days, as the FIVB's split).
const DEPTHS: Array[float] = [0.0, 0.54, 0.76, 0.93, 0.979, 1.0]
const DAYS_OUT: Array[float] = [1.0, 3.0, 8.0, 29.0, 180.0, 365.0]

# --- Lasting damage (design choice) -------------------------------------------------------

const DAMAGED_FIELDS: Array[String] = ["vertical_jump", "speed", "stamina"]
const MAJOR_LOSS := Vector2(0.0, 0.02)
const SEVERE_LOSS := Vector2(0.02, 0.08)
const WORST_LOSS := Vector2(0.10, 0.20)
const WORST_SHARE := 0.1

## Names by days out (flavour only, a first guess).
const NAMES_MINOR: Array[String] = ["knock", "sprained ankle", "sore back", "bruised hand", "strained calf", "jarred finger"]
const NAMES_MEDIUM: Array[String] = ["sprained ankle", "hamstring strain", "shoulder strain", "patellar tendinitis", "back spasm"]
const NAMES_MAJOR: Array[String] = ["torn calf", "stress fracture", "torn ankle ligaments", "shoulder injury", "knee injury"]
const NAMES_SEVERE: Array[String] = ["knee ligament (ACL) tear", "ruptured Achilles tendon", "shoulder reconstruction"]

## Age gain for the year the athlete spends at `age` (applied at that year's end): +3 by 30,
## +9 by 35 and +16 by 38 at the average rate.
static func gain(age: int) -> float:
	if age < GAIN_FROM:
		return 0.0
	if age <= GAIN_RISES_AFTER:
		return GAIN_STEADY
	return GAIN_STEADY + GAIN_RISE * (age - GAIN_RISES_AFTER)

## Draws `athlete`'s brittleness and hidden ageing rate from an RNG seeded by his id (so
## generation's shared stream is untouched and an old save draws the same numbers every
## time), aged to `age` as if he had aged from 17 at that rate.
static func draw(athlete: AthleteData, age: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([athlete.athlete_id, "brittleness"])
	var value := clampf(rng.randfn(START_MEAN, START_SPREAD), START_MIN, START_MAX)
	athlete.brittleness_ageing_rate = exp(rng.randfn(0.0, AGEING_RATE_SPREAD))
	for year_age in range(START_AGE, age):
		value += gain(year_age) * athlete.brittleness_ageing_rate
	athlete.brittleness = minf(value, MAX)

## Draws brittleness if the athlete has none yet (a save from before A3).
static func ensure(athlete: AthleteData, age: int) -> void:
	if athlete.brittleness < 0.0:
		draw(athlete, age)

## A year end: the year spent at `age` adds its gain at the athlete's own rate. Returns it.
static func age_one_year(athlete: AthleteData, age: int) -> float:
	var added := minf(gain(age) * athlete.brittleness_ageing_rate, MAX - athlete.brittleness)
	if added > 0.0:
		athlete.brittleness += added
		athlete.brittleness_changes.append({"reason": "age", "amount": added})
	return added

## `effective = brittleness × (1 + 0.5 × week + 0.25 × match)`.
static func effective(brittleness: float, week: float, match_tiredness: float = 0.0) -> float:
	return brittleness * (1.0 + WEEK_WEIGHT * week + MATCH_WEIGHT * match_tiredness)

## How far the recent load is above the usual, 0–1.
static func week_term(load: float, usual: float) -> float:
	return clampf(load / maxf(usual, 0.001) - 1.0, 0.0, 1.0)

## Tiredness in this match from the jump capacity left (JumpDecayModel), 0–1.
static func match_term(jump_capacity: float) -> float:
	return clampf((1.0 - jump_capacity) / MATCH_TIREDNESS_SPAN, 0.0, 1.0)

## The chance of an injury in one point or session.
static func chance(base: float, effective_brittleness: float) -> float:
	return base * effective_brittleness / AVERAGE

## How far under the chance `roll` came, 0–1, or -1 when it didn't (no injury).
static func depth(roll: float, injury_chance: float) -> float:
	if roll >= injury_chance or injury_chance <= 0.0:
		return -1.0
	return 1.0 - roll / injury_chance

## The days out for an injury of `injury_depth`, along the curve.
static func days_out(injury_depth: float) -> int:
	var d := clampf(injury_depth, 0.0, 1.0)
	for i in range(DEPTHS.size() - 1):
		if d <= DEPTHS[i + 1]:
			var t := (d - DEPTHS[i]) / (DEPTHS[i + 1] - DEPTHS[i])
			return maxi(floori(exp(lerpf(log(DAYS_OUT[i]), log(DAYS_OUT[i + 1]), t)) + 1e-9), 1)
	return int(DAYS_OUT[DAYS_OUT.size() - 1])

## Permanent brittleness a major injury adds on return (0 for a minor one).
static func brittleness_for(days: int) -> float:
	if days >= SEVERE_DAYS:
		return SEVERE_BRITTLENESS
	if days >= MAJOR_DAYS:
		return MAJOR_BRITTLENESS
	return 0.0

## The lasting loss of a major injury: a share of each of jump, speed and stamina, each
## rolled separately ({} for a minor one).
static func lasting_damage(days: int, rng: RandomNumberGenerator) -> Dictionary:
	if days < MAJOR_DAYS:
		return {}
	var band := MAJOR_LOSS
	if days >= SEVERE_DAYS:
		band = WORST_LOSS if rng.randf() < WORST_SHARE else SEVERE_LOSS
	var damage := {}
	for field in DAMAGED_FIELDS:
		damage[field] = rng.randf_range(band.x, band.y)
	return damage

## Takes `damage` (lasting_damage's) off the athlete for good; the jump's reaches move with it.
static func apply_damage(athlete: AthleteData, damage: Dictionary) -> void:
	if damage.has("vertical_jump"):
		var lost := athlete.vertical_jump * float(damage["vertical_jump"])
		athlete.vertical_jump -= lost
		athlete.spike_height -= lost
		athlete.block_height -= lost
		athlete.jump_set_height -= lost
	if damage.has("speed"):
		athlete.speed *= 1.0 - float(damage["speed"])
	if damage.has("stamina"):
		athlete.stamina *= 1.0 - float(damage["stamina"])

static func injury_name(days: int, rng: RandomNumberGenerator) -> String:
	var names := NAMES_MINOR
	if days >= SEVERE_DAYS:
		names = NAMES_SEVERE
	elif days >= MAJOR_DAYS:
		names = NAMES_MAJOR
	elif days >= 8:
		names = NAMES_MEDIUM
	return names[rng.randi_range(0, names.size() - 1)]

# --- Load ---------------------------------------------------------------------------------

## The athlete's recent load on `day` (faded since it was last added to).
static func load_on(athlete: AthleteData, day: int) -> float:
	if athlete.recent_load <= 0.0:
		return 0.0
	return athlete.recent_load * exp(-float(maxi(day - athlete.load_day, 0)) / LOAD_FADE_DAYS)

static func add_load(athlete: AthleteData, day: int, amount: float) -> void:
	athlete.recent_load = load_on(athlete, day) + amount
	athlete.load_day = day

## A match of his club: he played `share` of its points (0 on the bench). Adds the load
## and moves his usual share towards it.
static func add_match(athlete: AthleteData, day: int, share: float) -> void:
	if share > 0.0:
		add_load(athlete, day, share)
	if athlete.usual_match_share < 0.0:
		athlete.usual_match_share = share
	else:
		athlete.usual_match_share += MATCH_SHARE_MEMORY * (share - athlete.usual_match_share)

## Five sessions a week plus his usual share of a match.
static func usual_load(athlete: AthleteData) -> float:
	return USUAL_SESSIONS_LOAD + maxf(athlete.usual_match_share, 0.0)

static func week_on(athlete: AthleteData, day: int) -> float:
	return week_term(load_on(athlete, day), usual_load(athlete))

## Brittleness now, with the recent load (and `match_tiredness` in a match).
static func effective_on(athlete: AthleteData, day: int, match_tiredness: float = 0.0) -> float:
	return effective(maxf(athlete.brittleness, 0.0), week_on(athlete, day), match_tiredness) * niggle_factor(athlete)

# --- Niggles (A3.1, decision 81) ----------------------------------------------------------
# A minor injury he plays on with: lower jump and speed in matches, likelier to be hurt.
# All first guesses (decision 64).

## Injuries of at most this many days out become niggles (when he has none already).
const NIGGLE_MAX_DAYS := 2
## A niggle lasts this many days for each day out the injury would have cost.
const NIGGLE_DAYS_PER_DAY_OUT := 3
## Each match he plays while niggled adds this many days.
const NIGGLE_DAYS_PER_MATCH := 2
## In matches: shares of the vertical jump and of the speed lost while niggled.
const NIGGLE_JUMP_LOSS := 0.06
const NIGGLE_SPEED_LOSS := 0.05
## Effective brittleness is this many times higher while niggled.
const NIGGLE_BRITTLENESS := 1.5
## An AI club rests a niggled starter when the six without him is weaker by at most this
## share of his overall (a fit replacement near his level).
const NIGGLE_REST_MARGIN := 0.1

static func is_niggled(athlete: AthleteData) -> bool:
	return athlete.niggle_until > 0

static func niggle_factor(athlete: AthleteData) -> float:
	return NIGGLE_BRITTLENESS if athlete.niggle_until > 0 else 1.0

## How long a niggle from an injury of `days` out lasts.
static func niggle_days(days: int) -> int:
	return maxi(days, 1) * NIGGLE_DAYS_PER_DAY_OUT

## A niggled athlete's match ratings in `base` ({field: value}, MatchConditionTracker's
## fresh ratings): the jump and the reaches it carries lose NIGGLE_JUMP_LOSS of the jump,
## the speed NIGGLE_SPEED_LOSS. Touches only the dictionary.
static func apply_niggle(base: Dictionary) -> void:
	var lost := float(base[&"vertical_jump"]) * NIGGLE_JUMP_LOSS
	for field in [&"vertical_jump", &"spike_height", &"block_height", &"jump_set_height"]:
		if base.has(field):
			base[field] = float(base[field]) - lost
	base[&"speed"] = float(base[&"speed"]) * (1.0 - NIGGLE_SPEED_LOSS)

## A copy of a niggled athlete with his match ratings (for the quick model), or the athlete.
static func match_copy(athlete: AthleteData) -> AthleteData:
	if athlete.niggle_until <= 0:
		return athlete
	var copy := athlete.duplicate() as AthleteData
	var base := {&"vertical_jump": copy.vertical_jump, &"spike_height": copy.spike_height, &"block_height": copy.block_height,
		&"jump_set_height": copy.jump_set_height, &"speed": copy.speed}
	apply_niggle(base)
	# (AthleteData's `set` rating hides Object.set, so field by field.)
	copy.vertical_jump = base[&"vertical_jump"]
	copy.spike_height = base[&"spike_height"]
	copy.block_height = base[&"block_height"]
	copy.jump_set_height = base[&"jump_set_height"]
	copy.speed = base[&"speed"]
	return copy

## The seed of the athlete's own injury stream on `day`: its own, so no other roll (a
## match's, the career's) moves when injuries are added or change.
## Integer mixing (splitmix64's finaliser and constants, written signed) rather than hash([…]) and a seeded generator: it
## runs for every athlete at a club on every training day.
static func roll_seed(world_seed: int, athlete_id_hash: int, day: int) -> int:
	var x := world_seed * -7046029254386353131 + athlete_id_hash * -4658895280553007687 + day * -7723592293110705685
	x = (x ^ ((x >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	x = (x ^ ((x >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	return x ^ ((x >> 31) & 0x1FFFFFFFF)

## The roll (0 to 1) of a roll_seed: its top 53 bits.
static func roll_from(seed_value: int) -> float:
	return float((seed_value >> 11) & 0x1FFFFFFFFFFFFF) / 9007199254740992.0
