extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M14: momentum and commitment. A player in the air comes down before they can go
## anywhere new; one running the other way brakes first; one already going that way
## carries their speed on. The engine's reach (MovementModel.reach_moving) follows the
## same rules.

func _athlete() -> AthleteData:
	var athlete := AthleteData.new()
	athlete.speed = 6.0
	athlete.vertical_jump = 0.8
	athlete.game_read = 0.5
	return athlete

func _track() -> PlayerTrack:
	var track := PlayerTrack.new()
	track.team_side = 1.0
	track.position = Vector3(6.0, 0.0, 0.0)
	return track

func test_standing_reach_is_unchanged() -> void:
	var athlete := _athlete()
	check(is_equal_approx(MovementModel.reach_moving(athlete, 1.0, 1.0, 0.0, 0.0, 0.0), MovementModel.reach_in(athlete, 1.0)),
		"standing: the usual reach")
	var standing := MovementModel.reach_in(athlete, 1.0)
	check(MovementModel.reach_moving(athlete, 1.0, 1.0, 0.0, 0.0, 0.8) < standing, "in the air: less")
	check(MovementModel.reach_moving(athlete, 1.0, 1.0, 5.0, -5.0, 0.0) < standing, "running away: less")
	check(MovementModel.reach_moving(athlete, 1.0, 1.0, 5.0, 5.0, 0.0) > standing, "running towards it: more")

func test_a_player_in_the_air_lands_before_moving_on() -> void:
	var athlete := _athlete()
	var track := _track()
	PlayerMovementPlanner._apply_jump_recovery_plan(track, athlete, Vector3(6.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0),
		Vector3(1.0, 0.0, 0.0), Vector3(0.6, 0.0, 0.0), Vector3(0.6, 0.0, 0.0), 0.8, "set", "decoy_approach", "decoy_then_cover",
		0.0, 1.2)
	var jump: Callable = track.motion
	var mid_air: float = (track.takeoff_time + track.landing_time) * 0.5
	var landing: float = track.landing_time
	PlayerMovementPlanner._apply_ground_plan(track, athlete, Vector3(6.0, 0.0, 3.0), "attack", "attack_cover", "cover", mid_air, mid_air + 2.0)
	var before_landing: float = landing + MovementModel.LANDING_RECOVERY - 0.01
	check((track.motion.call(before_landing) as Vector3).is_equal_approx(jump.call(before_landing)), "still on the jump's path")
	check(track.expected_arrival_time > landing + MovementModel.LANDING_RECOVERY, "arrives after landing")

func test_running_the_other_way_brakes_first() -> void:
	var athlete := _athlete()
	var away := _track()
	var toward := _track()
	for track in [away, toward]:
		track.position = Vector3(1.0, 0.0, 0.0)
		track.movement_complete = true
		PlayerMovementPlanner._apply_ground_plan(track, athlete, Vector3(7.0, 0.0, 0.0), "set", "off_ball_adjust", "go", 0.0, 0.8, false)
	# At 0.8 s both are running deep at speed: one is sent on, the other back to the net.
	PlayerMovementPlanner._apply_ground_plan(away, athlete, Vector3(1.0, 0.0, 0.0), "attack", "attack_cover", "back", 0.8, 3.0)
	PlayerMovementPlanner._apply_ground_plan(toward, athlete, Vector3(8.0, 0.0, 0.0), "attack", "attack_cover", "on", 0.8, 3.0)
	var reaction := MovementModel.reaction_time(athlete)
	var after_reaction: Vector3 = away.motion.call(0.8 + reaction + 0.05)
	var a_bit_later: Vector3 = away.motion.call(0.8 + reaction + 0.15)
	check(a_bit_later.x > after_reaction.x - 0.001, "still sliding deep while braking: %s then %s" % [after_reaction, a_bit_later])
	var standing_time := MovementModel.cover_time(athlete, away.motion.call(0.8 + reaction).distance_to(Vector3(1.0, 0.0, 0.0)))
	check(away.expected_arrival_time - (0.8 + reaction) > standing_time, "slower than from standing")
	check(toward.footwork == "run", "carries on running")
