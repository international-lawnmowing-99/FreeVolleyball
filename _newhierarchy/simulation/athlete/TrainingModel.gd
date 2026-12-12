class_name TrainingModel
extends RefCounted

## Training (A2, decision 84): one athlete's week of it, as pure functions and named
## constants. The world's weekly step is Training's.
##
## A **plan** splits a player's training time between areas (`AREAS`): athletic work, one
## area per skill group of the squad tab (serve, reception, set with dump, spike, block) and
## team work. Shares are 0 to 1 and add up to 1. Team work builds familiarity, which A2b
## brings: its share is reserved and does nothing yet.
##
## **Growth.** Training and game time replace AgeingModel's yearly growth towards potential.
## Each attribute grows towards its own ceiling (`growth_ceilings`, set from `potential` when
## the athlete first trains, shared out as A1 shared a year's growth: a quarter of it as jump
## while physical growth lasts, the rest evenly over the skills), and each week closes a
## share of what is left of the gap: `effect × dt / (years until the area stops growing +
## SOFTENING_YEARS)`. On the default plan that closes the gap almost linearly, as A1's yearly
## model did, and never quite reaches it (asymptotic). An area trained more than the default
## (`effect` > 1) gets nearer its ceiling sooner, one trained less more slowly. Skills grow
## until AgeingModel.TECHNICAL_GROWTH_END; athletic training raises the physical attributes
## until the athlete's own `physical_peak_age` (AgeingModel's 24 plus noise, drawn from his
## id). AgeingModel's yearly decline and its ages (the age ceiling) stay as they were.
##
## **Game time.** Each match played that week adds MATCH_AREA_SHARE to every skill area and
## the athletic one. The default plan's effect is measured against the default plan plus
## EXPECTED_MATCHES_PER_WEEK, so a regular starter grows a little faster than A1's model and
## a player who never plays a little slower.
##
## **Atrophy.** An area trained at less than NEGLECT_SHARE of the time is neglected (a
## placeholder: what counts as neglect is the user's open question, decision 84). After
## NEGLECT_DAYS of neglect its attributes decay exponentially towards ATROPHY_MAX_LOSS
## (half) of their level, with time constant ATROPHY_TIME_DAYS (most of the way in a
## year); trained again, the loss comes back as the decay in reverse (RECOVERY_TIME_DAYS).
## The loss is a share of the attribute, so the yearly age decline limits what comes back.

const AREAS: Array[String] = ["athletic", "serve", "reception", "set", "spike", "block", "team"]
## The attributes each area trains (team: familiarity, A2b).
const AREA_FIELDS := {
	"athletic": [&"vertical_jump", &"speed", &"stamina"],
	"serve": [&"serve"], "reception": [&"reception"], "set": [&"set", &"dump"],
	"spike": [&"spike"], "block": [&"block"], "team": [],
}
## The assistant's plan, which every club runs until its manager changes it (first guess).
const DEFAULT_PLAN := {"athletic": 0.3, "serve": 0.1, "reception": 0.1, "set": 0.1, "spike": 0.1, "block": 0.1,
	"team": 0.2}
## How far a plan's shares may add up away from 1.
const PLAN_TOLERANCE := 0.001

## Placeholder (decision 84 leaves neglect undefined, a question for the user): an area
## trained at less than this share of the time, game time included, is neglected.
const NEGLECT_SHARE := 0.05
## Neglect this long (days) before atrophy starts ("more than a year").
const NEGLECT_DAYS := 365
## Atrophy takes at most this share of an attribute ("towards half the original level").
const ATROPHY_MAX_LOSS := 0.5
## Time constants (days) of the decay and of the recovery, its reverse: 95 % of the way in a year.
const ATROPHY_TIME_DAYS := 365.0 / 3.0
const RECOVERY_TIME_DAYS := ATROPHY_TIME_DAYS

## Training sessions a week (Monday to Friday) and in a year (weekdays outside the June–July
## break, Injuries.is_session_day): a week's time in training years is sessions / this.
const SESSIONS_PER_WEEK := 5
const SESSIONS_PER_YEAR := 217.0
## Keeps the rate finite as an area's last growing year ends, so the gap closes nearly
## linearly and the ceiling is approached, not reached (2.4 % of a 17-year-old's gap is left at 27).
const SOFTENING_YEARS := 0.25
## Effect of an area's time against the default's: (time / default) ^ EFFECT_EXPONENT, at most
## EFFECT_MAX (diminishing returns; first guesses).
const EFFECT_EXPONENT := 0.5
const EFFECT_MAX := 2.0
## Each match played that week counts as this share of training in every skill area and the
## athletic one; the default plan assumes EXPECTED_MATCHES_PER_WEEK (first guesses).
const MATCH_AREA_SHARE := 0.04
const EXPECTED_MATCHES_PER_WEEK := 0.6
## Week-to-week noise on each attribute's gain (multiplier range, AgeingModel's).
const NOISE_LOW := AgeingModel.NOISE_LOW
const NOISE_HIGH := AgeingModel.NOISE_HIGH
## Physical peak: AgeingModel's end of physical growth, plus normal noise (years) within ±max.
const PEAK_SPREAD := 1.0
const PEAK_MAX_OFFSET := 2.5

## "" if `plan` is a valid plan, otherwise why not. Missing areas count as 0.
static func validate(plan: Dictionary) -> String:
	var total := 0.0
	for key in plan:
		if not AREAS.has(str(key)):
			return "there is no training area \"%s\"" % str(key)
		var value: Variant = plan[key]
		if not (value is float or value is int):
			return "the %s share is not a number" % str(key)
		if float(value) < 0.0 or float(value) > 1.0:
			return "the %s share must be between 0 and 1" % str(key)
		total += float(value)
	if absf(total - 1.0) > PLAN_TOLERANCE:
		return "the shares add up to %d %%, not 100 %%" % roundi(total * 100.0)
	return ""

## `plan` with every area (missing ones 0), or the default for an empty plan.
static func complete(plan: Dictionary) -> Dictionary:
	if plan.is_empty():
		return DEFAULT_PLAN
	var full := {}
	for area in AREAS:
		full[area] = float(plan.get(area, 0.0))
	return full

## Draws the physical peak if the athlete has none yet (a new athlete or a save from before
## A2), from a generator seeded by his id, so no other stream moves.
static func ensure(athlete: AthleteData) -> void:
	if athlete.physical_peak_age > 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([athlete.athlete_id, "physical_peak"])
	athlete.physical_peak_age = float(AgeingModel.PHYSICAL_GROWTH_END) \
		+ clampf(rng.randfn(0.0, PEAK_SPREAD), -PEAK_MAX_OFFSET, PEAK_MAX_OFFSET)

## Age in years (fractional) on `day`.
static func exact_age(athlete: AthleteData, day: int) -> float:
	return float(day - athlete.birth_date) / 365.25

## The area's time this week against the default plan's, as a growth multiplier.
static func effect(area: String, share: float, games: float) -> float:
	var time := share + games * MATCH_AREA_SHARE
	var usual := float(DEFAULT_PLAN[area]) + EXPECTED_MATCHES_PER_WEEK * MATCH_AREA_SHARE
	return minf(pow(maxf(time, 0.0) / usual, EFFECT_EXPONENT), EFFECT_MAX)

## Sets or updates the ceilings the athlete grows towards, from his potential at `age`: the
## gap to potential (or, once set, a rise in it) is shared out as A1's growth was.
static func ensure_ceilings(athlete: AthleteData, age: float) -> void:
	var ceilings := athlete.growth_ceilings
	var untyped: Variant = athlete
	var gap: float
	var physical_years := maxf(athlete.physical_peak_age - age, 0.0)
	if ceilings.is_empty():
		gap = maxf(athlete.potential - athlete.overall(), 0.0)
		for area in AREA_FIELDS:
			for field in AREA_FIELDS[area]:
				ceilings[str(field)] = float(untyped[field])
		ceilings["speed"] = float(ceilings["speed"]) + AgeingModel.SPEED_GROWTH_PER_YEAR * physical_years
		ceilings["stamina"] = minf(float(ceilings["stamina"]) + AgeingModel.STAMINA_GROWTH_PER_YEAR * physical_years, 1.0)
	else:
		gap = athlete.potential - float(ceilings.get("potential", athlete.potential))
		if gap <= 0.01:
			return
	ceilings["potential"] = athlete.potential
	if gap <= 0.0:
		return
	# The share of the remaining growth years in which jump still grows (A1: a quarter of
	# each year's gain while physical growth lasts).
	var skill_years := float(AgeingModel.TECHNICAL_GROWTH_END) - age
	var physical_part := clampf(physical_years / skill_years, 0.0, 1.0) if skill_years > 0.0 else 0.0
	var jump_share := AgeingModel.JUMP_SHARE_OF_GROWTH * physical_part
	ceilings["vertical_jump"] = float(ceilings["vertical_jump"]) + gap * jump_share / 10.0
	for area in ["serve", "reception", "set", "spike", "block"]:
		for field in AREA_FIELDS[area]:
			ceilings[str(field)] = float(ceilings[str(field)]) + gap * (1.0 - jump_share)

## One week of training for `athlete`, ending on `day` (the Monday after it): `sessions`
## (0–5) he trained on `plan` (complete()'s shape) and `games` matches played. `days` is how
## much time passed (7), for atrophy. Uses `rng` (seeded per athlete and week) for the noise.
static func train_week(athlete: AthleteData, plan: Dictionary, sessions: int, games: float, day: int,
		rng: RandomNumberGenerator, days: int = 7) -> void:
	ensure(athlete)
	var age := exact_age(athlete, day)
	ensure_ceilings(athlete, age)
	var dt := float(sessions) / SESSIONS_PER_YEAR
	var untyped: Variant = athlete
	for area in AREAS:
		var fields: Array = AREA_FIELDS[area]
		if fields.is_empty():
			continue
		var share := float(plan.get(area, 0.0))
		var loss := float(athlete.atrophy.get(area, 0.0))
		var trained_this_week := sessions > 0 or games > 0.0
		if trained_this_week:
			if share + games * MATCH_AREA_SHARE < NEGLECT_SHARE:
				if not athlete.neglected_since.has(area):
					athlete.neglected_since[area] = day - days
			else:
				athlete.neglected_since.erase(area)
		var neglected_days := day - int(athlete.neglected_since.get(area, day))
		if neglected_days > NEGLECT_DAYS:
			var decaying := mini(neglected_days - NEGLECT_DAYS, days)
			_set_loss(athlete, area, ATROPHY_MAX_LOSS - (ATROPHY_MAX_LOSS - loss) * exp(-float(decaying) / ATROPHY_TIME_DAYS))
			continue
		if loss > 0.0 and trained_this_week and not athlete.neglected_since.has(area):
			_set_loss(athlete, area, loss * exp(-float(days) / RECOVERY_TIME_DAYS))
		if dt <= 0.0:
			continue
		var end_age := athlete.physical_peak_age if area == "athletic" else float(AgeingModel.TECHNICAL_GROWTH_END)
		if age >= end_age:
			continue
		var closed := minf(effect(area, share, games) * dt / (end_age - age + SOFTENING_YEARS), 1.0)
		for field in fields:
			var gap := float(athlete.growth_ceilings.get(str(field), 0.0)) - float(untyped[field])
			if gap <= 0.0:
				continue
			var gain := minf(gap * closed * rng.randf_range(NOISE_LOW, NOISE_HIGH), gap)
			if field == &"vertical_jump":
				AgeingModel.add_jump(athlete, gain)
			else:
				untyped[field] = float(untyped[field]) + gain

## Sets an area's atrophy to `loss`, scaling its attributes by what changed.
static func _set_loss(athlete: AthleteData, area: String, loss: float) -> void:
	var old := float(athlete.atrophy.get(area, 0.0))
	if loss < 0.0005:
		loss = 0.0
	if is_equal_approx(loss, old):
		return
	var factor := (1.0 - loss) / (1.0 - old)
	var untyped: Variant = athlete
	for field in AREA_FIELDS[area]:
		if field == &"vertical_jump":
			AgeingModel.add_jump(athlete, athlete.vertical_jump * (factor - 1.0))
		else:
			untyped[field] = float(untyped[field]) * factor
	if loss > 0.0:
		athlete.atrophy[area] = loss
	else:
		athlete.atrophy.erase(area)
