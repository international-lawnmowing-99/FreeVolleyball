extends "res://_newhierarchy/tests/framework/TestCase.gd"

## F6: the same seed and inputs must give the same match. Plays a block of
## seeded rallies twice from scratch (squad generation included) and requires
## the same score and the same hash of everything the sim recorded.
##
## There is no match-level replay record yet, so the hash covers what the sim
## already returns per rally: the point result (winner, rally time, score event)
## and the `replay` payload from `RallyState.build_replay_data()`, which carries
## the rally's event log, ball touches and court snapshots. It holds only plain
## values (no object references), so `var_to_bytes` is a stable, exact
## serialisation: floats are compared bit for bit, and a change in dictionary
## insertion order also changes the hash, which is what we want, since that
## order is itself sim behaviour. `SimulationEventLog` is left out: its entries
## hold object references, repeat what the replay records, and are printed.
##
## 60 rallies rather than a full match keeps this quick (a match is 4-8 s
## headless) while still crossing a set boundary and a change of ends.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := [
	"test_another_seed_gives_identical_rallies",
	"test_same_seed_gives_identical_rallies_on_the_other_side",
	"test_different_seeds_give_different_rallies",
]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 60
const SEEDS: Array[int] = [11, 2024]

## One play of each (seed, side), kept so the last test needn't play them again.
var _first_plays: Dictionary = {}

func test_same_seed_gives_identical_rallies() -> void:
	_check_repeatable(SEEDS[0], -1.0)

func test_another_seed_gives_identical_rallies() -> void:
	_check_repeatable(SEEDS[1], -1.0)

func test_same_seed_gives_identical_rallies_on_the_other_side() -> void:
	# Starting ends are part of the input; the court symmetry test checks that the
	# two sides mirror, this checks each is repeatable on its own.
	_check_repeatable(SEEDS[0], 1.0)

func test_different_seeds_give_different_rallies() -> void:
	# Guards against a hash that ignores the replay (it would trivially match).
	check(_first_play(SEEDS[0], -1.0).hash != _first_play(SEEDS[1], -1.0).hash, "different seeds should not give identical replays")

func _check_repeatable(seed_value: int, team_a_side: float) -> void:
	var first := _first_play(seed_value, team_a_side)
	var second := _play(seed_value, team_a_side)
	check_eq(second.score, first.score, "seed %d: score differs between runs" % seed_value)
	check_eq(second.hash, first.hash, "seed %d: replay hash differs between runs" % seed_value)
	if second.hash != first.hash:
		_report_first_difference(first.rallies, second.rallies, seed_value)

func _first_play(seed_value: int, team_a_side: float) -> Dictionary:
	var key := [seed_value, team_a_side]
	if not _first_plays.has(key):
		_first_plays[key] = _play(seed_value, team_a_side)
	return _first_plays[key]

func _play(seed_value: int, team_a_side: float) -> Dictionary:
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
	var rallies: Array[Dictionary] = []
	for _i in range(RALLIES):
		if sim.match_over:
			break
		var point: Dictionary = sim.play_point()
		var record := {
			"rally_number": point.get("rally_number", 0),
			"winner": point.get("point_winner_name", ""),
			"rally_time": point.get("rally_time", 0.0),
			"score_event": _plain_score_event(point.get("score_event", {})),
			"replay": point.get("replay", {}),
		}
		hashing.update(var_to_bytes(record))
		rallies.append(record)

	var score := "%d-%d %s %s" % [
		sim.score.points[team_a], sim.score.points[team_b],
		str(sim.score.sets_won.values()), str(sim.score.previous_set_scores.size())
	]
	return {
		"score": score,
		"hash": hashing.finish().hex_encode(),
		"rallies": rallies,
	}

## Set and match ends carry the winning TeamData in "winner". var_to_bytes
## encodes an object by its instance id, which changes from run to run, so
## hash the team's name instead.
func _plain_score_event(score_event: Dictionary) -> Dictionary:
	var plain := score_event.duplicate()
	if plain.get("winner") is TeamData:
		plain["winner"] = (plain["winner"] as TeamData).team_name
	return plain

## Readable text for a rally record, used only to point at the first difference
## when the hashes disagree. Keys are sorted so the diff shows changed values.
func _serialise(value: Variant) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort_custom(func(a, b): return str(a) < str(b))
			var parts: PackedStringArray = []
			for key in keys:
				parts.append("%s:%s" % [str(key), _serialise(value[key])])
			return "{" + ",".join(parts) + "}"
		TYPE_ARRAY:
			var parts: PackedStringArray = []
			for item in value:
				parts.append(_serialise(item))
			return "[" + ",".join(parts) + "]"
		TYPE_FLOAT:
			return "%.9f" % value
		TYPE_VECTOR3:
			return "(%.9f,%.9f,%.9f)" % [value.x, value.y, value.z]
		TYPE_VECTOR2:
			return "(%.9f,%.9f)" % [value.x, value.y]
		TYPE_OBJECT:
			return _object_label(value)
		_:
			return str(value)

func _object_label(obj: Object) -> String:
	if obj == null:
		return "null"
	for property in ["team_name", "display_name", "name"]:
		if property in obj:
			return "<%s %s>" % [obj.get_class(), str(obj.get(property))]
	if "first_name" in obj:
		return "<athlete %s %s>" % [obj.get("first_name"), obj.get("last_name")]
	return "<%s>" % obj.get_class()

func _report_first_difference(first: Array[Dictionary], second: Array[Dictionary], seed_value: int) -> void:
	for i in range(mini(first.size(), second.size())):
		var a := _serialise(first[i])
		var b := _serialise(second[i])
		if var_to_bytes(first[i]) != var_to_bytes(second[i]):
			if a == b:
				fail("seed %d rally %d differs only in dictionary order or float bits" % [seed_value, i + 1])
				return
			var at := 0
			while at < mini(a.length(), b.length()) and a[at] == b[at]:
				at += 1
			var from := maxi(0, at - 80)
			fail("seed %d rally %d first differs at char %d:\n  %s\n  %s" % [
				seed_value, i + 1, at, a.substr(from, 200), b.substr(from, 200)
			])
			return
	if first.size() != second.size():
		fail("seed %d: %d rallies vs %d" % [seed_value, first.size(), second.size()])
