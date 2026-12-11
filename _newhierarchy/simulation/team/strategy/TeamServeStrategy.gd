extends RefCounted
class_name TeamServeStrategy

## Serving: what the server aims at, which serve they use and how hard they go, plus
## where the serving team stands while the serve is in the air.
##
## Reads the manager's settings from `TeamStrategy` (`serving_strategies`,
## `lineup_component_weights["serve_pressure"]`). Every roll uses the injected RNG.

const SERVE_TARGET_BOUNDS := {
	"min_x": 1.3,
	"max_x": 8.7,
	"min_z": -4.1,
	"max_z": 4.1
}

const DEFAULT_SERVE_TARGET_WEIGHTS := {
	"target_weakest_receiver": 1.5,
	"target_libero": 0.8,
	"target_strongest_receiver": 0.35,
	"target_middle_attacker": 1.0,
	"target_deep_middle": 0.9,
	"target_short_zone": 0.6,
	"target_seam": 1.1
}

const DEFAULT_SERVE_TYPE_WEIGHTS := {
	"underarm": 0.15,
	"float": 1.0,
	"jump": 0.8
}

const DEFAULT_SERVE_AGGRESSION_WEIGHTS := {
	"safety": 0.45,
	"moderate": 1.0,
	"aggressive": 0.75
}

## Team-relative spots for the serving team while the serve is in the air, by
## rotation position: front row near the net, back row ready to defend.
const SERVE_DEFENCE_SETUP_BY_ROTATION := {
	1: Vector3(7.9, 0.0, -2.15),
	2: Vector3(1.7, 0.0, -2.05),
	3: Vector3(1.5, 0.0, 0.0),
	4: Vector3(1.7, 0.0, 2.05),
	5: Vector3(7.5, 0.0, 2.15),
	6: Vector3(7.1, 0.0, 0.0)
}

const DEFAULT_TARGET := Vector3(8.0, 0.0, 0.0)

var team_strategy: TeamStrategy

func _init(_team_strategy: TeamStrategy = null) -> void:
	team_strategy = _team_strategy

## Returns `{target, serve_type, aggression, strategy, target_player_name,
## target_player_reception, draws}`. `draws` is how each choice was drawn (weights, total, roll
## and choice), for the match log. `target` is in the receiving team's team-relative space
## (distance from the net into their half). The RNG is drawn in a fixed order: target
## strategy, target details, serve type, aggression.
func choose_serve_plan(server: AthleteData, _team_match_data: TeamMatchData = null, opponent_match_data: TeamMatchData = null, rng: RandomNumberGenerator = null) -> Dictionary:
	if server == null:
		return {
			"target": DEFAULT_TARGET,
			"serve_type": "float",
			"aggression": "moderate",
			"strategy": "target_deep_middle",
			"target_player_name": "",
			"target_player_reception": 0.0
		}

	# Callers in the sim always pass the rally RNG; this only serves ad-hoc tools.
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var draws := {"target": {}, "serve_type": {}, "aggression": {}}
	var target_strategy: String = weighted_choice(serve_target_weights(), rng, draws["target"])
	var target_data: Dictionary = _resolve_serve_target(target_strategy, opponent_match_data, rng)
	var serve_type: String = weighted_choice(serve_type_weights_for_server(server), rng, draws["serve_type"])
	var aggression: String = weighted_choice(serve_aggression_weights_for_server(server, serve_type), rng, draws["aggression"])

	return {
		"target": clamp_serve_target(target_data.get("target", DEFAULT_TARGET)),
		"serve_type": serve_type,
		"aggression": aggression,
		"strategy": target_strategy,
		"target_player_name": str(target_data.get("target_player_name", "")),
		"target_player_reception": float(target_data.get("target_player_reception", 0.0)),
		"draws": draws
	}

## Where a player on the serving team waits while the serve is in the air.
## The table is keyed by court position; a front-row player takes the spot of their
## resolved block lane and a back-row player that of their defensive slot (their own
## position if they have none), M5g.
func serve_defence_setup_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var defence := RoleResolver.behaviours_for(team_match_data, athlete, PlayerRoleException.Phase.DEFENCE)
	var lane := int(defence.block_lane if defence.is_front_row else defence.defensive_slot)
	var position := PlayerRoleDefinition.position_for_lane(defence.is_front_row, lane)
	if position == 0:
		position = int(clamp(athlete.rotation_position, 1, 6))
	return SERVE_DEFENCE_SETUP_BY_ROTATION.get(position, Vector3(6.0, 0.0, 0.0))

## Where a player on the serving team stands as the serve is hit: their own rotation
## spot, in rotation order (M6). A role that switches block lane or defensive slot waits
## at the switched spot only once the ball is in the air (serve_defence_setup_local);
## standing there at the hit would be a positional fault (rule 7.5). G4.2: a spot the
## manager moved in the system's serving formation for this rotation wins (kept legal by
## `SystemPositionEdit`); a system with no formation asks nothing more, as before.
func serve_hit_local(athlete: AthleteData, team_match_data: TeamMatchData = null) -> Vector3:
	var position := int(clamp(athlete.rotation_position, 1, 6))
	if team_match_data != null and position != 1:
		var system := RoleResolver.system_for(team_match_data)
		if not system.serving_formation.is_empty():
			var rotation := RoleResolver.team_rotation(team_match_data)
			if rotation > 0 and system.has_serving_spots(rotation):
				return system.serving_spot(rotation, position)
	return SERVE_DEFENCE_SETUP_BY_ROTATION.get(position, Vector3(6.0, 0.0, 0.0))

## Where the server stands: behind the end line, in line with their rotation spot.
func server_local(athlete: AthleteData) -> Vector3:
	var base_local: Vector3 = CourtCoordinateSystem.ROTATION_ANCHORS.get(int(clamp(athlete.rotation_position, 1, 6)), Vector3(6.0, 0.0, 0.0))
	return Vector3(9.9, 0.0, clamp(base_local.z, -3.6, 3.6))

## Serve-pressure style shifts the defaults; explicit `serving_strategies` entries win.
func serve_target_weights() -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_TARGET_WEIGHTS.duplicate(true)
	var pressure: float = float(team_strategy.lineup_component_weights.get("serve_pressure", 1.0))

	if pressure >= 1.1:
		weights["target_weakest_receiver"] *= 1.2
		weights["target_seam"] *= 1.15
		weights["target_middle_attacker"] *= 1.15
	elif pressure <= 0.9:
		weights["target_libero"] *= 1.15
		weights["target_deep_middle"] *= 1.2
		weights["target_short_zone"] *= 1.15

	for key in weights.keys():
		if team_strategy.serving_strategies.has(key):
			weights[key] = float(team_strategy.serving_strategies[key])

	return weights

func serve_type_weights_for_server(server: AthleteData) -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_TYPE_WEIGHTS.duplicate(true)
	var serve_skill: float = float(server.serve)

	if serve_skill >= 75.0:
		weights["jump"] *= 1.45
		weights["underarm"] *= 0.25
	elif serve_skill >= 55.0:
		weights["jump"] *= 1.15
		weights["float"] *= 1.1
		weights["underarm"] *= 0.45
	else:
		weights["underarm"] *= 1.45
		weights["jump"] *= 0.55

	var configured: Dictionary = team_strategy.serving_strategies.get("serve_types", {})
	for key in weights.keys():
		if configured.has(key):
			weights[key] = float(configured[key])

	return weights

func serve_aggression_weights_for_server(server: AthleteData, serve_type: String) -> Dictionary:
	var weights: Dictionary = DEFAULT_SERVE_AGGRESSION_WEIGHTS.duplicate(true)
	var serve_skill: float = float(server.serve)

	if serve_skill >= 75.0:
		weights["aggressive"] *= 1.35
		weights["safety"] *= 0.7
	elif serve_skill < 50.0:
		weights["safety"] *= 1.35
		weights["aggressive"] *= 0.6

	match serve_type:
		"jump":
			weights["aggressive"] *= 1.2
			weights["safety"] *= 0.75
		"underarm":
			weights["safety"] *= 1.4
			weights["aggressive"] *= 0.35
		"float":
			weights["moderate"] *= 1.1

	var configured: Dictionary = team_strategy.serving_strategies.get("aggression", {})
	for key in weights.keys():
		if configured.has(key):
			weights[key] = float(configured[key])

	return weights

## The bounds are for the standard court; on a smaller `court` (F8.1) they keep the same
## distances inside the end line and the sidelines.
static func clamp_serve_target(target: Vector3, court: CourtGeometry = null) -> Vector3:
	court = CourtGeometry.or_standard(court)
	var max_z: float = float(SERVE_TARGET_BOUNDS["max_z"]) - court.width_shortfall()
	var min_z: float = float(SERVE_TARGET_BOUNDS["min_z"]) + court.width_shortfall()
	return Vector3(
		clamp(target.x, float(SERVE_TARGET_BOUNDS["min_x"]), float(SERVE_TARGET_BOUNDS["max_x"]) - court.length_shortfall()),
		0.0,
		clamp(target.z, min_z, max_z)
	)

## Picks a key with probability proportional to its (non-negative) weight, drawing one
## number from `rng`. If every weight is zero it draws nothing and returns the first key.
## `draw` is filled in with the weights, their total, the roll and the choice.
static func weighted_choice(weights: Dictionary, rng: RandomNumberGenerator, draw: Dictionary = {}) -> String:
	var total: float = 0.0
	for value in weights.values():
		total += max(0.0, float(value))
	draw["weights"] = weights
	draw["total"] = total

	if total <= 0.0:
		for key in weights.keys():
			return str(key)
		return ""

	var roll: float = rng.randf_range(0.0, total)
	draw["roll"] = roll
	var cumulative: float = 0.0
	for key in weights.keys():
		cumulative += max(0.0, float(weights[key]))
		if roll <= cumulative:
			draw["choice"] = str(key)
			return str(key)

	for key in weights.keys():
		return str(key)
	return ""

## Turns a target strategy into a spot. Player-targeted strategies aim at the
## receiver's spot in the opponent's receive formation, with a little scatter.
func _resolve_serve_target(strategy: String, opponent_match_data: TeamMatchData, rng: RandomNumberGenerator) -> Dictionary:
	if opponent_match_data == null:
		return {"target": DEFAULT_TARGET}

	var target_player: AthleteData = null
	var target: Vector3 = DEFAULT_TARGET
	var receive_phase := "receive"
	# Positions are read on the +1 side, where world space equals team-relative space.
	var receive_side := 1.0
	match strategy:
		"target_libero":
			target_player = opponent_match_data.get_libero_on_court()
			if target_player == null:
				target_player = opponent_match_data.get_best_receiver()
		"target_strongest_receiver":
			target_player = opponent_match_data.get_best_receiver()
		"target_middle_attacker":
			target_player = opponent_match_data.get_best_middle_attacker()
		"target_seam":
			var candidates: Array[AthleteData] = opponent_match_data.get_serve_receive_candidates()
			if candidates.size() >= 2:
				candidates.sort_custom(func(a, b): return a.reception > b.reception)
				var first_pos: Vector3 = opponent_match_data.get_phase_position_for_player(candidates[0], receive_phase, receive_side)
				var second_pos: Vector3 = opponent_match_data.get_phase_position_for_player(candidates[1], receive_phase, receive_side)
				target = (first_pos + second_pos) * 0.5
			else:
				target_player = opponent_match_data.get_worst_receiver()
		"target_short_zone":
			target = Vector3(rng.randf_range(2.4, 4.4), 0.0, rng.randf_range(-2.8, 2.8))
		"target_deep_middle":
			target = Vector3(rng.randf_range(7.4, 8.6), 0.0, rng.randf_range(-0.8, 0.8))
		_:
			target_player = opponent_match_data.get_worst_receiver()

	if target_player != null:
		target = opponent_match_data.get_phase_position_for_player(target_player, receive_phase, receive_side, target_player, false)
		target += Vector3(
			rng.randf_range(-0.35, 0.35),
			0.0,
			rng.randf_range(-0.45, 0.45)
		)

	return {
		"target": clamp_serve_target(target),
		"target_player_name": _athlete_name(target_player),
		"target_player_reception": float(target_player.reception) if target_player != null else 0.0
	}

static func _athlete_name(player: AthleteData) -> String:
	if player == null:
		return ""
	return "%s %s" % [player.first_name, player.last_name]
