extends "res://_newhierarchy/tests/framework/TestCase.gd"

# Matches here run in background mode (record_detail = false, about 3x faster): these
# tests read scores, stats, commands and timeline events, never per-touch player snapshots.

## M7b: every in-rally choice goes through the team's DecisionProvider. The AI provider
## changes nothing, a scripted provider can override each kind of choice, a pending answer
## stops the match and resuming gives the same match as answering straight away, and the
## optional serve clock faults a slow serve.

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

## Records every request and keeps the AI's choice.
class RecordingProvider extends DecisionProvider:
	var kinds := {}
	var requests: Array = []
	func decide(request: Dictionary) -> Dictionary:
		kinds[request["kind"]] = true
		requests.append(request.duplicate(true))
		return super(request)


func test_the_ai_provider_changes_nothing() -> void:
	var plain := _sim(61)
	_play(plain, 40)
	var explicit := _sim(61)
	explicit.set_decision_provider("a", DecisionProvider.new())
	explicit.set_decision_provider("b", DecisionProvider.new())
	_play(explicit, 40)
	check_eq(explicit.timeline.content_hash(), plain.timeline.content_hash(), "same match")

func test_every_kind_of_choice_is_asked() -> void:
	var sim := _sim(62)
	var recorder := RecordingProvider.new()
	sim.set_decision_provider("a", recorder)
	_play(sim, 60)
	for kind in DecisionProvider.KINDS:
		if not DecisionProvider.SITUATIONAL_KINDS.has(kind):
			check(recorder.kinds.has(kind), "%s is asked" % kind)
	for request in recorder.requests:
		check_eq(request["team"], "a", "only team a's provider is asked about team a")

func test_a_scripted_serve_plan_is_used() -> void:
	var sim := _sim(63)
	var manager := ScriptedDecisionProvider.new(["serve_plan"] as Array[String])
	sim.set_decision_provider("a", manager)
	var answered := _play(sim, 40, func(_request: Dictionary) -> Dictionary:
		return {"choice": {"serve_type": "underarm", "aggression": "safety"}})
	check(answered > 0, "the manager was asked")
	var serves := 0
	for event in sim.timeline.of_type("serve"):
		if event.team == "a":
			serves += 1
			check_eq(event.details.get("serve_type", ""), "underarm", "team a serves underarm")
	check(serves > 0, "team a served")
	check_eq(sim.decision_journal.size(), answered, "every answer is journaled")

func test_pending_then_resumed_is_the_same_match() -> void:
	var answer := {"choice": {"aggression": "aggressive"}}
	var ready := _sim(64)
	var queued := ScriptedDecisionProvider.new(["serve_plan"] as Array[String])
	for _i in range(200):
		queued.add_answer(answer)
	ready.set_decision_provider("b", queued)
	_play(ready, 50)

	var waiting := _sim(64)
	waiting.set_decision_provider("b", ScriptedDecisionProvider.new(["serve_plan"] as Array[String]))
	var pauses := _play(waiting, 50, func(_request: Dictionary) -> Dictionary: return answer)
	check(pauses > 0, "the match paused for answers (%d)" % pauses)
	check_eq(waiting.timeline.content_hash(), ready.timeline.content_hash(),
		"pausing and resuming gives the same match as answering straight away")

func test_a_set_option_override_picks_the_hitter() -> void:
	var sim := _sim(65)
	var manager := ScriptedDecisionProvider.new(["set_option"] as Array[String])
	sim.set_decision_provider("a", manager)
	var chosen := {}
	_play(sim, 30, func(request: Dictionary) -> Dictionary:
		var options: Array = request["options"]
		var last: Dictionary = options.back()
		chosen[request["rally"]] = last["attacker"]
		return {"choice": int(last["index"])})
	check(not chosen.is_empty(), "the manager chose sets")
	var matched := 0
	for event in sim.timeline.of_type("spike"):
		if event.team == "a" and chosen.has(event.rally) and event.actor == chosen[event.rally]:
			matched += 1
	check(matched > 0, "the chosen hitter attacked")

func test_the_serve_clock() -> void:
	var slow := {"choice": {}, "elapsed_seconds": 9.0}
	var sim := _sim(66)
	var manager := ScriptedDecisionProvider.new(["serve_plan"] as Array[String])
	sim.set_decision_provider("a", manager)
	sim.team_a_match_data.serve_clock_enabled = true
	_play(sim, 30, func(_request: Dictionary) -> Dictionary: return slow)
	var delays := 0
	for event in sim.timeline.of_type("fault"):
		if event.cause == AttemptResults.FAULT_SERVE_DELAY:
			delays += 1
			check_eq(event.team, "a", "the serving team's fault")
	check(delays > 0, "a slow serve is a fault when the clock is on")
	var off := _sim(66)
	off.set_decision_provider("a", ScriptedDecisionProvider.new(["serve_plan"] as Array[String]))
	_play(off, 30, func(_request: Dictionary) -> Dictionary: return slow)
	for event in off.timeline.of_type("fault"):
		check(event.cause != AttemptResults.FAULT_SERVE_DELAY, "no clock, no fault")

func test_leaving_the_serve() -> void:
	var sim := _sim(67)
	var manager := ScriptedDecisionProvider.new(["receiver"] as Array[String])
	sim.set_decision_provider("b", manager)
	var left := _play(sim, 20, func(_request: Dictionary) -> Dictionary: return {"choice": ""})
	check(left > 0, "the receivers were asked")
	for event in sim.timeline.of_type("receive"):
		check(event.team != "b", "team b never receives: they leave every serve")


## Plays up to `rallies` points; when a decision is pending, answers it with `answer`
## (a Callable taking the request). Returns how many answers were given.
func _play(sim: MatchSimulation, rallies: int, answer: Callable = Callable()) -> int:
	var answers := 0
	var guard := 0
	while not sim.match_over and (sim.rally_number < rallies or not sim.awaiting_decision.is_empty()) \
			and guard < rallies * 20:
		guard += 1
		sim.play_point()
		if not sim.awaiting_decision.is_empty():
			if not answer.is_valid():
				fail("unexpected pending decision")
				return answers
			check_eq(sim.answer_decision(answer.call(sim.awaiting_decision)), "", "answer accepted")
			answers += 1
	return answers

func _sim(seed_value: int) -> MatchSimulation:
	var sim := MatchSimulation.new(_team("Alpha", seed_value), _team("Bravo", seed_value + 100), seed_value)
	sim.record_detail = false
	sim.team_a_initial_side = -1.0
	return sim

func _team(team_name: String, seed_value: int) -> TeamData:
	var team := TeamData.new()
	team.team_name = team_name
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	team.populate_squad(rng, NAMES, NAMES)
	return team

func test_a_manager_can_call_the_attack_type_and_the_dump() -> void:
	var sim := _sim(64)
	var manager := ScriptedDecisionProvider.new(["attack_type"] as Array[String])
	for _i in range(200):
		manager.add_answer({"choice": AttackAttempt.TYPE_TIP})
	sim.set_decision_provider("a", manager)
	_play(sim, 30)
	var tips := 0
	var spikes := 0
	for event in sim.timeline.of_type("spike"):
		if str(event.team) == "a":
			spikes += 1
			if str(event.details.get("attack_type", "")) == AttackAttempt.TYPE_TIP:
				tips += 1
	check(spikes > 5 and tips == spikes, "every attack of team a is the called tip (%d of %d)" % [tips, spikes])
	# The dump: a setter whose roll said no dumps when the manager says so.
	var other := _sim(65)
	var ctx := other._create_rally_context()
	var data := ctx.team_with_ball_match_data
	var setter: AthleteData = RoleResolver.setter_for(data)
	setter.rotation_position = 2
	setter.dump = 1.0
	var caller := ScriptedDecisionProvider.new(["dump"] as Array[String])
	for _i in range(10):
		caller.add_answer({"choice": true})
	data.decision_provider = caller
	ctx.decide = other.rally_engine._decide
	var origin := CourtGeometry.to_world(Vector3(0.3, ctx.rules.net_height + 0.2, -1.0), ctx.court_side_for(ctx.team_with_ball))
	check(RallySetPlanner.setter_dumps(other.rally_engine, ctx, setter, origin), "the manager's call wins over a poor dumper's roll")
