extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N4: the between-rally decision clock. The next rally waits until both managers are
## ready or the clock runs out; a timeout stops the clock for its length.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")
const MatchFixtures = preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")

func test_the_clock_waits_for_both_or_runs_out() -> void:
	var server := RoomManager.new(ServerMain.teams_for_seed, MatchFixtures.short_rules())
	var room := server.create_room(9)
	room.join("h", "a")
	room.join("g", "b")
	# Answer every decision with the AI's choice so the room never waits on one.
	room.sim.set_decision_provider("a", DecisionProvider.new())
	room.sim.set_decision_provider("b", DecisionProvider.new())
	room.decision_clock = 10.0
	check(room.tick(0.0).is_empty(), "the clock starts; nothing yet")
	room.ready("h", 1.0)
	check_eq(room.sim.rally_number, 0, "one manager ready isn't enough")
	room.ready("g", 2.0)
	check_eq(room.sim.rally_number, 1, "both ready: the rally is played")
	check(room.tick(5.0).is_empty() and room.sim.rally_number == 1, "the next waits")
	room.tick(12.5)
	check_eq(room.sim.rally_number, 2, "until the clock runs out")
	room.pause_clock(30.0)
	room.tick(30.0)
	check_eq(room.sim.rally_number, 2, "a timeout stops the clock")
	room.tick(53.0)
	check_eq(room.sim.rally_number, 3, "for its length, then it runs out again")
	var replies := server.tick(100.0)
	check(not replies.is_empty() and room.sim.rally_number == 4, "the server runs every room's clock")
