extends RefCounted
class_name RoleFit

## How well an athlete suits a role, from their attributes and the role's declared
## demands (`PlayerRoleDefinition.attribute_demands()`), 0–100. There are no fixed
## positions: fit is always against a particular role in a particular system
## (docs/role-model.md 2.6; decision 21: rebuilt from stats, not ported from the
## legacy position evaluations). Squad and scouting screens (G3) can show
## `fits_for(athlete, system)` as "fits your Middle 82%".

## Attribute → [value scored 0, value scored 100]. Ratings are already 0–100; the
## physical ranges span what `AthleteGenerator` produces.
const ATTRIBUTE_RANGES := {
	"serve": [0.0, 100.0],
	"reception": [0.0, 100.0],
	"set": [0.0, 100.0],
	"dump": [0.0, 100.0],
	"spike": [0.0, 100.0],
	"block": [0.0, 100.0],
	"speed": [5.5, 7.5],
	"height": [1.6, 2.1],
	"vertical_jump": [0.6, 1.2],
	"spike_height": [2.8, 3.6],
	"block_height": [2.7, 3.5],
	"game_read": [0.0, 0.75],
	"stamina": [0.0, 1.0],
}

## An attribute on the 0–100 scale (clamped).
static func attribute_score(athlete: AthleteData, key: String) -> float:
	var span: Array = ATTRIBUTE_RANGES.get(key, [0.0, 100.0])
	var value := float(athlete.get(key))
	return clampf((value - float(span[0])) / (float(span[1]) - float(span[0])) * 100.0, 0.0, 100.0)

## The athlete's fit for the role, 0–100: the demand-weighted mean of their attribute
## scores. A role that demands nothing fits nobody (0).
static func fit(athlete: AthleteData, role: PlayerRoleDefinition) -> float:
	if athlete == null or role == null:
		return 0.0
	var demands := role.attribute_demands()
	var total_weight := 0.0
	var total := 0.0
	for key in demands:
		var weight := float(demands[key])
		total_weight += weight
		total += weight * attribute_score(athlete, key)
	return total / total_weight if total_weight > 0.0 else 0.0

## Every attribute's score (attribute_score), for fit_scores: callers that fit one athlete
## to several roles look each attribute up once (P2).
static func scores(athlete: AthleteData) -> Dictionary:
	# Read field by field: looking each up by name (athlete.get) was most of the cost.
	var values := {"serve": athlete.serve, "reception": athlete.reception, "set": athlete.set, "dump": athlete.dump,
		"spike": athlete.spike, "block": athlete.block, "speed": athlete.speed, "height": athlete.height,
		"vertical_jump": athlete.vertical_jump, "spike_height": athlete.spike_height, "block_height": athlete.block_height,
		"game_read": athlete.game_read, "stamina": athlete.stamina}
	var result := {}
	for key in ATTRIBUTE_RANGES:
		var span: Array = ATTRIBUTE_RANGES[key]
		result[key] = clampf((float(values[key]) - float(span[0])) / (float(span[1]) - float(span[0])) * 100.0, 0.0, 100.0)
	return result

## fit() from an athlete's scores() and a role's demands.
static func fit_scores(athlete_scores: Dictionary, demands: Dictionary) -> float:
	var total_weight := 0.0
	var total := 0.0
	for key in demands:
		var weight := float(demands[key])
		total_weight += weight
		total += weight * float(athlete_scores.get(key, 0.0))
	return total / total_weight if total_weight > 0.0 else 0.0

## The athlete's fit for each slot of the system, slot 0 to 5.
static func fits_for(athlete: AthleteData, system: TeamSystem) -> Array[float]:
	var fits: Array[float] = []
	system.initialise_default_roles()
	for slot in range(6):
		fits.append(fit(athlete, system.role_for_slot(slot)))
	return fits

## The best assignment of `athletes` to the system's six slots by total fit. Returns the
## chosen athlete per slot (slot order), or an empty array if there are fewer than six.
## Exact (Hungarian algorithm) and deterministic: ties go to the earlier athlete.
## `bonus` (optional, one per athlete) is added to their fit in every slot: a manager's lean
## towards some players (E5's youth bonus).
static func best_lineup(athletes: Array[AthleteData], system: TeamSystem, bonus: Array = []) -> Array[AthleteData]:
	var lineup: Array[AthleteData] = []
	if athletes.size() < 6:
		return lineup
	var cost := _cost(_scores_of(athletes), slot_demands(system))
	if bonus.size() == athletes.size():
		for row in cost:
			for column in range(row.size()):
				row[column] -= float(bonus[column])
	for column in assign(cost):
		lineup.append(athletes[column])
	return lineup

## The total fit of the best lineup (best_lineup's), from the athletes' scores() and each
## slot's demands (slot_demands): for weighing systems without building lineups (P2).
static func best_total(athlete_scores: Array[Dictionary], demands_by_slot: Array[Dictionary]) -> float:
	if athlete_scores.size() < demands_by_slot.size():
		return 0.0
	var cost := _cost(athlete_scores, demands_by_slot)
	var total := 0.0
	var columns := assign(cost)
	for row in range(columns.size()):
		total -= float(cost[row][columns[row]])
	return total

## Each slot's role demands, slot 0 to 5 (an empty one for a slot with no role).
static func slot_demands(system: TeamSystem) -> Array[Dictionary]:
	var demands: Array[Dictionary] = []
	for slot in range(6):
		var role := system.role_for_slot(slot)
		demands.append(role.attribute_demands() if role != null else {})
	return demands

## Each athlete's scores() ({} for a missing one): each attribute looked up once (P2).
static func _scores_of(athletes: Array[AthleteData]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for athlete in athletes:
		result.append(scores(athlete) if athlete != null else {})
	return result

static func _cost(athlete_scores: Array[Dictionary], demands_by_slot: Array[Dictionary]) -> Array:
	var cost: Array = []
	for demands in demands_by_slot:
		var row: Array[float] = []
		for one in athlete_scores:
			row.append(-fit_scores(one, demands))
		cost.append(row)
	return cost

## Minimum-cost assignment of every row to a distinct column (rows ≤ columns): returns
## the column for each row. O(rows² · columns).
static func assign(cost: Array) -> Array[int]:
	var n := cost.size()
	var m: int = (cost[0] as Array).size() if n > 0 else 0
	var u: Array[float] = []
	u.resize(n + 1)
	u.fill(0.0)
	var v: Array[float] = []
	v.resize(m + 1)
	v.fill(0.0)
	var p: Array[int] = []
	p.resize(m + 1)
	p.fill(0)
	var way: Array[int] = []
	way.resize(m + 1)
	way.fill(0)
	for i in range(1, n + 1):
		p[0] = i
		var j0 := 0
		var minv: Array[float] = []
		minv.resize(m + 1)
		minv.fill(INF)
		var used: Array[bool] = []
		used.resize(m + 1)
		used.fill(false)
		while true:
			used[j0] = true
			var i0 := p[j0]
			var delta := INF
			var j1 := 0
			for j in range(1, m + 1):
				if used[j]:
					continue
				var cur: float = float(cost[i0 - 1][j - 1]) - u[i0] - v[j]
				if cur < minv[j]:
					minv[j] = cur
					way[j] = j0
				if minv[j] < delta:
					delta = minv[j]
					j1 = j
			for j in range(m + 1):
				if used[j]:
					u[p[j]] += delta
					v[j] -= delta
				else:
					minv[j] -= delta
			j0 = j1
			if p[j0] == 0:
				break
		while true:
			var j1 := way[j0]
			p[j0] = p[j1]
			j0 = j1
			if j0 == 0:
				break
	var result: Array[int] = []
	result.resize(n)
	for j in range(1, m + 1):
		if p[j] != 0:
			result[p[j] - 1] = j - 1
	return result
