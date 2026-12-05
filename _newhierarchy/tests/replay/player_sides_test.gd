extends "res://_newhierarchy/tests/framework/TestCase.gd"

## R2b.1: in the timeline, nobody stands more than a metre into the other team's half. The
## ball reaching the floor (a "landing") used to place its last sender at the ball, so the
## spiker was drawn deep in the opponents' court at every kill.

const Fixtures := preload("res://_newhierarchy/tests/framework/MatchFixtures.gd")
const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func test_players_stay_on_their_own_side() -> void:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(a, b, 7, null, Fixtures.short_rules(2, 15, 9))
	sim.play_match()
	var side := {}
	var landings := 0
	var crossed: Array = []
	for event in sim.timeline.events:
		if event.type == "rally_start":
			side = {}
			for team in ["a", "b"]:
				var sum := 0.0
				for player in event.players:
					if player["team"] == team:
						sum += (player["position"] as Vector3).x
				side[team] = signf(sum)
		if event.rally == 0 or side.is_empty():
			continue
		if event.type == "landing":
			landings += 1
		for player in event.players:
			if (player["position"] as Vector3).x * float(side[player["team"]]) < -1.0:
				crossed.append("%s rally %d %s" % [event.type, event.rally, player["name"]])
	check(landings > 0, "the match has balls landing")
	check(crossed.is_empty(), "nobody more than 1 m into the other half (%s)" % str(crossed.slice(0, 3)))
