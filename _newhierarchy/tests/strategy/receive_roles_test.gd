extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M5d: serve receive reads roles. Who receives, which zone they cover and what
## non-receivers do come from each player's resolved behaviours, so changing a role
## changes the decision. (role_templates_test checks the default 5-1 still matches the
## old label rules.)

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")
const Role = preload("res://_newhierarchy/simulation/team/roles/PlayerRoleDefinition.gd")

var team_data: TeamData
var tmd: TeamMatchData
var receive: TeamReceiveStrategy

func before_each() -> void:
	team_data = F.team(F.FIVE_ONE)
	tmd = F.match_data(team_data)
	receive = team_data.teamStrategy.receive_strategy

## A match-only change to the role of whoever stands in `rotation_position`.
func _change(rotation_position: int, changes: Dictionary) -> AthleteStats:
	var athlete := F.at(tmd, rotation_position)
	var exception := PlayerRoleException.new()
	exception.slot = RoleResolver.slot_for(tmd, athlete)
	exception.changes = changes
	tmd.role_exceptions.append(exception)
	return athlete

func _landing(local: Vector3) -> Vector3:
	return CourtGeometry.to_world(local, 1.0)

func test_receivers_come_from_receive_priority() -> void:
	var opposite := _change(4, {"receive_priority": Role.ReceivePriority.NONE})
	var middle := _change(3, {"receive_priority": Role.ReceivePriority.PRIMARY})
	var receivers := tmd.get_serve_receive_candidates()
	check(not receivers.has(opposite), "the opposite stepped out of reception")
	check(receivers.has(middle), "the middle stepped in")
	var spot := tmd.get_phase_position_for_player(opposite, "receive", 1.0)
	check(receive.choose_passer_for_ball(tmd, spot, 1.0) != opposite, "a serve straight at the opposite goes to a receiver")

func test_secondary_receivers_only_when_no_primary() -> void:
	for position in [2, 4, 5]:
		_change(position, {"receive_priority": Role.ReceivePriority.NONE})
	# Only the setter (SECONDARY in the template) is left.
	check_eq(tmd.get_serve_receive_candidates(), [F.at(tmd, 1)] as Array[AthleteStats])
	_change(1, {"receive_priority": Role.ReceivePriority.NONE})
	check_eq(tmd.get_serve_receive_candidates().size(), 6, "nobody receives: everyone must")

func test_zones_split_the_court_in_thirds() -> void:
	check_eq(TeamReceiveStrategy.zone_for(Vector3(6, 0, 3)), Role.ReceiveZone.LEFT)
	check_eq(TeamReceiveStrategy.zone_for(Vector3(6, 0, 0)), Role.ReceiveZone.MIDDLE)
	check_eq(TeamReceiveStrategy.zone_for(Vector3(6, 0, -3)), Role.ReceiveZone.RIGHT)

func test_a_zoned_receiver_leaves_other_thirds_to_the_rest() -> void:
	# A serve onto the outside in 2's spot: they take it unless their zone excludes it.
	var outside := F.at(tmd, 2)
	var spot := tmd.get_phase_position_for_player(outside, "receive", 1.0)
	var landing_zone := TeamReceiveStrategy.zone_for(CourtGeometry.to_team_relative(spot, 1.0))
	check_eq(receive.choose_passer_for_ball(tmd, spot, 1.0), outside)
	var elsewhere := Role.ReceiveZone.LEFT if landing_zone != Role.ReceiveZone.LEFT else Role.ReceiveZone.RIGHT
	_change(2, {"receive_zone": elsewhere})
	check(receive.choose_passer_for_ball(tmd, spot, 1.0) != outside, "zoned out of that third")
	# If every receiver is zoned away from the landing third, the nearest still takes it.
	for position in [4, 5]:
		_change(position, {"receive_zone": elsewhere})
	check_eq(receive.choose_passer_for_ball(tmd, spot, 1.0), outside)

func test_non_receivers_prepare_as_their_role_says() -> void:
	# The middle in 3 releases to set (as a 4-2 front-row setter might); the opposite in 4
	# stays back like a libero.
	var middle := _change(3, {"receive_preparation": Role.Preparation.SET_SECOND_BALL})
	var opposite := _change(4, {"receive_preparation": Role.Preparation.NONE})
	var strategy := team_data.teamStrategy
	check_eq(strategy.receive_transition_local(tmd, middle, 1.0), strategy.setting_strategy.setter_window_local(tmd, middle))
	check_eq(strategy.receive_transition_local(tmd, opposite, 1.0), strategy.block_strategy.backcourt_defence_local(opposite))
	check_eq(PlayerMovementPlanner._receive_preparation(tmd, middle), Role.Preparation.SET_SECOND_BALL)
	var setter := F.at(tmd, 1)
	check_eq(PlayerMovementPlanner._transition_target(tmd, setter, 1.0, _landing(Vector3(2, 0, 1))), _landing(Vector3(2, 0, 1)),
		"the setter heads for the pass")
