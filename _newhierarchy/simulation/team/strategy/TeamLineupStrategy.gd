extends RefCounted
class_name TeamLineupStrategy

## Lineups: which six start, which classic position each plays, and which rotation the
## team starts in.
##
## Selection scores every athlete for each position with `ROLE_ATTRIBUTE_WEIGHTS`, tries
## the combinations that fill the setter system's position counts, and keeps the lineup
## with the best whole-team score (weighted by `TeamStrategy.lineup_component_weights`).
## The chosen position is written onto the athlete. M5h replaces the counts and labels
## with fit against the team's own roles.

const ONE_SETTER_REQUIREMENTS := {
	"setter": 1,
	"middle": 2,
	"outside": 2,
	"opposite": 1
}

const TWO_SETTER_REQUIREMENTS := {
	"setter": 2,
	"middle": 2,
	"outside": 2,
	"opposite": 0
}

const ROLE_ATTRIBUTE_WEIGHTS := {
	"setter": {
		"set": 1.9,
		"reception": 0.7,
		"serve": 0.6,
		"gameRead": 0.8,
		"speed": 0.3,
		"stamina": 0.2
	},
	"middle": {
		"block": 1.6,
		"spike": 1.0,
		"spikeHeight": 0.8,
		"blockHeight": 1.0,
		"serve": 0.3,
		"speed": 0.2
	},
	"outside": {
		"spike": 1.2,
		"reception": 1.3,
		"serve": 0.8,
		"block": 0.4,
		"gameRead": 0.6,
		"stamina": 0.3
	},
	"opposite": {
		"spike": 1.6,
		"serve": 0.8,
		"block": 0.9,
		"spikeHeight": 0.8,
		"blockHeight": 0.6,
		"reception": 0.2
	},
	"libero": {
		"reception": 1.8,
		"set": 0.6,
		"speed": 0.5,
		"gameRead": 0.8,
		"stamina": 0.4
	}
}

const SYSTEM_ROLE_WEIGHT_MULTIPLIERS := {
	TeamStrategy.SetterSystem.ONE_SETTER: {
		"setter": {"set": 1.1},
		"outside": {"reception": 1.05}
	},
	TeamStrategy.SetterSystem.TWO_SETTER: {
		"setter": {"set": 1.2, "reception": 1.05},
		"outside": {"spike": 1.1},
		"opposite": {"spike": 0.95}
	},
	TeamStrategy.SetterSystem.FIXED_POSITION_SETTER: {
		"setter": {"set": 1.15, "reception": 1.1}
	}
}

## How many of the best candidates per position are considered, to keep the
## combination search small.
const ROLE_POOL_LIMITS := {
	"setter": 2,
	"middle": 3,
	"outside": 3,
	"opposite": 2
}

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## The rotation offset (0–5) whose lineup scores best on `score_rotation`.
func choose_starting_rotation() -> int:
	return choose_rotation_for(_default_six())

## Prefers a setter in the back row (1, 5 or 6), good passers in the back row and good
## hitters in the front row.
func score_rotation(rotation: int) -> float:
	return score_rotation_for(_default_six(), rotation)

## The rotation offset (0–5) that scores best for any six in position order. The
## match uses it at the start of every set (M7, SetReviewStage).
func choose_rotation_for(six: Array[AthleteStats]) -> int:
	var best_rotation := 0
	var best_score := -INF

	for rotation in range(6):
		var score := score_rotation_for(six, rotation)
		if score > best_score:
			best_score = score
			best_rotation = rotation

	return best_rotation

func score_rotation_for(six: Array[AthleteStats], rotation: int) -> float:
	if six.size() < 6:
		return -INF

	var rotated: Array[AthleteStats] = []
	for i in range(6):
		rotated.append(six[(i + rotation) % 6])

	var score: float = 0.0

	if rotated[0].role == SimEnums.Role.Setter \
	or rotated[4].role == SimEnums.Role.Setter \
	or rotated[5].role == SimEnums.Role.Setter:
		score += 1.0

	for i in [0, 4, 5]:
		score += rotated[i].reception * 0.2

	for i in [1, 2, 3]:
		score += rotated[i].spike * 0.2

	return score

func _default_six() -> Array[AthleteStats]:
	var team_data: TeamData = team_strategy.teamData
	return team_data.courtPlayers if not team_data.courtPlayers.is_empty() else team_data.matchPlayers.slice(0, 6)

## Picks six from `players` in rotation order and writes their positions onto them.
## Fewer than six players are returned unchanged.
func select_starting_lineup(players: Array[AthleteStats]) -> Array[AthleteStats]:
	if players.size() < 6:
		return players.duplicate()

	var requirements: Dictionary = _system_role_requirements(team_strategy.preferred_setter_system)
	var role_keys: Array[String] = []
	for key in requirements.keys():
		role_keys.append(key)

	# The same strong players often top every position's pool, leaving no way to fill
	# all positions from the pools. Widen them one player at a time until there is.
	var assignments: Array = []
	var extra := 0
	while assignments.is_empty():
		var pools: Dictionary = _build_role_pools(players, requirements, extra)
		_generate_assignments(role_keys, 0, requirements, pools, {}, {}, assignments)
		if _pools_hold_everyone(pools, players.size()):
			break
		extra += 1

	if assignments.is_empty():
		var fallback: Array[AthleteStats] = players.slice(0, 6)
		_assign_roles_from_system(fallback)
		return _apply_system_position_rules(fallback)

	var best_assignment = assignments[0]
	var best_score: float = -INF

	for assignment in assignments:
		var candidate_lineup: Array[AthleteStats] = _assignment_to_lineup(assignment, role_keys)
		if candidate_lineup.size() != 6:
			continue

		# Scoring reads the labels (passing stability), so write them for each candidate.
		_apply_assignment_roles(assignment)
		candidate_lineup = _apply_system_position_rules(candidate_lineup)
		var candidate_score: float = _score_lineup(candidate_lineup, assignment)

		if candidate_score > best_score:
			best_score = candidate_score
			best_assignment = assignment

	_apply_assignment_roles(best_assignment)
	var best_lineup: Array[AthleteStats] = _assignment_to_lineup(best_assignment, role_keys)
	return _apply_system_position_rules(best_lineup)

## The player in `players` who scores best for a position key ("setter", "middle", …).
## Ties go to the earliest.
func best_player_for_role(players: Array[AthleteStats], role_key: String) -> AthleteStats:
	if players.is_empty():
		return null

	var best: AthleteStats = players[0]
	var best_score: float = score_player_for_role(best, role_key)
	for player in players:
		var score: float = score_player_for_role(player, role_key)
		if score > best_score:
			best = player
			best_score = score
	return best

func score_player_for_role(player: AthleteStats, role_key: String) -> float:
	var weights: Dictionary = weights_for_role(role_key)
	var score: float = 0.0
	for attribute_key in weights.keys():
		score += attribute_value(player, attribute_key) * float(weights[attribute_key])
	return score

## `ROLE_ATTRIBUTE_WEIGHTS` for the position, adjusted for the team's setter system.
func weights_for_role(role_key: String) -> Dictionary:
	var base = ROLE_ATTRIBUTE_WEIGHTS.get(role_key, {})
	var merged: Dictionary = base.duplicate(true)

	var system_overrides = SYSTEM_ROLE_WEIGHT_MULTIPLIERS.get(team_strategy.preferred_setter_system, {})
	var role_overrides = system_overrides.get(role_key, {})
	for attribute_key in role_overrides.keys():
		merged[attribute_key] = float(merged.get(attribute_key, 1.0)) * float(role_overrides[attribute_key])

	return merged

## An attribute on a roughly 0–100 scale, so the weights can mix ratings and metres.
static func attribute_value(player: AthleteStats, attribute_key: String) -> float:
	match attribute_key:
		"serve":
			return player.serve
		"reception":
			return player.reception
		"set":
			return player.set
		"dump":
			return player.dump
		"spike":
			return player.spike
		"block":
			return player.block
		"stamina":
			return player.stamina * 100.0
		"speed":
			return player.speed * 10.0
		"height":
			return player.height * 100.0
		"verticalJump":
			return player.verticalJump * 100.0
		"spikeHeight":
			return player.spikeHeight * 100.0
		"blockHeight":
			return player.blockHeight * 100.0
		"gameRead":
			return player.gameRead * 100.0
		_:
			return 0.0

static func _system_role_requirements(system: TeamStrategy.SetterSystem) -> Dictionary:
	if system == TeamStrategy.SetterSystem.TWO_SETTER:
		return TWO_SETTER_REQUIREMENTS
	return ONE_SETTER_REQUIREMENTS

## The best candidates for each position, `ROLE_POOL_LIMITS` plus `extra` of them.
func _build_role_pools(players: Array[AthleteStats], requirements: Dictionary, extra: int = 0) -> Dictionary:
	var pools: Dictionary = {}

	for role_key in requirements.keys():
		var scored: Array = []
		for player in players:
			scored.append({"player": player, "score": score_player_for_role(player, role_key)})

		scored.sort_custom(func(a, b): return a["score"] > b["score"])

		var limit: int = int(ROLE_POOL_LIMITS.get(role_key, int(requirements[role_key]) + 1)) + extra
		limit = min(limit, scored.size())

		var pool: Array[AthleteStats] = []
		for i in range(limit):
			pool.append(scored[i]["player"])
		pools[role_key] = pool

	return pools

static func _pools_hold_everyone(pools: Dictionary, player_count: int) -> bool:
	for pool in pools.values():
		if pool.size() < player_count:
			return false
	return true

func _generate_assignments(
	role_keys: Array[String],
	role_index: int,
	requirements: Dictionary,
	pools: Dictionary,
	used_players: Dictionary,
	current_assignment: Dictionary,
	output: Array
) -> void:
	if role_index >= role_keys.size():
		output.append(current_assignment.duplicate(true))
		return

	var role_key: String = role_keys[role_index]
	var required_count: int = int(requirements[role_key])
	var pool = pools.get(role_key, [])
	var combos: Array = []
	_collect_combos(pool, required_count, 0, [], used_players, combos)

	for combo in combos:
		for player in combo:
			used_players[player] = true

		current_assignment[role_key] = combo
		_generate_assignments(role_keys, role_index + 1, requirements, pools, used_players, current_assignment, output)
		current_assignment.erase(role_key)

		for player in combo:
			used_players.erase(player)

func _collect_combos(
	pool: Array[AthleteStats],
	needed: int,
	start_index: int,
	picked: Array,
	used_players: Dictionary,
	output: Array
) -> void:
	if picked.size() == needed:
		output.append(picked.duplicate())
		return

	var remaining_needed: int = needed - picked.size()
	for i in range(start_index, pool.size()):
		if pool.size() - i < remaining_needed:
			break

		var player: AthleteStats = pool[i]
		if used_players.has(player):
			continue

		picked.append(player)
		_collect_combos(pool, needed, i + 1, picked, used_players, output)
		picked.pop_back()

static func _assignment_to_lineup(assignment: Dictionary, role_keys: Array[String]) -> Array[AthleteStats]:
	var lineup: Array[AthleteStats] = []
	for role_key in role_keys:
		var role_players: Array = assignment.get(role_key, [])
		for player in role_players:
			lineup.append(player)
	return lineup

static func _apply_assignment_roles(assignment: Dictionary) -> void:
	for role_key in assignment.keys():
		var players: Array = assignment[role_key]
		for player in players:
			assign_role(player, role_enum_for_key(role_key))

## A fixed-position setter system puts the best setter into the chosen slot.
func _apply_system_position_rules(lineup: Array[AthleteStats]) -> Array[AthleteStats]:
	if team_strategy.preferred_setter_system != TeamStrategy.SetterSystem.FIXED_POSITION_SETTER:
		return lineup

	if lineup.is_empty():
		return lineup

	var target_index: int = int(clamp(team_strategy.fixed_setter_position - 1, 0, lineup.size() - 1))
	var setter_candidate: AthleteStats = best_player_for_role(lineup, "setter")
	if setter_candidate == null:
		return lineup

	var setter_index := lineup.find(setter_candidate)
	if setter_index == -1:
		return lineup

	if setter_index != target_index:
		var temp: AthleteStats = lineup[target_index]
		lineup[target_index] = lineup[setter_index]
		lineup[setter_index] = temp

	assign_role(lineup[target_index], SimEnums.Role.Setter)
	return lineup

func _score_lineup(lineup: Array[AthleteStats], assignment: Dictionary) -> float:
	var weights: Dictionary = team_strategy.lineup_component_weights
	var offensive_score: float = 0.0
	var defensive_score: float = 0.0
	var serve_pressure_score: float = 0.0
	var passing_stability_score: float = 0.0
	var blocking_score: float = 0.0
	var role_fit_score: float = 0.0
	var mismatch_penalty: float = 0.0

	for player in lineup:
		offensive_score += player.spike + player.dump * 0.35
		defensive_score += player.reception * 0.7 + player.gameRead * 100.0 * 0.3
		serve_pressure_score += player.serve
		blocking_score += player.block + player.blockHeight * 100.0 * 0.4

	for role_key in assignment.keys():
		for player in assignment[role_key]:
			var fit: float = score_player_for_role(player, role_key)
			role_fit_score += fit
			mismatch_penalty += max(0.0, 200.0 - fit)

	for player in lineup:
		if player.role == SimEnums.Role.Outside or player.role == SimEnums.Role.Libero or player.role == SimEnums.Role.Setter:
			passing_stability_score += player.reception

	var total_score: float = 0.0
	total_score += offensive_score * weights.get("offence", 1.0)
	total_score += defensive_score * weights.get("defence", 1.0)
	total_score += serve_pressure_score * weights.get("serve_pressure", 1.0)
	total_score += passing_stability_score * weights.get("passing_stability", 1.0)
	total_score += blocking_score * weights.get("blocking", 1.0)
	total_score += role_fit_score * weights.get("role_fit", 1.0)
	total_score -= mismatch_penalty * weights.get("role_mismatch_penalty", 1.0) * 0.05
	return total_score

## Fills the system's position counts greedily, in setter-middle-outside-opposite order.
func _assign_roles_from_system(lineup: Array[AthleteStats]) -> void:
	if lineup.size() < 6:
		return

	var requirements: Dictionary = _system_role_requirements(team_strategy.preferred_setter_system)
	var taken: Dictionary = {}

	for role_key in ["setter", "middle", "outside", "opposite"]:
		var needed: int = int(requirements.get(role_key, 0))
		for _i in range(needed):
			var best := _best_available_for_role(lineup, role_key, taken)
			if best == null:
				continue
			taken[best] = true
			assign_role(best, role_enum_for_key(role_key))

func _best_available_for_role(lineup: Array[AthleteStats], role_key: String, taken: Dictionary) -> AthleteStats:
	var best: AthleteStats = null
	var best_score: float = -INF
	for player in lineup:
		if taken.has(player):
			continue
		var score: float = score_player_for_role(player, role_key)
		if score > best_score:
			best = player
			best_score = score
	return best

## Writes a sim role onto a legacy athlete. `AthleteStats.role` is typed as the legacy
## `Enums.Role`, which the analyser won't accept a `SimEnums.Role` for, so assign through an
## untyped reference. (`athlete.set()` isn't usable: the `set` skill rating hides it.)
## The integer values are identical (see SimEnums); drop this once F4 replaces AthleteStats.
static func assign_role(athlete: AthleteStats, role: SimEnums.Role) -> void:
	var untyped: Variant = athlete
	untyped.role = role

## The position key ("setter", …) for a sim role, "" for none. Lets the match pick a
## like-for-like substitute with best_player_for_role (M7).
static func role_key_for_enum(role: int) -> String:
	match role:
		SimEnums.Role.Setter:
			return "setter"
		SimEnums.Role.Middle:
			return "middle"
		SimEnums.Role.Outside:
			return "outside"
		SimEnums.Role.Opposite:
			return "opposite"
		SimEnums.Role.Libero:
			return "libero"
		_:
			return ""

static func role_enum_for_key(role_key: String) -> SimEnums.Role:
	match role_key:
		"setter":
			return SimEnums.Role.Setter
		"middle":
			return SimEnums.Role.Middle
		"outside":
			return SimEnums.Role.Outside
		"opposite":
			return SimEnums.Role.Opposite
		"libero":
			return SimEnums.Role.Libero
		_:
			return SimEnums.Role.UNDEFINED
