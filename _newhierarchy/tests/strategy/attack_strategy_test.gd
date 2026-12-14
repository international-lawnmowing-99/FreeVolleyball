extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M4: TeamAttackStrategy gives attack spots, run-ups, cover and the bail-out attacker.

const F = preload("res://_newhierarchy/tests/strategy/strategy_fixtures.gd")

var team_data: TeamData
var tmd: TeamMatchData
var attack: TeamAttackStrategy

func before_each() -> void:
	team_data = F.team()
	tmd = F.match_data(team_data)
	attack = team_data.team_strategy.attack_strategy

func test_bail_out_goes_to_position_four() -> void:
	check_eq(attack.choose_attacker(tmd), F.at(tmd, 4))

func test_bail_out_never_goes_to_the_setter_or_a_libero() -> void:
	# Setter in 4 and a libero in 2: the next outlet in order is position 3.
	var other := F.team([F.OH, F.L, F.MB, F.S, F.OH, F.MB])
	var other_tmd := F.match_data(other)
	check_eq(other.team_strategy.attack_strategy.choose_attacker(other_tmd), F.at(other_tmd, 3))

## The attack spot of a player of `kind` standing in `position` of a 5-1.
func _bucket(kind: String, position: int) -> String:
	var placed := F.place(kind, position)
	return attack.attack_role_bucket(placed.athlete, placed.match_data)

func _contact(kind: String, position: int) -> Vector3:
	var placed := F.place(kind, position)
	return attack.attack_contact_local(placed.athlete, placed.match_data)

func test_attack_jobs_by_position_and_role() -> void:
	check_eq(_bucket(F.MB, 3), "middle", "middles attack the middle")
	check_eq(_bucket(F.MB, 6), "back_middle", "a back-row middle attacks from behind the 3 m line")
	check_eq(_bucket(F.OH, 4), "outside_left")
	check_eq(_bucket(F.OH, 3), "outside_left", "outsides swing left")
	check_eq(_bucket(F.OH, 2), "opposite_front", "position 2 attacks the right")
	check_eq(_bucket(F.OPP, 4), "opposite_front", "opposites attack the right")
	check_eq(_bucket(F.S, 3), "opposite_front", "a front-row setter in 3 attacks right")
	check_eq(_bucket(F.OH, 5), "back_left")
	check_eq(_bucket(F.OH, 6), "back_middle")
	check_eq(_bucket(F.OPP, 1), "back_right")
	check_eq(attack.attack_role_bucket(null), "back_middle")

func test_contact_spots_are_at_the_net_for_the_front_row_and_behind_the_attack_line_for_the_back() -> void:
	check(_contact(F.OH, 4).x < CourtGeometry.ATTACK_LINE)
	check(_contact(F.OH, 6).x > CourtGeometry.ATTACK_LINE)

func test_runup_starts_behind_the_contact_and_inside_the_court() -> void:
	var placed := F.place(F.OH, 4)
	var hitter: AthleteData = placed.athlete
	var contact := Vector3(1.1, 0.0, 6.0)
	var start := attack.attack_runup_start_local(contact, hitter)
	check(start.x > contact.x and start.x <= 8.3, "run-up depth %s" % start)
	check(is_equal_approx(start.z, 4.15), "clamped inside the sideline: %s" % start)
	check_eq(attack.attack_runup_start_local(Vector3.ZERO, hitter, placed.match_data), attack.attack_transition_local(hitter, placed.match_data),
		"no contact point: wait at the attack spot")

func test_approach_time_grows_with_distance_and_falls_with_speed() -> void:
	var hitter := F.athlete("O", 4)
	var near := attack.attack_approach_time(Vector3(5, 0, 3), Vector3(5.5, 0, 3), hitter)
	var far := attack.attack_approach_time(Vector3(8, 0, -3), Vector3(5.5, 0, 3), hitter)
	check(far > near)
	var quick := F.athlete("Q", 4, {"speed": 8.0})
	check(attack.attack_approach_time(Vector3(8, 0, -3), Vector3(5.5, 0, 3), quick) < far)

func test_cover_surrounds_the_hitter_and_front_row_stays_off_the_net() -> void:
	var contact_local := Vector3(1.1, 0.0, 4.0)
	var option := {"contact_position": CourtGeometry.to_world(contact_local, -1.0)}
	for player in tmd.court_players:
		var cover := attack.attack_cover_local(player, -1.0, option)
		check(cover.x > contact_local.x, "%s covers behind the hitter" % player.first_name)
		if CourtCoordinateSystem.is_front_court(player.rotation_position):
			check(cover.x >= 2.7, "front-row cover at %s" % cover)

func test_cover_mirrors_between_sides() -> void:
	var contact_local := Vector3(1.1, 0.0, 4.0)
	var player := F.at(tmd, 3)
	check_eq(
		attack.attack_cover_local(player, -1.0, {"contact_position": CourtGeometry.to_world(contact_local, -1.0)}),
		attack.attack_cover_local(player, 1.0, {"contact_position": CourtGeometry.to_world(contact_local, 1.0)})
	)

## M14.1: the quick is hit in front of the setter's target, not on it, and the pipe runs a
## lane of its own, so the two approaches don't cross; both follow the setter's target.
func test_the_quick_and_the_pipe_have_their_own_lanes() -> void:
	var setter_z: float = team_data.team_strategy.setter_target_local().z
	var quick: Vector3 = _contact(F.MB, 3)
	var pipe: Vector3 = _contact(F.OH, 6)
	check(quick.z - setter_z >= 0.9, "the quick is in front of the setter: %.2f against %.2f" % [quick.z, setter_z])
	check(absf(quick.z - pipe.z) >= 1.5, "the pipe's lane is apart from the quick's: %.2f and %.2f" % [quick.z, pipe.z])
	var placed := F.place(F.MB, 3)
	var runup: Vector3 = attack.attack_runup_start_local(quick, placed.athlete, placed.match_data)
	check(is_equal_approx(runup.z, quick.z), "the middle runs up in their lane")
	team_data.team_strategy.playing_system().set_setter_target(Vector3(1.2, 0.0, -1.0))
	check(is_equal_approx(attack.centre_lane_z("middle"), 0.0), "a quick in front of a moved setter")
