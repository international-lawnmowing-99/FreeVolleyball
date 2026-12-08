extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M2d: serve reception and digs are one first-contact action (PassAttempt). Its
## difficulty comes from the incoming ball, the target tolerance follows difficulty, and
## the box score still keeps reception and dig apart by what sent the ball.

## Left out of a quick run (run_all.gd --quick): they share one long seeded match.
const SLOW_TESTS := [
	"test_one_attempt_class_plays_every_first_contact",
	"test_box_score_splits_reception_and_dig_by_what_sent_the_ball",
	"test_digs_are_harder_than_receptions_in_play",
]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]
const RALLIES := 150
const SEED := 13

var _played: Dictionary = {}

# --- difficulty from the ball ---

## Typical balls, as describe_incoming() reports them.
func _serve() -> Dictionary:
	return {"source": "serve", "speed": 16.0, "read_time": 1.0, "readability": 0.85, "spin": 1.0}
func _spike() -> Dictionary:
	return {"source": "attack", "speed": 26.0, "read_time": 0.35, "readability": PassAttempt.READABILITY["attack"], "spin": 2.0}
func _deflection() -> Dictionary:
	return {"source": "block", "speed": 18.0, "read_time": 0.3, "readability": PassAttempt.READABILITY["block"], "spin": 1.0}
func _net_cord() -> Dictionary:
	return {"source": "serve", "speed": 7.0, "read_time": 0.35, "readability": PassAttempt.READABILITY["net_cord"], "spin": 1.0}

func test_serve_spike_deflection_and_net_cord_get_progressively_harder() -> void:
	var serve := PassAttempt.difficulty_for(_serve())
	var spike := PassAttempt.difficulty_for(_spike())
	var deflection := PassAttempt.difficulty_for(_deflection())
	var cord := PassAttempt.difficulty_for(_net_cord())
	check(serve < spike, "a spike is harder than a float serve (%.2f vs %.2f)" % [spike, serve])
	check(spike < deflection, "a block deflection is harder than a clean spike (%.2f vs %.2f)" % [deflection, spike])
	check(deflection < cord, "a net-cord serve is the hardest to read (%.2f vs %.2f)" % [cord, deflection])

func test_each_input_makes_the_ball_harder() -> void:
	var base := _serve()
	var faster := base.duplicate(); faster["speed"] = 24.0
	var later := base.duplicate(); later["read_time"] = 0.4
	var murkier := base.duplicate(); murkier["readability"] = 0.3
	var spinnier := base.duplicate(); spinnier["spin"] = 2.5
	for harder in [faster, later, murkier, spinnier]:
		check(PassAttempt.difficulty_for(harder) > PassAttempt.difficulty_for(base), "harder: %s" % str(harder))

func test_reading_and_handling_weigh_by_what_the_ball_asks() -> void:
	var reader := AthleteData.new()
	reader.reception = 40.0
	reader.game_read = 1.0
	var handler := AthleteData.new()
	handler.reception = 90.0
	handler.game_read = 0.3
	# A fast clean ball is about handling; an unreadable one is about reading.
	var fast_clean := {"speed": 28.0, "read_time": 1.0, "readability": 1.0, "spin": 2.5}
	check(PassAttempt.effective_skill(handler, fast_clean) > PassAttempt.effective_skill(reader, fast_clean), "handling pace")
	check(PassAttempt.effective_skill(reader, _net_cord()) > PassAttempt.effective_skill(handler, _net_cord()), "reading a net cord")

func test_reach_depends_on_time_distance_and_readability() -> void:
	var player := AthleteData.new()
	player.game_read = 0.5
	player.speed = 6.5
	check(PassAttempt.touch_chance_for(player, _serve(), 1.0) > 0.9, "a serve one step away")
	check(PassAttempt.touch_chance_for(player, _spike(), 3.0) < PassAttempt.touch_chance_for(player, _serve(), 3.0), "less time on a spike")
	check(PassAttempt.touch_chance_for(player, _spike(), 1.0) > PassAttempt.touch_chance_for(player, _spike(), 2.5), "further is harder")
	var murky := _spike(); murky["readability"] = 0.0
	check(PassAttempt.touch_chance_for(player, murky, 2.0) <= PassAttempt.touch_chance_for(player, _spike(), 2.0), "an unreadable ball delays the start")
	check(PassAttempt.touch_chance_for(player, _serve(), 0.0) < 1.0, "never certain")

func test_tolerance_and_aim_follow_difficulty() -> void:
	var easy := PassAttempt.tolerance_for(0.1)
	var hard := PassAttempt.tolerance_for(0.8)
	check(float(easy["perfect"]) < float(hard["perfect"]), "an easy ball must be passed precisely")
	check(float(easy["good"]) < float(hard["good"]), "and the good grade is tighter too")
	check_eq(PassAttempt.classify(Vector3(3.0, 2.5, 0.0), 1.0, false, float(easy["perfect"])), "playable", "1 m off on an easy ball")
	check_eq(PassAttempt.classify(Vector3(3.0, 2.5, 0.0), 1.0, false, float(hard["perfect"])), "perfect", "1 m off on a hard dig is up and playable")
	var setter_spot := Vector3(1.0, 2.8, 0.5)
	check_eq(PassAttempt.aim_for(setter_spot, 0.1), setter_spot, "an easy ball goes to the setter")
	var safe := PassAttempt.aim_for(setter_spot, 0.9)
	check(safe.x >= PassAttempt.SAFE_AIM_DEPTH and is_zero_approx(safe.z), "a hard ball goes up in the middle, off the net")

func test_net_cord_serve_drops_short_and_slow() -> void:
	var cord := ServeAttempt._net_cord_flight(Vector3(0.0, 2.45, 1.0), Vector3(14.0, -2.0, 0.5))
	var velocity: Vector3 = cord["velocity"]
	check(velocity.length() < 8.0, "the tape takes most of the speed")
	var target: Vector3 = cord["target"]
	check(target.x > 0.0 and target.x < 3.0, "it drops just over the net, at %.2f m" % target.x)

# --- seeded rallies ---

func test_one_attempt_class_plays_every_first_contact() -> void:
	var played := _seeded_rallies()
	check(played.receptions > 0 and played.digs > 0, "receptions and digs both occur")
	check_eq(played.missing_difficulty, 0, "every first contact carries its ball's difficulty")

func test_box_score_splits_reception_and_dig_by_what_sent_the_ball() -> void:
	var played := _seeded_rallies()
	check_eq(played.mislabelled, [], "first contact after a serve must be a reception; every other one a dig")
	var result: MatchResult = played.sim.stats_recorder.result
	var receptions: int = result.team_a.player_total(&"reception_attempts") + result.team_b.player_total(&"reception_attempts")
	var digs: int = result.team_a.player_total(&"digs") + result.team_b.player_total(&"digs")
	check_eq(receptions, played.receptions, "box-score receptions are the first contacts after a serve")
	check_eq(digs, played.digs_up, "box-score digs are the other first contacts kept up")

func test_digs_are_harder_than_receptions_in_play() -> void:
	var played := _seeded_rallies()
	var reception: float = played.difficulty_sum["serve"] / maxf(played.difficulty_count["serve"], 1.0)
	var spike: float = played.difficulty_sum["attack"] / maxf(played.difficulty_count["attack"], 1.0)
	check(reception < spike, "mean reception difficulty %.2f should be below a spike dig's %.2f" % [reception, spike])

func test_box_score_split_on_hand_built_records() -> void:
	var recorder := MatchStatsRecorder.new()
	recorder.record_rally({"serving_team": "a", "point_winner": "b", "events": [
		_ev("serve", "a1", "a"),
		_ev("net_cord", "", "", {"result": "over"}),
		_ev("receive", "b1", "b", {"reception_grade": "poor"}),
		_ev("set", "b2", "b"),
		_ev("spike", "b3", "b"),
		_ev("block", "a4", "a", {"result": "deflection"}),
		_ev("dig", "a5", "a", {"reception_grade": "good"}),
		_ev("set", "a6", "a"),
		_ev("spike", "a3", "a", {"terminal": true, "success": false}),
	]})
	var result := recorder.result
	check_eq(result.team_b.player_for("b1").reception_attempts, 1, "reception after a net cord is still a reception")
	check_eq(result.team_b.player_for("b1").reception_poor, 1, "with its grade")
	check_eq(result.team_b.player_for("b1").digs, 0, "and not a dig")
	check_eq(result.team_a.player_for("a5").digs, 1, "a first contact off the block is a dig")
	check_eq(result.team_a.player_for("a5").reception_attempts, 0, "and not a reception")

# --- helpers ---

func _seeded_rallies() -> Dictionary:
	if _played.is_empty():
		_played = _play(SEED, RALLIES)
	return _played

func _play(seed_value: int, rally_count: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	var receptions := 0
	var digs_up := 0
	var digs := 0
	var missing_difficulty := 0
	var mislabelled: Array[String] = []
	var difficulty_sum := {"serve": 0.0, "attack": 0.0, "block": 0.0, "free_ball": 0.0}
	var difficulty_count := {"serve": 0.0, "attack": 0.0, "block": 0.0, "free_ball": 0.0}
	for _i in range(rally_count):
		if sim.match_over:
			break
		var events: Array = sim.play_point()["replay"].get("events", [])
		for index in range(events.size()):
			var event: Dictionary = events[index]
			var action := str(event.get("action", ""))
			if not action in ["receive", "dig"]:
				continue
			var metadata: Dictionary = event.get("metadata", {})
			if not metadata.has("difficulty"):
				missing_difficulty += 1
			var source := str(metadata.get("incoming_source", ""))
			if difficulty_sum.has(source) and str(event.get("result", "")) != "not_reached":
				difficulty_sum[source] += float(metadata.get("difficulty", 0.0))
				difficulty_count[source] += 1.0
			var previous := index - 1
			while previous >= 0 and str(events[previous].get("action", "")) == "net_cord":
				previous -= 1
			var after_serve: bool = previous >= 0 and str(events[previous].get("action", "")) == "serve"
			if after_serve != (action == "receive"):
				mislabelled.append("%s after %s" % [action, str(events[previous].get("action", "")) if previous >= 0 else "nothing"])
			if action == "receive":
				receptions += 1
			else:
				digs += 1
				if bool(event.get("success", false)):
					digs_up += 1
	return {
		"sim": sim,
		"receptions": receptions,
		"digs": digs,
		"digs_up": digs_up,
		"missing_difficulty": missing_difficulty,
		"mislabelled": mislabelled,
		"difficulty_sum": difficulty_sum,
		"difficulty_count": difficulty_count,
	}

func _ev(action: String, actor_id: String, team: String, extra: Dictionary = {}) -> Dictionary:
	var event := {"action": action, "actor_id": actor_id, "actor_name": actor_id, "team": team,
		"success": true, "terminal": false}
	event.merge(extra, true)
	return event
