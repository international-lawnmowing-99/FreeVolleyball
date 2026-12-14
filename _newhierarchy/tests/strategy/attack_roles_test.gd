extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5f: attack options read roles. Who is an option, where they attack from, and how
## the setter's preferences group them come from resolved behaviours, so changing a role
## changes them.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

var team_data: TeamData
var tmd: TeamMatchData
var strategy: TeamStrategy

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)
	strategy = tmd.strategy

func _change(rotation_position: int, changes: Dictionary) -> AthleteData:
	var athlete := F.at(tmd, rotation_position)
	var exception := PlayerRoleException.new()
	exception.slot = RoleResolver.slot_for(tmd, athlete)
	exception.changes = changes
	tmd.role_exceptions.append(exception)
	return athlete

func _options() -> Array[Dictionary]:
	var origin := CourtGeometry.to_world(Vector3(1.0, 2.6, 0.0), 1.0)
	return SetPlayAnalysis.evaluate_attacking_options(origin, 1.0, tmd, strategy.choose_setter(tmd), strategy)

func _option_for(athlete: AthleteData) -> Dictionary:
	for option in _options():
		if option.attacker == athlete:
			return option
	return {}

func test_every_non_setter_with_an_attack_lane_is_an_option() -> void:
	var attackers := _options().map(func(option): return option.attacker)
	check_eq(attackers.size(), 5)
	check(not attackers.has(F.at(tmd, 1)), "not the setter")

func test_a_role_without_an_attack_is_not_an_option() -> void:
	var opposite := _change(4, {"front_attack_lane": Role.Lane.NONE})
	check(_option_for(opposite).is_empty(), "the opposite has no front-row attack")
	check(not TeamAttackStrategy.can_attack(opposite, tmd))
	# The bail-out skips them too: position 4 is first in line.
	check(strategy.choose_attacker(tmd) != opposite)

func test_a_designated_libero_is_never_an_option() -> void:
	var outside := F.at(tmd, 5)
	tmd.liberos.append(outside)
	check(_option_for(outside).is_empty())
	check_eq(RoleResolver.attack_kind(tmd, outside), "other")

func test_attack_spot_follows_the_resolved_lane() -> void:
	# The outside in 2 holds the right; sent to the middle instead, they attack there.
	var outside := F.at(tmd, 2)
	check(CourtGeometry.to_team_relative(_option_for(outside).contact_position, 1.0).z < -1.2, "right side")
	_change(2, {"front_attack_lane": Role.Lane.MIDDLE})
	var option := _option_for(outside)
	# M14.1: the middle lane is the quick's, in front of the setter.
	var quick_z: float = float(strategy.attack_strategy.centre_lane_z("middle"))
	check(absf(CourtGeometry.to_team_relative(option.contact_position, 1.0).z - quick_z) < 0.01, "middle")
	check_eq(option.attack_lane, "middle")

func test_back_row_middle_attacks_from_behind_the_three_metre_line() -> void:
	var middle := F.at(tmd, 6)
	check_eq(F.kind(tmd, middle), F.MB)
	check_eq(strategy.attack_strategy.attack_role_bucket(middle, tmd), "back_middle")
	check(strategy.attack_strategy.attack_transition_local(middle, tmd).x > CourtGeometry.ATTACK_LINE)
	check_eq(_option_for(middle).court_bucket, "back")

func test_set_preferences_group_attackers_by_role() -> void:
	strategy.prefer_front_court_sets = 1.0
	strategy.prefer_back_court_sets = 1.0
	strategy.prefer_middle_sets = 2.0
	strategy.prefer_outside_sets = 3.0
	check_eq(_option_for(F.at(tmd, 3)).tendency_weight, 2.0, "middle")
	check_eq(_option_for(F.at(tmd, 4)).tendency_weight, 3.0, "opposite")
	check_eq(_option_for(F.at(tmd, 3)).role_bucket, "middle")
	check(tmd.get_best_middle_attacker() in [F.at(tmd, 3), F.at(tmd, 6)], "serve targeting finds a middle by role")
