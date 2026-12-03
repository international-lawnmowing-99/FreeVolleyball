extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M12 change 2: the movement model the planner and the engine share (agreed values:
## acceleration 10 m/s², reaction 0.2–0.3 s by game_read, top speed from `speed`, a shuffle
## for short moves and a run for long ones, a lunge that reaches further at a cost).

func test_reaction_is_a_fifth_to_three_tenths_of_a_second() -> void:
	var sharp := _athlete(6.5, 1.0)
	var slow := _athlete(6.5, 0.0)
	check(is_equal_approx(MovementModel.reaction_time(sharp), 0.2), "a perfect reader reacts in 0.2 s")
	check(is_equal_approx(MovementModel.reaction_time(slow), 0.3), "a poor reader in 0.3 s")
	check(MovementModel.reaction_time(sharp, 0.0) > MovementModel.reaction_time(sharp), "an unreadable ball takes longer")

func test_short_moves_are_shuffles_and_long_ones_runs() -> void:
	var athlete := _athlete(6.5, 0.7)
	check_eq(MovementModel.footwork(athlete, 1.0), "shuffle", "a step or two: shuffle")
	check_eq(MovementModel.footwork(athlete, 5.0), "run", "across the court: turn and run")

func test_acceleration_and_top_speed() -> void:
	var athlete := _athlete(6.5, 0.7)
	check(absf(MovementModel._accelerated(6.5, 0.5) - 1.25) < 1e-6, "half a second at 10 m/s²: 1.25 m")
	var long := MovementModel.distance_in(athlete, 3.0)
	check(long < 6.5 * 3.0 and long > 6.5 * 2.0, "never faster than top speed (%.2f m in 3 s)" % long)
	var fast := _athlete(7.5, 0.7)
	check(MovementModel.distance_in(fast, 1.5) > MovementModel.distance_in(athlete, 1.5), "a faster player covers more")
	for distance in [0.5, 2.0, 4.0, 8.0]:
		var time := MovementModel.cover_time(athlete, distance)
		check(absf(MovementModel.distance_in(athlete, time) - distance) < 1e-3, "cover_time and distance_in agree at %.1f m" % distance)

func test_a_lunge_reaches_further_at_a_cost() -> void:
	var athlete := _athlete(6.5, 0.7)
	var on_feet := MovementModel.distance_in(athlete, 1.0 - MovementModel.reaction_time(athlete))
	check(is_equal_approx(MovementModel.reach_in(athlete, 1.0), on_feet + MovementModel.LUNGE_REACH), "reach is moving plus the lunge")
	check_eq(MovementModel.lunge_share(athlete, on_feet * 0.5, 1.0), 0.0, "no lunge for a ball they get to")
	check(MovementModel.lunge_share(athlete, on_feet + 0.8, 1.0) > 0.4, "half a lunge further")
	var easy := PassAttempt.touch_chance_for(athlete, {"read_time": 1.0, "readability": 1.0}, 1.0)
	var far := PassAttempt.touch_chance_for(athlete, {"read_time": 1.0, "readability": 1.0}, on_feet + 1.5)
	check(easy > far, "the engine's touch chance falls with distance (%.2f vs %.2f)" % [easy, far])

func test_blockers_shuffle_along_the_net() -> void:
	var athlete := _athlete(6.5, 0.7)
	check(MovementModel.shuffle_distance_in(athlete, 1.0) < MovementModel.distance_in(athlete, 1.0),
		"facing the net is slower than turning and running")

func _athlete(speed: float, read: float) -> AthleteData:
	var athlete := AthleteData.new()
	athlete.speed = speed
	athlete.game_read = read
	return athlete
