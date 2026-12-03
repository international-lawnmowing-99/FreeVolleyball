extends SceneTree

## Run by match/standalone_sim_test.gd in a separate Godot process. Its own
## script dependencies compile before any autoload exists, so if the simulation
## (even indirectly, through a typed reference) needs Console or another UI
## autoload, compilation fails and the process exits non-zero.

func _initialize() -> void:
	var names: Array[String] = ["Ana", "Bea"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, names, names)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, names, names)
	var sim := MatchSimulation.new(team_a, team_b, 1)
	var point: Dictionary = sim.play_point()
	print("STANDALONE_OK" if point.get("type", "") == "point_complete" else "STANDALONE_BAD_RESULT")
	quit(0 if point.get("type", "") == "point_complete" else 2)
