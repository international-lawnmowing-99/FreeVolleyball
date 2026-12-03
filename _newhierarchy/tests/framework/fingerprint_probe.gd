extends SceneTree

## Prints a fingerprint of a few seeded full matches, for checking that a refactor
## leaves the simulation's behaviour unchanged (M4, M5a–M5g). Run it before and after
## the change and compare the output:
##
##   godot --headless -s res://_newhierarchy/tests/framework/fingerprint_probe.gd
##
## It isn't a test, because the fingerprint changes whenever the rally track
## deliberately changes behaviour. The hash covers the same per-rally record as
## `match/determinism_test.gd`.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const SEEDS: Array[int] = [11, 2024]

func _initialize() -> void:
	for seed_value in SEEDS:
		for side in [-1.0, 1.0]:
			print("seed %d side %+d: %s" % [seed_value, int(side), _play(seed_value, side)])
	quit(0)

func _play(seed_value: int, team_a_side: float) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	sim.team_a_initial_side = team_a_side

	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var rallies := 0
	while not sim.match_over and rallies < 400:
		var point: Dictionary = sim.play_point()
		var score_event: Dictionary = point.get("score_event", {}).duplicate()
		if score_event.get("winner") is TeamData:
			score_event["winner"] = (score_event["winner"] as TeamData).team_name
		hashing.update(var_to_bytes({
			"rally_number": point.get("rally_number", 0),
			"winner": point.get("point_winner_name", ""),
			"rally_time": point.get("rally_time", 0.0),
			"score_event": score_event,
			"replay": point.get("replay", {}),
		}))
		rallies += 1
	var sets: PackedStringArray = []
	for set_score in sim.score.previous_set_scores:
		sets.append("%d-%d" % [set_score.get(team_a, 0), set_score.get(team_b, 0)])
	return "%d rallies, sets %s, %s" % [rallies, " ".join(sets), hashing.finish().hex_encode().substr(0, 16)]
