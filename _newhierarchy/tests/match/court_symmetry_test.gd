extends "res://_newhierarchy/tests/framework/TestCase.gd"

## The court is symmetric: if team A starts on the other side of the net, every
## rally must play out identically, just rotated 180 degrees about the net
## (world x and z negated). Any asymmetry means some code converts between
## world and team-relative coordinates inconsistently.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_rallies_mirror_for_another_seed"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 40
const SEEDS: Array[int] = [2024, 7]
const TOLERANCE := 0.0005
## Each test plays its own matches, so the runner may run them in parallel.
const PARALLEL_TESTS := true

func test_rallies_mirror_when_sides_swap() -> void:
	_check_mirror(SEEDS[0])

func test_rallies_mirror_for_another_seed() -> void:
	_check_mirror(SEEDS[1])

func _check_mirror(seed_value: int) -> void:
	var mismatches: Array[String] = []
	var left := _play(-1.0, seed_value)
	var right := _play(1.0, seed_value)
	for i in range(RALLIES):
		_compare(left[i], right[i], "seed %d rally %d" % [seed_value, i + 1], mismatches)
		if mismatches.size() >= 8:
			break
	for mismatch in mismatches:
		fail(mismatch)

func _play(team_a_side: float, seed_value: int) -> Array:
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
	var replays: Array = []
	for _i in range(RALLIES):
		var point: Dictionary = sim.play_point()
		replays.append({"winner": point.get("point_winner_name", ""), "replay": point.get("replay", {})})
	return replays

func _compare(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if out.size() >= 8:
		return
	if a is Dictionary and b is Dictionary:
		if a.has("x") and a.has("z") and b.has("x") and b.has("z"):
			_compare_position(Vector3(a.x, a.get("y", 0.0), a.z), Vector3(b.x, b.get("y", 0.0), b.z), path, out)
			return
		for key in a.keys():
			if not b.has(key):
				out.append("%s.%s missing after side swap" % [path, key])
				continue
			var child_path := "%s.%s" % [path, key]
			if (str(key) == "side" or str(key).ends_with("_side")) and (typeof(a[key]) == TYPE_FLOAT or typeof(a[key]) == TYPE_INT):
				if absf(float(a[key]) + float(b[key])) > TOLERANCE:
					out.append("%s: %s should negate, got %s" % [child_path, a[key], b[key]])
				continue
			if str(key) == "path" and a[key] is Array and b[key] is Array:
				_compare_path(a[key], b[key], child_path, out)
				continue
			_compare(a[key], b[key], child_path, out)
	elif a is Array and b is Array:
		if a.size() != b.size():
			out.append("%s: %d entries vs %d after side swap" % [path, a.size(), b.size()])
			return
		for i in range(a.size()):
			_compare(a[i], b[i], "%s[%d]" % [path, i], out)
	elif a is Vector3 and b is Vector3:
		_compare_position(a, b, path, out)
	elif typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT:
		if absf(float(a) - float(b)) > TOLERANCE:
			out.append("%s: %s vs %s after side swap" % [path, a, b])

## A movement path's waypoints ([time, x, y, z], M12): the same times, mirrored places.
func _compare_path(a: Array, b: Array, path: String, out: Array[String]) -> void:
	if a.size() != b.size():
		out.append("%s: %d waypoints vs %d after side swap" % [path, a.size(), b.size()])
		return
	for i in range(a.size()):
		if absf(float(a[i][0]) - float(b[i][0])) > TOLERANCE:
			out.append("%s[%d]: time %s vs %s after side swap" % [path, i, a[i][0], b[i][0]])
		_compare_position(Vector3(a[i][1], a[i][2], a[i][3]), Vector3(b[i][1], b[i][2], b[i][3]), "%s[%d]" % [path, i], out)

func _compare_position(a: Vector3, b: Vector3, path: String, out: Array[String]) -> void:
	var mirrored := Vector3(-a.x, a.y, -a.z)
	if mirrored.distance_to(b) > TOLERANCE:
		out.append("%s: %s should mirror to %s, got %s" % [path, a, mirrored, b])
