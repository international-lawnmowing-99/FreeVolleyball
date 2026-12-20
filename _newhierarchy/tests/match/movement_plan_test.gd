extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M15: every player has a plan for each phase of the rally, from their speed and vertical
## jump, and is where it says when it says. Seeded matches break none of MovementCheck's rules
## and look right when played back; a plan or a position broken on purpose sets each rule off.

const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const Audit = preload("res://_newhierarchy/tools/replay/movement_audit.gd")

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_a_full_match_moves_like_people"]
const PARALLEL_TESTS := true

func test_a_match_moves_like_people() -> void:
	_check_match(7, MatchFixtures.short_rules())

func test_a_full_match_moves_like_people() -> void:
	_check_match(11, null)

## MovementCheck's errors fail the test by themselves; this looks at what a viewer sees.
func _check_match(seed_value: int, rules: RulesProfile) -> void:
	var sim: MatchSimulation = Audit.make_sim(seed_value, rules)
	while not sim.match_over:
		sim.play_point()
	var faults: Array = Audit.audit(sim.timeline)
	check(sim.timeline.of_type("spike").size() > 10, "rallies were played")
	for fault in faults.slice(0, 5):
		fail("seed %d, rally %d at %.2f s: %s, %s %s" % [seed_value, fault["rally"], fault["time"], fault["kind"], fault["name"], fault["text"]])
	check_eq(faults.size(), 0, "nobody teleports, floats or jumps twice")

func test_the_background_mode_plans_the_same_way() -> void:
	var sim: MatchSimulation = Audit.make_sim(8, MatchFixtures.short_rules())
	sim.record_detail = false
	sim.play_match()
	check(sim.match_over, "played without a movement fault")

func test_a_player_moved_off_their_plan_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var track: PlayerTrack = ctx.tracking_by_athlete[athlete]
	MovementCheck.arrived(ctx, athlete, track, 0.0)
	check(ctx.movement_faults.is_empty(), "where they planned to be: no fault")
	track.position += Vector3(0.0, 0.0, 1.0)
	_expect(ctx, "missed_position", func() -> void: MovementCheck.arrived(ctx, athlete, track, 0.0))

func test_a_plan_from_somewhere_else_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var track: PlayerTrack = ctx.tracking_by_athlete[athlete]
	var elsewhere: Vector3 = PlayerMovementPlanner.motion_of(track).at(0.0) + Vector3(0.0, 0.0, 2.0)
	_plan(ctx, track, PlayerMotion.standing(elsewhere), 1.0)
	_expect(ctx, "jumped_place", func() -> void: MovementCheck.window(ctx, athlete, track))

func test_a_plan_faster_than_the_player_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var track: PlayerTrack = ctx.tracking_by_athlete[athlete]
	var here: Vector3 = PlayerMovementPlanner.motion_of(track).at(0.0)
	var motion := PlayerMotion.standing(here)
	var run := motion.add_move(athlete, here, here + Vector3(0.0, 0.0, 6.0), 0.0)
	run.end = 0.5
	_plan(ctx, track, motion, 0.5)
	_expect(ctx, "too_fast", func() -> void: MovementCheck.window(ctx, athlete, track))

func test_a_jump_above_the_vertical_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var track: PlayerTrack = ctx.tracking_by_athlete[athlete]
	var here: Vector3 = PlayerMovementPlanner.motion_of(track).at(0.0)
	var motion := PlayerMotion.standing(here)
	motion.add_jump(here, here, here, 1.0, float(athlete.vertical_jump) + 0.2)
	_plan(ctx, track, motion, 2.0)
	_expect(ctx, "too_high", func() -> void: MovementCheck.window(ctx, athlete, track))

func test_jumping_again_on_landing_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var track: PlayerTrack = ctx.tracking_by_athlete[athlete]
	var here: Vector3 = PlayerMovementPlanner.motion_of(track).at(0.0)
	var motion := PlayerMotion.standing(here)
	var first := motion.add_jump(here, here, here, 0.5, 0.4)
	motion.add_jump(here, here, here, first.end + SpikeJump.time_to_apex(0.4), 0.4)
	_plan(ctx, track, motion, 2.0)
	_expect(ctx, "no_landing", func() -> void: MovementCheck.window(ctx, athlete, track))

func test_playing_a_ball_out_of_reach_is_an_error() -> void:
	var ctx := _rally()
	var athlete: AthleteData = ctx.tracking_by_athlete.keys()[0]
	var here: Vector3 = PlayerMovementPlanner.motion_of(ctx.tracking_by_athlete[athlete]).at(ctx.movement_time)
	_expect(ctx, "missed_ball", func() -> void: MovementCheck.contact(ctx, athlete, here + Vector3(0.0, 1.0, 3.0), "pass"))
	# With the feet on the floor, a spike's height is out of reach.
	_expect(ctx, "too_low", func() -> void: MovementCheck.contact(ctx, athlete, here + Vector3(0.0, 3.4, 0.0), "attack"))

func _rally() -> RallyState:
	var sim: MatchSimulation = Audit.make_sim(3)
	var ctx := sim._create_rally_context()
	PlayerMovementPlanner.initialise_rally_tracking(ctx)
	ctx.window_start = 0.0
	ctx.movement_time = 0.0
	return ctx

func _plan(ctx: RallyState, track: PlayerTrack, motion: PlayerMotion, until: float) -> void:
	track.window_motion = PlayerMovementPlanner.motion_of(track)
	track.motion = motion
	track.position = motion.at(until)
	ctx.movement_time = until

func _expect(ctx: RallyState, rule: String, broken: Callable) -> void:
	expect_errors("MovementCheck: %s" % rule)
	ctx.movement_faults.clear()
	broken.call()
	var rules := ctx.movement_faults.map(func(fault: Dictionary) -> String: return fault["rule"])
	check(rules.has(rule), "%s is reported (%s)" % [rule, str(rules)])
