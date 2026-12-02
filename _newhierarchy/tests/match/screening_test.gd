extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M6c: screening (rule 12.5). A grouped formation across the receivers' view of the hit
## and the early flight is a serve fault; a spread formation, a single player, or a group
## the sight lines miss is legal.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

const CONTACT := Vector3(-9.9, 1.0, -3.0)  # an underarm serve, struck low
const TARGET := Vector3(6.0, 0.0, 0.0)

## Puts positions 2 and 6 of the serving team where the test says, as the serve is hit.
class ScreenStrategy extends TeamStrategy:
	var spots := {}
	func phase_local_target(athlete: AthleteStats, team_match_data: TeamMatchData, phase: String,
			highlighted_player: AthleteStats = null, _has_ball_control: bool = false) -> Vector3:
		if phase == "serve_hit" and spots.has(int(athlete.rotationPosition)):
			return spots[int(athlete.rotationPosition)]
		return super(athlete, team_match_data, phase, highlighted_player, _has_ball_control)


func test_a_group_across_the_view_screens_the_serve() -> void:
	var receiver := _player(1.8, Vector3(6.5, 0.0, -1.5))
	var velocity := _velocity()
	var screen := [_on_line(receiver, 0.92, 2.0), _on_line(receiver, 0.86, 2.0)]
	var result := Screening.check(CONTACT, velocity, 1.0, screen, [receiver])
	check(bool(result["screened"]), "two grouped players across the view screen the serve")
	check_eq(result["screeners"].size(), 2, "both are in the screen")

func test_one_player_is_not_a_screen() -> void:
	var receiver := _player(1.8, Vector3(6.5, 0.0, -1.5))
	var result := Screening.check(CONTACT, _velocity(), 1.0, [_on_line(receiver, 0.92, 2.0)], [receiver])
	check_false(bool(result["screened"]), "a single player standing is not a screen")

func test_a_spread_formation_is_legal() -> void:
	var receiver := _player(1.8, Vector3(6.5, 0.0, -1.5))
	var near := _on_line(receiver, 0.92, 2.0)
	var far := _on_line(receiver, 0.55, 2.0)  # on the line, but nowhere near the other
	var result := Screening.check(CONTACT, _velocity(), 1.0, [near, far], [receiver])
	check_false(bool(result["screened"]), "players spread out don't stand grouped")

func test_a_group_the_sight_lines_miss_is_legal() -> void:
	var receiver := _player(1.8, Vector3(6.5, 0.0, -1.5))
	var a := _on_line(receiver, 0.92, 2.0)
	var b := _on_line(receiver, 0.86, 2.0)
	a["position"].z += 1.5
	b["position"].z += 1.5
	check_false(bool(Screening.check(CONTACT, _velocity(), 1.0, [a, b], [receiver])["screened"]), "beside the view")
	var high := CONTACT
	high.y = 2.6  # an overhand serve: the hit is above their heads
	var over := Screening.check(high, BallFlight.velocity_for_speed(high, TARGET, 16.0, false), 1.0,
		[_on_line(receiver, 0.92, 2.0), _on_line(receiver, 0.86, 2.0)], [receiver])
	check_false(bool(over["screened"]), "a hit above the group's heads is visible")

func test_a_screened_serve_is_a_serve_fault() -> void:
	var sim := MatchSimulation.new(_team("Alpha", 21), _team("Bravo", 121), 21)
	var ctx := sim._create_rally_context()
	var serving := ctx.serving_team_match_data
	var serving_side := ctx.court_side_for(ctx.serving_team)
	var receiving_side := ctx.court_side_for(ctx.receiving_team)
	var receiver_athlete: AthleteStats = ctx.receiving_team_match_data.court_players[0]
	var receiver := {"athlete": receiver_athlete,
		"position": ctx.receiving_team_match_data.get_phase_position_for_player(receiver_athlete, "receive", receiving_side)}
	var contact := CourtGeometry.to_world(Vector3(9.9, 1.0, 0.0), serving_side)
	var velocity := BallFlight.velocity_for_speed(contact, CourtGeometry.to_world(Vector3(6.0, 0.0, 0.0), receiving_side), 16.0, false)

	var strategy := ScreenStrategy.new(serving.team)
	strategy.configure_system(serving.team.active_system)
	# Two players shoulder to shoulder just in front of the server, across the receiver's view.
	var base := _line_point(receiver["position"], contact, 0.955)
	var across := Vector3(contact.z - receiver["position"].z, 0.0, receiver["position"].x - contact.x).normalized()
	for entry in [[2, -0.15], [6, 0.25]]:
		var spot: Vector3 = base + across * float(entry[1])
		serving.court_players[int(entry[0]) - 1].height = 2.0
		strategy.spots[int(entry[0])] = CourtGeometry.to_team_relative(spot, serving_side)
	serving.strategy = strategy

	ctx.ball_position = contact
	var outcome := ServeOutcome.new()
	outcome.success = true
	outcome.metadata["action"] = "serve"
	outcome.metadata["result"] = AttemptResults.SERVE_IN_PLAY
	outcome.metadata["projected_velocity"] = velocity
	outcome.metadata["gravity_scale"] = 1.0
	sim.rally_engine._check_screening(ctx, outcome)
	check_eq([outcome.metadata["result"], outcome.metadata.get("fault_kind", "")], [AttemptResults.SERVE_FAULT, "screening"],
		"screened serve faulted")
	check(outcome.point_winner == ctx.receiving_team, "point to the receivers")
	check_eq(outcome.metadata.get("rule", ""), "12.6.2.3", "rule recorded")

func test_seeded_play_and_built_in_systems_never_screen() -> void:
	for system in [RoleTemplates.five_one_system(), RoleTemplates.six_two_system(), RoleTemplates.four_two_system()]:
		for finding in SystemValidator.validate(system):
			check(not str(finding["message"]).contains("screening"), "%s: %s" % [system.display_name, finding["message"]])
	var sim := MatchSimulation.new(_team("Alpha", 22), _team("Bravo", 122), 22)
	for _i in range(60):
		if sim.match_over:
			break
		sim._prepare_pending_rally()
		var ctx: RallyState = sim.pending_rally_result["rally_result"]
		for event in ctx.event_log.events:
			check(str(event.metadata.get("fault_kind", "")) != "screening", "no screening fault in seeded play")
		sim._commit_pending_rally()


func _velocity() -> Vector3:
	return BallFlight.velocity_for_speed(CONTACT, TARGET, 16.0, false)

func _player(height: float, position: Vector3) -> Dictionary:
	var athlete := AthleteStats.new()
	athlete.height = height
	athlete.athlete_id = "p-%s" % str(position)
	return {"athlete": athlete, "position": position}

## A player of `height` standing on the line from the receiver to the contact, `t` of
## the way along it.
func _on_line(receiver: Dictionary, t: float, height: float) -> Dictionary:
	return _player(height, _line_point(receiver["position"], CONTACT, t))

static func _line_point(from: Vector3, to: Vector3, t: float) -> Vector3:
	var point := from.lerp(to, t)
	point.y = 0.0
	return point

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.teamName = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team
