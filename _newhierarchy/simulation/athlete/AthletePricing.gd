class_name AthletePricing
extends RefCounted

## The public price of an athlete for points-budget teams (N7, docs/multiplayer.md §4). One function,
## rising in every attribute that helps on court, so inflating any number in an uploaded
## save only makes that athlete dearer and the budget keeps a team fair. Convex in the
## skills, so stars cost more than the sum of their parts.
##
## Also the range checks for an untrusted athlete: every attribute must lie within what the
## generator (W2), ageing (A1) and injections (W4b) can produce, and the reach heights must
## follow from height and jump as the generator works them out.

const BASE_PRICE := 10.0
const SKILLS: Array[StringName] = [&"serve", &"reception", &"set", &"dump", &"spike", &"block"]
## Price per skill point above SKILL_FLOOR, raised to SKILL_POWER.
const SKILL_FLOOR := 20.0
const SKILL_POWER := 1.6
const SKILL_WEIGHT := 0.05
## Physicals: per centimetre of height over 1.00 m (the generator's lowest), per
## centimetre of jump, per m/s of speed over 3, and for stamina and game read (0–1).
const HEIGHT_PER_CM := 0.3
const JUMP_PER_CM := 0.9
const SPEED_PER_UNIT := 8.0
const STAMINA_PRICE := 10.0
const READ_PRICE := 60.0

## Ranges an athlete's attributes may take ([min, max]).
const RANGES := {
	&"serve": [0.0, 120.0], &"reception": [0.0, 120.0], &"set": [0.0, 120.0], &"dump": [0.0, 120.0],
	&"spike": [0.0, 120.0], &"block": [0.0, 120.0],
	&"height": [1.0, 2.5], &"vertical_jump": [0.2, 1.4], &"speed": [3.0, 9.0], &"stamina": [0.0, 1.0],
	&"game_read": [0.0, 1.0], &"temperament": [0.0, 1.0],
}
const REACH_TOLERANCE := 0.01

static func price(athlete: AthleteData) -> float:
	var total := BASE_PRICE
	for skill in SKILLS:
		total += SKILL_WEIGHT * pow(maxf(float(athlete.get(skill)) - SKILL_FLOOR, 0.0), SKILL_POWER)
	total += HEIGHT_PER_CM * maxf(athlete.height - 1.0, 0.0) * 100.0
	total += JUMP_PER_CM * maxf(athlete.vertical_jump, 0.0) * 100.0
	total += SPEED_PER_UNIT * maxf(athlete.speed - 3.0, 0.0)
	total += STAMINA_PRICE * clampf(athlete.stamina, 0.0, 1.0)
	total += READ_PRICE * clampf(athlete.game_read, 0.0, 1.0)
	return total

static func squad_price(athletes: Array) -> float:
	var total := 0.0
	for athlete in athletes:
		total += price(athlete)
	return total

## "" when every attribute is in range and the reach heights add up, else what is wrong.
static func range_problem(athlete: AthleteData) -> String:
	for field in RANGES:
		var value := float(athlete.get(field))
		var bounds: Array = RANGES[field]
		if is_nan(value) or value < float(bounds[0]) or value > float(bounds[1]):
			return "%s %s is out of range for %s" % [field, str(value), athlete.athlete_id]
	var spike := athlete.height * AthleteGenerator.ARM_FACTOR_SPIKE + athlete.vertical_jump
	var block := athlete.height * AthleteGenerator.ARM_FACTOR_BLOCK + athlete.vertical_jump
	if absf(athlete.spike_height - spike) > REACH_TOLERANCE or absf(athlete.block_height - block) > REACH_TOLERANCE:
		return "the reach heights of %s don't follow from height and jump" % athlete.athlete_id
	return ""

## The best squad of `size` from `pool` that fits `budget`: athletes in order of overall
## rating per unit of price, then the best overall that still fits. A simple builder for
## AI opponents and a starting point for the team-builder screen.
static func build_within_budget(pool: Array, budget: float, size: int) -> Array:
	var ranked := pool.duplicate()
	ranked.sort_custom(func(a: AthleteData, b: AthleteData) -> bool:
		return a.overall() / price(a) > b.overall() / price(b))
	var chosen: Array = []
	var spent := 0.0
	var cheapest := INF
	for athlete in pool:
		cheapest = minf(cheapest, price(athlete))
	for athlete in ranked:
		if chosen.size() >= size:
			break
		var left := size - chosen.size() - 1
		if spent + price(athlete) + left * cheapest <= budget:
			chosen.append(athlete)
			spent += price(athlete)
	return chosen
