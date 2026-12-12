class_name RestRotation
extends RefCounted

## E5's rest rotation and A3.2: which starters an AI manager rests before a match. One rule
## for tired starters (A3's recent load above the usual) and niggled ones (A3.1):
##
##   willingness = rest_policy × (1 − importance)            (ManagerData, MatchImportance)
##   rest him if the six without him is weaker (summed overall) by at most
##       willingness × need × REST_MARGIN × his overall,
##   and the six never falls below FLOOR of the best six.
##
## A niggle's need is 1; tiredness's is the load's week term over TIRED_FULL, from
## TIRED_MIN. Candidates go in order of need (then id), each against the six left by the
## ones before. A match that matters fully (a final) rests nobody. Without a match (no
## context) a manager counts as DEFAULT_POLICY and the match as DEFAULT_IMPORTANCE and only
## niggles count: 0.5 × 0.5 × 0.4 = A3.1's 10 % of his overall. Deterministic: no rolls.
## Hidden (seam 5): whom an AI manager rests is his intention; no other manager's view
## shows it before the match. All numbers are first guesses (decision 64).

const REST_MARGIN := 0.4
const FLOOR := 0.93
const DEFAULT_POLICY := 0.5
const DEFAULT_IMPORTANCE := 0.5
## InjuryModel.week_on at which tiredness counts fully, and below which it doesn't count.
const TIRED_FULL := 0.5
const TIRED_MIN := 0.1

## How much `athlete` needs a rest on `day` (0–1): 1 for a niggle, else his tiredness;
## `day` −1 counts niggles only.
static func need(athlete: AthleteData, day: int) -> float:
	if athlete.niggle_until > 0:
		return 1.0
	if day < 0:
		return 0.0
	var week := InjuryModel.week_on(athlete, day)
	return clampf(week / TIRED_FULL, 0.0, 1.0) if week >= TIRED_MIN else 0.0

## Whether any of `players` might be rested on `day`.
static func has_candidates(players: Array, day: int) -> bool:
	for athlete in players:
		if need(athlete, day) > 0.0:
			return true
	return false

## `selected` (the best six from `available`) after the rests: {"six", "rested": [athletes]}.
static func choose(strategy: TeamStrategy, available: Array[AthleteData], selected: Array[AthleteData],
		policy: float, importance: float, day: int) -> Dictionary:
	var result := {"six": selected, "rested": [] as Array[AthleteData]}
	var willingness := clampf(policy, 0.0, 1.0) * (1.0 - clampf(importance, 0.0, 1.0))
	if willingness <= 0.0:
		return result
	var candidates: Array = []
	for athlete in selected:
		var wanted := need(athlete, day)
		if wanted > 0.0:
			candidates.append([athlete, wanted])
	if candidates.is_empty():
		return result
	candidates.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] > b[1] if a[1] != b[1] else (a[0] as AthleteData).athlete_id < (b[0] as AthleteData).athlete_id)
	var floor_total := total(selected) * FLOOR
	var six := selected
	var rested: Array[AthleteData] = []
	for candidate in candidates:
		var athlete: AthleteData = candidate[0]
		if not six.has(athlete):
			continue
		var pool: Array[AthleteData] = available.filter(func(a: AthleteData) -> bool:
			return a != athlete and not rested.has(a))
		if pool.size() < 6:
			continue
		var trial: Array[AthleteData] = strategy.select_starting_lineup(pool)
		var cost := total(six) - total(trial)
		if cost <= willingness * float(candidate[1]) * REST_MARGIN * athlete.overall() and total(trial) >= floor_total:
			six = trial
			rested.append(athlete)
	result["six"] = six
	result["rested"] = rested
	return result

static func total(six: Array[AthleteData]) -> float:
	var sum := 0.0
	for athlete in six:
		sum += athlete.overall()
	return sum
