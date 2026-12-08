extends "res://_newhierarchy/tests/framework/TestCase.gd"

## M3b: perception and the threat model. Setters, blockers and hitters read each other
## imperfectly; blockers reach the ball by moving in time, not by out-reaching the hitter.

## Left out of a quick run (run_all.gd --quick).
const SLOW_TESTS := ["test_seeded_rallies_block_far_more_often_and_track_the_setter"]

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani"]

# --- the setter's view ---

func test_sets_faster_than_the_limit_are_out_of_reach() -> void:
	var fast := _option("left", 3.2, 60.0, {"set_speed": 12.0})
	var fine := _option("right", 3.2, 60.0, {"set_speed": 8.0})
	var viewed := ThreatModel.setter_view([fast, fine] as Array[Dictionary], _athlete(0.75), null, {}, _rng(1))
	check_eq(viewed.size(), 1, "the over-fast set is dropped")
	check_eq(str(viewed[0]["attack_lane"]), "right", "the reachable one stays")
	var only_fast := ThreatModel.setter_view([fast] as Array[Dictionary], _athlete(0.75), null, {}, _rng(1))
	check_eq(only_fast.size(), 1, "with nothing settable the easiest option is kept rather than none")

func test_a_hitter_still_recovering_from_the_first_contact_is_set_less() -> void:
	var passer := _athlete(0.5)
	var quick := _option("middle", 3.2, 60.0, {"attacker": passer, "set_time": 0.6})
	var other := _option("left", 3.2, 60.0, {"attacker": _athlete(0.5), "set_time": 0.6})
	var viewed := ThreatModel.setter_view([quick, other] as Array[Dictionary], null, passer, {}, _rng(2))
	check(bool(viewed[0].get("hitter_recovering", false)), "marked as recovering")
	check(float(viewed[0]["tendency_weight"]) < float(viewed[1]["tendency_weight"]), "and weighted down")

func test_going_over_the_block_and_skill_raise_the_chance_to_score() -> void:
	var short_blocker := _athlete(0.5, 3.0)
	var tall_blocker := _athlete(0.5, 3.4)
	var option := _option("left", 3.3, 60.0)
	check(ThreatModel.score_chance(option, [short_blocker]) > ThreatModel.score_chance(option, [tall_blocker]), "over a shorter block")
	check(ThreatModel.score_chance(_option("left", 3.3, 90.0), [tall_blocker]) > ThreatModel.score_chance(option, [tall_blocker]), "a better hitter")
	check(ThreatModel.score_chance(option, []) >= ThreatModel.score_chance(option, [short_blocker]), "no block at all is best")

func test_better_readers_misread_less() -> void:
	check(ThreatModel.misread_for(1.0) < ThreatModel.misread_for(0.25), "game_read narrows the read")

# --- the blockers' view ---

func test_threat_follows_how_often_an_option_is_set_and_how_dangerous_it_is() -> void:
	var a := _option("left", 3.3, 80.0, {"attack_weight": 3.0})
	var b := _option("right", 3.3, 80.0, {"attack_weight": 1.0})
	var threats := ThreatModel.threats([a, b] as Array[Dictionary], {}, 2.0, {}, _rng(3))
	check(threats[0] > threats[1], "the option set more often is the bigger threat: %s" % str(threats))
	var strong := _option("left", 3.3, 95.0, {"attack_weight": 1.0})
	var weak := _option("right", 3.3, 30.0, {"attack_weight": 1.0})
	var by_skill := ThreatModel.threats([strong, weak] as Array[Dictionary], {}, 2.0, {}, _rng(3))
	check(by_skill[0] > by_skill[1], "a stronger hitter is the bigger threat: %s" % str(by_skill))

func test_blockers_adapt_to_what_the_setter_has_done() -> void:
	var left := _option("left", 3.3, 70.0, {"attack_weight": 1.0})
	var right := _option("right", 3.3, 70.0, {"attack_weight": 1.0})
	var fresh := ThreatModel.threats([left, right] as Array[Dictionary], {}, 2.0, {}, _rng(4))
	var seen_left := ThreatModel.threats([left, right] as Array[Dictionary], {}, 2.0, {"left": 40, "right": 2}, _rng(4))
	check(seen_left[0] / seen_left[1] > fresh[0] / fresh[1], "a setter who keeps going left is read as going left")

func test_block_stacks_commits_and_drops_off() -> void:
	var left_blocker := _athlete(0.5, 3.2)
	var middle_blocker := _athlete(0.5, 3.2)
	var right_blocker := _athlete(0.5, 3.2)
	var side := 1.0
	var plan := _plan(side, [[left_blocker, 3.0], [middle_blocker, 0.0], [right_blocker, -3.0]])
	var quick := _option("middle", 3.3, 90.0, {"role_bucket": "middle", "contact_position": CourtGeometry.to_world(Vector3(0.8, 3.3, 0.6), -side)})
	var outside := _option("left", 3.3, 70.0, {"contact_position": CourtGeometry.to_world(Vector3(0.8, 3.3, 4.0), -side)})
	ThreatModel.apply_to_plan(plan, [quick, outside] as Array[Dictionary], [0.4, 0.15] as Array[float], 1.0, side)
	var middle_plan: Dictionary = _plan_for(plan, middle_blocker)
	check_eq(middle_plan.get("committed_to"), quick["attacker"], "the middle commits on a big quick threat")
	# Nothing comes down the attackers' right, so that lane's blocker drops off to defend.
	check(_plan_for(plan, left_blocker).is_empty() or _plan_for(plan, right_blocker).is_empty(), "a blocker with nothing to block drops off")
	var dropped := 0
	for entry in plan["backcourt"]:
		dropped += 1 if bool(entry.get("dropped_off", false)) else 0
	check_eq(dropped, 1, "into the back court")

# --- reaching the ball ---

func test_reach_grows_with_the_set_time_and_shrinks_when_committed_elsewhere() -> void:
	var blocker := _athlete(0.75, 3.2)
	check(ThreatModel.lateral_reach(blocker, 1.4, false) > ThreatModel.lateral_reach(blocker, 0.6, false), "a high set gives time to move")
	check(ThreatModel.lateral_reach(blocker, 1.0, true) < ThreatModel.lateral_reach(blocker, 1.0, false), "a committed blocker is late")

func test_a_blocker_is_judged_from_their_spot_not_out_reached_by_the_hitter() -> void:
	var blocker := _athlete(0.75, 3.0)
	var side := 1.0
	var plan := _plan(side, [[blocker, 3.0]])
	(plan["blockers"][0] as Dictionary)["start_position"] = CourtGeometry.to_world(Vector3(0.3, 0.0, 3.0), side)
	# A hitter reaching higher than the blocker, right in front of them.
	var option := _option("left", 3.5, 80.0, {"set_time": 1.2, "contact_position": CourtGeometry.to_world(Vector3(0.3, 3.5, 3.0), side)})
	check_eq(SetPlayAnalysis.identify_reachable_blockers(plan, option).size(), 1, "the hitter's height doesn't stop the blocker reaching")
	var far_option := _option("left", 3.5, 80.0, {"set_time": 0.5, "contact_position": CourtGeometry.to_world(Vector3(0.3, 3.5, -3.0), side)})
	check(SetPlayAnalysis.identify_reachable_blockers(plan, far_option).is_empty(), "6 m away on a fast set is too far")

# --- the hitter's read ---

func test_the_hitter_avoids_the_block_unless_going_over_it() -> void:
	var contact := Vector3(-0.8, 3.2, 0.0)
	var blockers := [{"z": 0.0, "reach": 3.2}]
	check(AttackAttempt._in_block_shadow(contact, Vector3(6.0, 0.0, 0.0), blockers, 3.2), "straight at the block")
	check_false(AttackAttempt._in_block_shadow(contact, Vector3(6.0, 0.0, 4.0), blockers, 3.2), "angled past it")
	check_false(AttackAttempt._in_block_shadow(contact, Vector3(6.0, 0.0, 0.0), blockers, 3.6), "over it")
	check(AttackAttempt._open_space(Vector3(5.0, 0.0, 3.0), [Vector2(5.0, -3.0)]) > AttackAttempt._open_space(Vector3(5.0, 0.0, -2.5), [Vector2(5.0, -3.0)]), "away from the defender")

# --- seeded rallies ---

func test_seeded_rallies_block_far_more_often_and_track_the_setter() -> void:
	var rng := _rng(31)
	var team_a := TeamData.new()
	team_a.team_name = "A"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "B"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, 32)
	var blocks := 0
	var unreachable := 0
	for _i in range(100):
		if sim.match_over:
			break
		for event in sim.play_point()["replay"].get("events", []):
			if str(event.get("action", "")) != "block":
				continue
			blocks += 1
			if str(event.get("metadata", {}).get("reason", "")) == "no_reachable_blocker":
				unreachable += 1
	check(blocks > 0, "attacks were blocked at")
	# Before M3b about 70 % of attacks found no blocker who could reach.
	check(float(unreachable) / float(blocks) < 0.55, "no reachable blocker in %d of %d attacks" % [unreachable, blocks])
	var history_size := 0
	for slot in ["a", "b"]:
		for count in sim.match_data_for_slot(slot).set_lane_history.values():
			history_size += int(count)
	check(history_size > 0, "the opponents have a record of each setter's habits")

# --- helpers ---

func _athlete(game_read: float, block_height: float = 3.1) -> AthleteData:
	var athlete := AthleteData.new()
	athlete.game_read = game_read
	athlete.block_height = block_height
	athlete.height = 1.9
	athlete.spike = 60.0
	return athlete

func _option(lane: String, contact_height: float, spike: float, extra: Dictionary = {}) -> Dictionary:
	var option := {
		"attacker": _athlete(0.5),
		"attack_lane": lane,
		"contact_position": Vector3(0.8, contact_height, 0.0),
		"spike_skill": spike,
		"set_difficulty": 0.3,
		"set_speed": 7.0,
		"set_time": 1.0,
		"tendency_weight": 1.0,
	}
	option.merge(extra, true)
	return option

## A blocking plan on `side` with [athlete, team-relative z] blockers, lanes from the
## attackers' left (blocking team's right, -z) to right.
func _plan(side: float, blockers: Array) -> Dictionary:
	var plans: Array = []
	for entry in blockers:
		plans.append({"athlete": entry[0], "athlete_name": "", "base_position": CourtGeometry.to_world(Vector3(0.3, 0.0, float(entry[1])), side)})
	var lanes := {"left": [], "middle": [], "right": []}
	if plans.size() == 1:
		lanes = {"left": [plans[0]], "middle": [plans[0]], "right": [plans[0]]}
	elif plans.size() >= 3:
		# Attackers' left faces the blocking team's right (-z): the last of these.
		lanes = {"left": [plans[2], plans[1]], "middle": [plans[1], plans[2], plans[0]], "right": [plans[0], plans[1]]}
	return {"blockers": plans, "backcourt": [], "lane_assignments": lanes}

func _plan_for(plan: Dictionary, athlete: AthleteData) -> Dictionary:
	for entry in plan["blockers"]:
		if entry.get("athlete") == athlete:
			return entry
	return {}

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
