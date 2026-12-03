extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5e: the second ball reads roles. Who sets (and who stands in when the setter played
## the first ball) comes from resolved `set_priority`, so changing a role changes it.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

var team_data: TeamData
var tmd: TeamMatchData
var strategy: TeamStrategy

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)
	strategy = team_data.team_strategy

func _change(rotation_position: int, changes: Dictionary) -> AthleteData:
	var athlete := F.at(tmd, rotation_position)
	var exception := PlayerRoleException.new()
	exception.slot = RoleResolver.slot_for(tmd, athlete)
	exception.changes = changes
	tmd.role_exceptions.append(exception)
	return athlete

func _set_rating(athlete: AthleteData, value: float) -> void:
	var untyped: Variant = athlete
	untyped["set"] = value

func test_the_primary_setter_sets() -> void:
	check_eq(strategy.choose_setter(tmd), F.at(tmd, 1))
	# The opposite becomes the setter and the setter steps back to emergency duty.
	var opposite := _change(4, {"set_priority": Role.SetPriority.PRIMARY})
	_change(1, {"set_priority": Role.SetPriority.EMERGENCY})
	check_eq(strategy.choose_setter(tmd), opposite)

func test_stand_in_when_the_setter_played_the_first_ball() -> void:
	var setter := F.at(tmd, 1)
	var best_hands := F.at(tmd, 6)
	_set_rating(best_hands, 80.0)
	check_eq(strategy.choose_setter(tmd, null, setter), best_hands, "no backup: the best hands")
	var backup := _change(4, {"set_priority": Role.SetPriority.BACKUP})
	check_eq(strategy.choose_setter(tmd, null, setter), backup, "the designated backup goes first")
	check_eq(strategy.choose_setter(tmd, null, F.at(tmd, 2)), setter, "someone else's first contact changes nothing")

func test_players_without_a_set_priority_stand_in_last() -> void:
	var setter := F.at(tmd, 1)
	var best_hands := _change(5, {"set_priority": Role.SetPriority.NONE})
	_set_rating(best_hands, 99.0)
	_set_rating(F.at(tmd, 3), 70.0)
	check_eq(strategy.choose_setter(tmd, null, setter), F.at(tmd, 3), "emergency setters before non-setters")

func test_fixed_position_setter_hands_over_after_the_first_ball() -> void:
	# The match plays with its own copy of the strategy.
	var fixed_strategy := tmd.strategy
	fixed_strategy.preferred_setter_system = TeamStrategy.SetterSystem.FIXED_POSITION_SETTER
	fixed_strategy.fixed_setter_position = 3
	check_eq(fixed_strategy.choose_setter(tmd), F.at(tmd, 3))
	check_eq(fixed_strategy.choose_setter(tmd, null, F.at(tmd, 3)), F.at(tmd, 1), "the role's primary setter takes over")

func test_primary_setters_head_for_the_setting_window() -> void:
	var middle := _change(3, {"set_priority": Role.SetPriority.PRIMARY})
	check_eq(strategy.phase_local_target(middle, tmd, "set"), strategy.setting_strategy.setter_window_local(tmd, middle))
	check_eq(strategy.phase_local_target(F.at(tmd, 2), tmd, "set"), strategy.attack_strategy.attack_transition_local(F.at(tmd, 2)))

func test_works_without_match_data() -> void:
	check_eq(strategy.choose_setter(null), team_data.court_players[0])
