class_name MatchSimulation

extends RefCounted

signal match_completed(winner: String, final_score: Dictionary)

var team_a:TeamData
var team_b:TeamData

var score: Score
## The rules this match is played under (F8): net height, match format, per-set limits
## and squad size. Fixed for the whole match.
var rules: RulesProfile

var serving_team: TeamData
var team_a_match_data: TeamMatchData
var team_b_match_data: TeamMatchData
var team_a_initial_side: float = -1.0
var team_a_fifth_set_side: float = 0.0
var rally_number: int = 0
var match_over: bool = false
var rally_replays: Array[Dictionary] = []
## Every command accepted through submit_command(), as plain data with its logical
## position: {"set", "before_rally", "command"} (N0; multiplayer seam 4, ROADMAP 10.3).
## AI commands aren't journaled: they come from the seed. Seed + journal rebuild the match.
var command_journal: Array[Dictionary] = []
## The in-rally decision the match is waiting for (M7b): a request a team's provider
## answered pending. Empty while nothing is pending. answer_decision() supplies it.
var awaiting_decision: Dictionary = {}
## Answers from human (non-AI) providers, with the rally they belong to (M7b).
var decision_journal: Array[Dictionary] = []
## The rally being decided: its random-number state and what it may change outside its
## RallyState, so it can be played again from the start when an answer arrives.
var _rally_rng_state: int = 0
var _rally_lane_history: Dictionary = {}
## The match as a timeline of events (R1), written as the match plays.
var timeline_recorder: MatchTimelineRecorder
var timeline: MatchTimeline:
	get:
		return timeline_recorder.timeline
var workflow_log: SimulationEventLog
var pending_rally_steps: Array[String] = []
var pending_rally_result: Dictionary = {}
var pending_court_snapshots: Array[Dictionary] = []
var pending_court_snapshot_index: int = -1
var pending_serve_plan_locked: bool = false

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var rally_engine:RallyEngine
## Reads each finished rally into the box score (M9). See build_match_result().
var stats_recorder: MatchStatsRecorder

## Between-rally commands (M7): the queue, per-set ledgers and the record of
## what was applied. See submit_command().
var command_queue: MatchCommandQueue
## AI decisions at point and set breaks, for teams that aren't human-managed.
var point_break_stage: PointBreakStage
var set_review_stage: SetReviewStage
## "a"/"b" of the team that won the last rally, "" before the first.
var last_point_winner_slot: String = ""
## The team on the current scoring run in this set, and its length.
var run_slot: String = ""
var run_length: int = 0
## Athlete key -> the rally numbers in which a kill block stopped their attack (P6).
var stuffed_rallies: Dictionary = {}
var _stuffs_counted: Dictionary = {}
## Commands applied at the decision point before the rally being played.
var last_decision_events: Array[Dictionary] = []

## Misconduct and delays (P6, rules 16 and 21). Their rolls use their own generator,
## seeded from the match's, so the rallies of a seeded match are the same whether or not
## anyone loses their temper. `sanction_scale` scales the chance of an outburst (tests
## force them with a large value; 0 turns them off).
var sanction_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var sanction_scale: float = 1.0
## Slots whose human manager isn't watching (G5: "continue" past their match): their AI
## assistant makes the between-rally and set-break calls, as for an AI team.
var assisted_slots: Array[String] = []
## Per team slot: {"minor": int, "delays": int, "improper": int, "members": {key: sanction}}.
var sanction_records: Dictionary = {"a": {}, "b": {}}
## The member key a coach's sanctions are recorded under.
const COACH_MEMBER := "coach"
## The save's hidden timeout effect (M7c). Pass the world's model in
## (SimulationWorldState.timeout_effect); the default has no effect at all.
var timeout_effect: TimeoutEffectModel = TimeoutEffectModel.new()
## Re-simulations allowed when forcing a timeout's favoured result; a cap so
## a hopeless rally can't loop for long.
const MAX_TIMEOUT_RESIMULATIONS := 12
## "a"/"b" -> change in that team's chance to win the next rally, from a
## timeout it called at this decision point. Cleared at every decision point.
var _timeout_effect_by_slot: Dictionary = {}
## Fatigue, pressure and momentum for both squads (M8). Match-local.
var condition_tracker: MatchConditionTracker
var _set_break_pending: bool = true
## The team that served first in the current set.
var first_server_of_set: TeamData
## "a"/"b" -> the six that started the current set, in position order.
var _set_start_six: Dictionary = {"a": [], "b": []}

## When true, rally and score progress is printed to stdout. Off by default so
## headless runs and tests stay quiet; the debug scene turns it on.
## False for background matches nobody watches (P2): the match plays exactly the same and
## keeps its score, stats and timeline (without player snapshots), but skips the replay
## payloads, court snapshots and step messages, about half the cost of a match.
var record_detail: bool = true:
	set(value):
		record_detail = value
		if rally_engine != null:
			rally_engine.record_detail = value

var echo_to_console: bool = false:
	set(value):
		echo_to_console = value
		if rally_engine != null:
			rally_engine.echo_to_console = value

func _init(_team_a:TeamData, _team_b:TeamData, _seed: int = -1, _workflow_log: SimulationEventLog = null,
		_rules: RulesProfile = null) -> void:
	team_a = _team_a
	team_b = _team_b
	workflow_log = _workflow_log
	rules = _rules if _rules != null else RulesProfile.new()
	var rules_problem := rules.validate()
	if not rules_problem.is_empty():
		push_error("MatchSimulation: unplayable rules profile '%s': %s" % [rules.profile_id, rules_problem])

	score = Score.new(team_a, team_b, rules)

	if _seed != -1:
		rng.seed = _seed
	else:
		rng.randomize()
	sanction_rng.seed = hash([rng.seed, "sanctions"])

	team_a_match_data = TeamMatchData.new(team_a)
	team_a_match_data.team_slot = "a"
	team_b_match_data = TeamMatchData.new(team_b)
	team_b_match_data.team_slot = "b"
	for match_data in [team_a_match_data, team_b_match_data]:
		match_data.limit_squad(rules.max_squad_size)
		LiberoReplacement.designate(match_data, rules)
	rally_engine = RallyEngine.new(rng, workflow_log)
	stats_recorder = MatchStatsRecorder.new(team_a, team_b)
	command_queue = MatchCommandQueue.new(team_a_match_data, team_b_match_data)
	command_queue.rules = rules
	condition_tracker = MatchConditionTracker.new(team_a_match_data, team_b_match_data)
	point_break_stage = PointBreakStage.new(workflow_log)
	set_review_stage = SetReviewStage.new(workflow_log)
	timeline_recorder = MatchTimelineRecorder.new(self)

	team_a_initial_side = -1.0 if rng.randf() < 0.5 else 1.0
	serving_team = team_a if rng.randf() < 0.5 else team_b


	#team_a.set_starting_rotation(team_a.team_strategy.choose_starting_rotation())
	#team_b.set_starting_rotation(team_b.team_strategy.choose_starting_rotation())


func play_match() -> Dictionary:
	while not match_over:
		play_point()
		if not awaiting_decision.is_empty():
			return {"type": "awaiting_decision", "request": awaiting_decision.duplicate(true)}

	return {
		"winner": score.get_match_winner().team_name,
		"sets_won": score.sets_won,
		"set_history": score.previous_set_scores,
		"total_rallies": rally_number,
		"match_result": build_match_result()
	}

## The box score so far, with set scores filled in from the current Score.
## The same MatchResult instance is updated as more rallies are played.
func build_match_result() -> MatchResult:
	var result := stats_recorder.finish(score.serialise())
	condition_tracker.write_to(result)
	return result

## Queues a between-rally command (M7) for the next decision point, which is
## just before the next rally starts. Returns "" when accepted, otherwise the
## reason it can't be given now. It is checked again when applied.
func submit_command(command: MatchCommand) -> String:
	var problem := command_queue.submit(self, command)
	if problem.is_empty():
		command_journal.append({
			"set": current_set_number(),
			"before_rally": rally_number + 1,
			"command": command.to_dict(),
		})
	return problem

## Submits the journal's commands meant for the next decision point (N0): replaying a
## match from its seed and journal calls this before each point.
func submit_journal_for_next_rally(journal: Array) -> void:
	for entry in journal:
		if int(entry.get("before_rally", -1)) == rally_number + 1:
			var command := MatchCommand.from_dict(entry.get("command", {}))
			if command != null:
				submit_command(command)

## Every command that reached a decision point, applied or rejected, as plain data.
func match_events() -> Array[Dictionary]:
	return command_queue.events

## Whether the AI makes `slot`'s between-rally calls: an AI team, or a human one whose
## manager left it to their assistant.
func _coached_by_ai(slot: String) -> bool:
	return not match_data_for_slot(slot).team.is_human or assisted_slots.has(slot)

func match_data_for_slot(slot: String) -> TeamMatchData:
	return team_a_match_data if slot == "a" else team_b_match_data

func slot_for_team(team: TeamData) -> String:
	return "a" if team == team_a else "b"

static func other_slot(slot: String) -> String:
	return "b" if slot == "a" else "a"

func points_for_slot(slot: String) -> int:
	return int(score.points[team_a if slot == "a" else team_b])

func current_set_number() -> int:
	return score.previous_set_scores.size() + 1

## True in the deciding set (the fifth of a best of 5, the third of a best of 3). The
## name predates F8's RulesProfile.
func is_fifth_set() -> bool:
	return rules.is_deciding_set(current_set_number())

func play_point() -> Dictionary:
	if match_over:
		var winner := score.get_match_winner()
		return {
			"type": "match_over",
			"winner": winner,
			"winner_name": winner.team_name
		}

	return _play_rally()

func play_set() -> Dictionary:
	if match_over:
		var winner := score.get_match_winner()
		return {
			"type": "match_over",
			"winner": winner,
			"winner_name": winner.team_name
		}

	var set_index_before: int = score.previous_set_scores.size()
	var rallies_in_set: int = 0
	var last_event: Dictionary = {"type": "point"}
	var last_rally_time: float = 0.0

	while not match_over and score.previous_set_scores.size() == set_index_before:
		var point_result = play_point()
		if not awaiting_decision.is_empty():
			return {"type": "awaiting_decision", "request": awaiting_decision.duplicate(true)}
		last_event = point_result["score_event"]
		last_rally_time = float(point_result.get("rally_time", 0.0))
		rallies_in_set += 1

	return {
		"type": "set_complete",
		"set_number": set_index_before + 1,
		"rallies_played": rallies_in_set,
		"rally_time": last_rally_time,
		"ending_event": last_event
	}

func step() -> void:
	if not match_over:
		play_point()

func next_rally_step() -> Dictionary:
	if match_over and pending_rally_steps.is_empty():
		var winner := score.get_match_winner()
		return {
			"type": "match_over",
			"message": "Match complete",
			"winner": winner,
			"winner_name": winner.team_name if winner != null else ""
		}

	if pending_rally_steps.is_empty():
		if not _prepare_pending_rally():
			var winner := score.get_match_winner()
			return {
				"type": "match_over",
				"message": "Match complete",
				"winner": winner,
				"winner_name": winner.team_name if winner != null else ""
			}

	var message: String = pending_rally_steps.pop_front()
	var step_complete: bool = pending_rally_steps.is_empty()
	var snapshot: Dictionary = {}
	if not pending_court_snapshots.is_empty():
		pending_court_snapshot_index = mini(pending_court_snapshot_index + 1, pending_court_snapshots.size() - 1)
		snapshot = pending_court_snapshots[pending_court_snapshot_index].duplicate(true)
	if message.contains("Serve plan locked in"):
		pending_serve_plan_locked = true
	if pending_serve_plan_locked:
		var serve_target: Vector3 = pending_rally_result["rally_result"].serve_target
		snapshot["target_position"] = {
			"x": serve_target.x,
			"y": serve_target.y,
			"z": serve_target.z
		} if serve_target != Vector3.ZERO else {}
	else:
		snapshot["target_position"] = {}
	var result: Dictionary = {
		"type": "rally_step",
		"message": message,
		"step_complete": step_complete,
		"rally_committed": false,
		"court_snapshot": snapshot
	}

	if step_complete:
		var point_result := _commit_pending_rally()
		result["rally_committed"] = true
		result["point_result"] = point_result

	return result

## Sets who makes a team's in-rally choices (M7b); null restores the AI.
func set_decision_provider(slot: String, provider: DecisionProvider) -> void:
	match_data_for_slot(slot).decision_provider = provider if provider != null else DecisionProvider.new()

## Gives the pending decision its answer ({"choice": …}, see DecisionProvider). The rally
## is played again from its start on the next play_point(). Returns "" when accepted.
func answer_decision(answer: Dictionary) -> String:
	if awaiting_decision.is_empty():
		return "no decision is pending"
	var provider := match_data_for_slot(str(awaiting_decision.get("team", ""))).decision_provider
	if not provider.has_method("add_answer"):
		return "this team's decisions are not answered from outside"
	provider.add_answer(answer)
	return ""

func _play_rally() -> Dictionary:
	if not _prepare_pending_rally() and not awaiting_decision.is_empty():
		return {"type": "awaiting_decision", "request": awaiting_decision.duplicate(true), "point_winner": null,
			"point_winner_name": "", "score_event": {"type": "point"}}
	while not pending_rally_steps.is_empty():
		pending_rally_steps.pop_front()
	return _commit_pending_rally()


func _create_rally_context() -> RallyState:
	var state := RallyState.new()
	state.team_a = team_a
	state.team_b = team_b
	state.set_number = score.previous_set_scores.size() + 1
	state.rules = rules
	state.team_a_points = int(score.points.get(team_a, 0))
	state.team_b_points = int(score.points.get(team_b, 0))
	state.team_a_initial_side = team_a_initial_side
	if rules.is_deciding_set(state.set_number) and team_a_fifth_set_side == 0.0:
		team_a_fifth_set_side = -1.0 if rng.randf() < 0.5 else 1.0
	state.team_a_fifth_set_side = team_a_fifth_set_side
	var serving_match_data: TeamMatchData = _team_match_data_for(serving_team)
	var receiving_team: TeamData = team_b if serving_team == team_a else team_a
	var receiving_match_data: TeamMatchData = _team_match_data_for(receiving_team)

	state.serving_team = serving_team
	state.receiving_team = receiving_team
	state.serving_team_match_data = serving_match_data
	serving_match_data.is_serving = true
	receiving_match_data.is_serving = false
	state.receiving_team_match_data = receiving_match_data
	state.current_team = serving_team

	state.rally_number = rally_number

	state.team_without_ball = serving_team
	state.team_with_ball = receiving_team
	state.team_without_ball_match_data = serving_match_data
	state.team_with_ball_match_data = receiving_match_data

	state.server = serving_match_data.get_server()
	return state

func get_current_server() -> AthleteData:
	var serving_match_data: TeamMatchData = _team_match_data_for(serving_team)
	return serving_match_data.get_server()

func _team_match_data_for(team: TeamData) -> TeamMatchData:
	if team == team_a:
		return team_a_match_data
	return team_b_match_data

func _echo(message: String) -> void:
	if echo_to_console:
		print(message)

func _handle_score_event(score_attempt):
	if score_attempt["type"] == "set_over" or score_attempt["type"] == "match_over":
		# From now until the next set's first rally, managers may give a new lineup.
		_set_break_pending = true
		command_queue.at_set_break = true
	if score_attempt["type"] == "set_over":
		_echo("[Match] Set won by %s. Sets: %d-%d" % [score_attempt["winner"].team_name, score.sets_won[team_a], score.sets_won[team_b]])
	if score_attempt["type"] == "match_over":
		match_over = true
		_echo("[Match] Match won by %s" % score_attempt["winner"].team_name)
	return {}

func _prepare_pending_rally() -> bool:
	if match_over:
		return false
	if not pending_rally_steps.is_empty():
		return true

	var resuming := not awaiting_decision.is_empty()
	if not resuming:
		# Decisions see fatigue only, so a tired starter and a fresh bench player are
		# compared like for like; pressure and momentum are added for the rally.
		condition_tracker.apply_fatigue_only()
		_run_decision_point()
		# A team made incomplete at the decision point has lost the set (or the match):
		# start the next set, or stop (M7d).
		while _set_break_pending and not match_over:
			_run_decision_point()
		if match_over:
			return false
		condition_tracker.apply_before_rally(self)
		rally_number += 1
	var rally_ctx := _create_rally_context()
	if resuming:
		# Play the rally again from its start, with the same random numbers (M7b).
		rng.state = _rally_rng_state
		team_a_match_data.set_lane_history = _rally_lane_history["a"].duplicate()
		team_b_match_data.set_lane_history = _rally_lane_history["b"].duplicate()
	else:
		_rally_rng_state = rng.state
		_rally_lane_history = {"a": team_a_match_data.set_lane_history.duplicate(),
			"b": team_b_match_data.set_lane_history.duplicate()}
	var start_message := ""
	if workflow_log != null:
		var team_name := serving_team.team_name if serving_team != null else "N/A"
		var athlete_name := "N/A"
		if rally_ctx.server != null:
			athlete_name = "%s %s" % [rally_ctx.server.first_name, rally_ctx.server.last_name]
		start_message = "[Sim][rally] Starting rally simulation. | Team=%s | Player=%s" % [team_name, athlete_name]
		workflow_log.log("rally", "Starting rally simulation.", serving_team, rally_ctx.server)

	var rally_result := _resolve_rally(rally_ctx)
	if not rally_result.awaiting_decision.is_empty():
		awaiting_decision = rally_result.awaiting_decision.duplicate(true)
		return false
	awaiting_decision = {}
	pending_rally_steps = rally_result.step_messages.duplicate()
	if start_message != "":
		pending_rally_steps.push_front(start_message)
	if record_detail:
		pending_court_snapshots = _snapshots_for_rally_steps(
			_build_pending_court_snapshots(rally_result),
			pending_rally_steps.size()
		)
	else:
		pending_court_snapshots.clear()
	pending_court_snapshot_index = -1
	pending_serve_plan_locked = false
	pending_rally_result = {
		"rally_number": rally_number,
		"previous_serving_team": serving_team,
		"rally_result": rally_result
	}
	return true

func _commit_pending_rally() -> Dictionary:
	if pending_rally_result.is_empty():
		return {
			"type": "point_complete",
			"rally_number": rally_number,
			"point_winner": null,
			"point_winner_name": "",
			"score_event": {"type": "point"}
		}

	var rally_result: RallyState = pending_rally_result["rally_result"]
	var previous_serving_team: TeamData = pending_rally_result["previous_serving_team"]
	for decision in rally_result.decisions:
		var entry: Dictionary = decision.duplicate(true)
		entry["rally"] = rally_result.rally_number
		decision_journal.append(entry)
	for match_data in [team_a_match_data, team_b_match_data]:
		match_data.decision_provider.rally_committed()
	var replay_payload: Dictionary = rally_result.build_replay_data() if record_detail else {}
	if record_detail:
		rally_replays.append({
			"rally_number": rally_result.rally_number,
			"point_winner_name": rally_result.point_winner.team_name,
			"replay": replay_payload
		})
	if rally_result.point_winner != previous_serving_team:
		_team_match_data_for(rally_result.point_winner).rotate_on_sideout()
	serving_team = rally_result.point_winner
	var winner_slot := slot_for_team(rally_result.point_winner)
	if winner_slot == run_slot:
		run_length += 1
	else:
		run_slot = winner_slot
		run_length = 1
	last_point_winner_slot = winner_slot

	stats_recorder.record_rally_state(rally_result)
	_remember_stuffs(rally_result.rally_number)
	condition_tracker.record_rally(rally_result, team_a_match_data, team_b_match_data)
	var score_before := [rally_result.team_a_points, rally_result.team_b_points]
	var score_event: Dictionary = score.award_point(rally_result.point_winner)
	timeline_recorder.record_rally(self, rally_result, score_before, score_event)
	if workflow_log != null:
		workflow_log.log("rally", "Rally completed.", rally_result.point_winner)
	_echo("[Match] Rally %d winner: %s" % [rally_result.rally_number, rally_result.point_winner.team_name])
	_echo("[Match] Current score: %s %d - %s %d" % [team_a.team_name, score.points[team_a], team_b.team_name, score.points[team_b]])
	_echo("=============================")

	_handle_score_event(score_event)

	var point_result := {
		"type": "point_complete",
		"rally_number": rally_result.rally_number,
		"rally_time": rally_result.ball_time,
		"point_winner": rally_result.point_winner,
		"point_winner_name": rally_result.point_winner.team_name,
		"score_event": score_event,
		"commands_before_rally": last_decision_events.duplicate(true),
		"replay": replay_payload
	}
	pending_rally_result = {}
	pending_rally_steps.clear()
	pending_court_snapshots.clear()
	pending_court_snapshot_index = -1
	return point_result

## The decision point before each rally (M7). At the start of a set both teams
## set their six and rotation; otherwise the team that lost the last point gets
## the first chance to act. AI teams decide through the stages; queued commands
## (from human managers, or anyone calling submit_command) are applied too.
func _run_decision_point() -> void:
	last_decision_events.clear()
	_timeout_effect_by_slot.clear()
	if _set_break_pending:
		_run_set_break()
		# Subs and timeouts queued during the set break apply at 0-0.
		for slot in _decision_order():
			_apply_pending(slot)
	else:
		for slot in _decision_order():
			if _coached_by_ai(slot):
				command_queue.pending.append_array(point_break_stage.decide_commands(self, slot))
			_apply_pending(slot)
	_check_misconduct()
	_run_libero_replacements()
	timeline_recorder.record_decisions(self, last_decision_events)

## A team is incomplete (M7d, rules 6.4.3 and 7.3.1): it loses the set, or the match
## when it can't field six eligible players for the next set either. A team that can't
## field six before the first rally is in default (6.4.1): it loses every set to nil.
## The opponents get what they need; the incomplete team keeps what it had.
func declare_incomplete(slot: String, for_match: bool) -> void:
	var team := match_data_for_slot(slot).team
	var kind := "incomplete_set"
	if for_match:
		kind = "default" if rally_number == 0 and score.previous_set_scores.is_empty() else "incomplete_match"
	var event := {"type": kind, "team": slot, "set": current_set_number(), "before_rally": rally_number + 1,
		"score": [int(score.points[team_a]), int(score.points[team_b])], "applied": true}
	var score_event := score.concede_match(team) if for_match else score.concede_set(team)
	command_queue.events.append(event)
	timeline_recorder.record_decisions(self, [event])
	timeline_recorder.record_concession(self, score_event)
	_handle_score_event(score_event)

## Before a set: a starter who may not play (removed for the match, M7d) is replaced by
## the eligible bench player who best fits their role. Not a substitution: the set hasn't
## started. A team without six eligible players can't go on.
func _replace_unavailable_starters(slot: String) -> void:
	var match_data := match_data_for_slot(slot)
	if match_data.eligible_players().size() < 6:
		declare_incomplete(slot, true)
		return
	var system := RoleResolver.system_for(match_data)
	for athlete in match_data.court_players.duplicate():
		if match_data.is_available(athlete):
			continue
		var role_slot := RoleResolver.slot_for(match_data, athlete)
		var role := system.role_for_slot(role_slot) if role_slot >= 0 else RoleResolver.role_of(match_data, athlete)
		var best: AthleteData = null
		var best_fit := -INF
		for candidate in match_data.bench_players:
			if match_data.is_libero(candidate) or not match_data.is_available(candidate):
				continue
			var fit := RoleFit.fit(candidate, role)
			if fit > best_fit:
				best = candidate
				best_fit = fit
		match_data.substitute(athlete, best, role_slot if role_slot >= 0 else MatchCommand.KEEP_OUTGOING_SLOT)

## The libero comes on or off for the next rally (M6). After the commands, so a
## substitution or a libero change has already happened.
func _run_libero_replacements() -> void:
	for slot in _decision_order():
		var match_data := match_data_for_slot(slot)
		for event in LiberoReplacement.before_rally(match_data, serving_team == match_data.team, rally_number + 1):
			_record_libero_event(event)

func _record_libero_event(event: Dictionary) -> void:
	if event.is_empty():
		return
	event["set"] = current_set_number()
	event["score"] = [int(score.points[team_a]), int(score.points[team_b])]
	command_queue.events.append(event)
	last_decision_events.append(event)

func _decision_order() -> Array[String]:
	if last_point_winner_slot.is_empty():
		return ["a", "b"]
	return [other_slot(last_point_winner_slot), last_point_winner_slot]

func _apply_pending(slot: String, types: Array = []) -> void:
	for command in command_queue.take_pending(slot, types):
		var event := command_queue.apply(self, command)
		stats_recorder.record_command_event(event)
		last_decision_events.append(event)
		if event.get("applied", false) and command.type == MatchCommand.Type.TIMEOUT:
			_on_timeout(slot)
		if not event.get("applied", false) and command.type != MatchCommand.Type.FORCED_REMOVAL:
			_on_rejected_request(slot, command)

## A request the queue rejected at the decision point (P6): an illegal substitution is a
## delay (16.1.3); any other improper request is let go the first time (15.11.2) and is a
## delay after that.
func _on_rejected_request(slot: String, command: MatchCommand) -> void:
	var record: Dictionary = sanction_records[slot]
	if command.type != MatchCommand.Type.SUBSTITUTION:
		record["improper"] = int(record.get("improper", 0)) + 1
		if int(record["improper"]) == 1:
			return
	impose_sanction(slot, "", Sanctions.DELAY, "rejected_request")

## Before each rally (P6): each court player may lose their temper, more likely when
## hot-headed, late in a close set and during a run against their team.
func _check_misconduct() -> void:
	if sanction_scale <= 0.0 or rally_number == 0 or match_over:
		return
	var deciding := is_fifth_set()
	var target := rules.points_for_set(current_set_number())
	for slot in ["a", "b"]:
		var data := match_data_for_slot(slot)
		var opponent := other_slot(slot)
		var pressure := PressureModel.pressure(points_for_slot(slot), points_for_slot(opponent), target, deciding)
		var run_against := run_length if run_slot == opponent else 0
		for athlete in data.court_players.duplicate():
			if athlete == null or not data.is_available(athlete):
				continue
			var chance := Sanctions.outburst_chance(float(athlete.temperament), pressure, run_against,
				_recent_stuffs(MatchStatsRecorder.athlete_key(athlete))) * sanction_scale
			if sanction_rng.randf() < chance:
				impose_sanction(slot, MatchStatsRecorder.athlete_key(athlete),
					Sanctions.draw_conduct(sanction_rng, float(athlete.temperament)), "temper")
			if match_over:
				return
		# Bench players (16, 21.1: every team member can be sanctioned), less wound up by a
		# game they aren't playing; an expelled or disqualified one just becomes unavailable.
		for athlete in data.bench_players.duplicate():
			if athlete == null or not data.is_available(athlete):
				continue
			var bench_chance := Sanctions.outburst_chance(float(athlete.temperament), pressure, run_against) \
				* Sanctions.BENCH_SHARE * sanction_scale
			# No draw for a member who can't blow up, so calm benches leave the others' draws as they were.
			if bench_chance > 0.0 and sanction_rng.randf() < bench_chance:
				impose_sanction(slot, MatchStatsRecorder.athlete_key(athlete),
					Sanctions.draw_conduct(sanction_rng, float(athlete.temperament)), "bench temper")
			if match_over:
				return
		# The coach on the bench (E4's manager): one more temper, sanctioned like a player's
		# but with nobody to take off (an expelled coach leaves the bench, a record only).
		var coach_temper := float(data.team.team_strategy.coach_temperament)
		if sanction_rng.randf() < Sanctions.outburst_chance(coach_temper, pressure, run_against) * sanction_scale:
			impose_sanction(slot, COACH_MEMBER, Sanctions.draw_conduct(sanction_rng, coach_temper), "coach temper")
			if match_over:
				return

## Notes whose attacks the rally just recorded was blocked for a point (the box score's
## `attacks_blocked`, so it agrees with the stats however the block point came about).
func _remember_stuffs(number: int) -> void:
	for slot in ["a", "b"]:
		for line in stats_recorder.result.team(slot).players:
			var key: String = line.athlete_id
			var seen := int(_stuffs_counted.get(key, 0))
			for _new in range(line.attacks_blocked - seen):
				var stuffs: Array = stuffed_rallies.get(key, [])
				stuffs.append(number)
				stuffed_rallies[key] = stuffs
			_stuffs_counted[key] = line.attacks_blocked

## How many kill blocks `key`'s attacks have run into in the last Sanctions.STUFF_WINDOW
## rallies (P6's "stuffed repeatedly" trigger).
func _recent_stuffs(key: String) -> int:
	var count := 0
	for number in stuffed_rallies.get(key, []):
		if int(number) > rally_number - Sanctions.STUFF_WINDOW:
			count += 1
	return count

## Records a conduct by a team member (`member` is an athlete key, or "" for the team)
## and applies the sanction the scale gives: a point and service to the opponents for a
## penalty, a removal (through M7d's chain) for an expulsion or disqualification. Public
## so tests and, later, managers' outbursts (E4) can use it. Returns the event.
func impose_sanction(slot: String, member: String, conduct: String, cause: String) -> Dictionary:
	var sanction := Sanctions.sanction_for(conduct, member, sanction_records[slot])
	var event := {"type": "sanction", "team": slot, "member": member, "conduct": conduct, "sanction": sanction,
		"rule": Sanctions.RULES[sanction], "reason": cause, "set": current_set_number(),
		"before_rally": rally_number + 1, "applied": true,
		"score": [int(score.points[team_a]), int(score.points[team_b])]}
	command_queue.events.append(event)
	stats_recorder.record_sanction(event)
	last_decision_events.append(event)
	if Sanctions.costs_a_point(sanction):
		_award_penalty_point(other_slot(slot))
	var removal := Sanctions.removal_for(sanction)
	if not removal.is_empty() and not member.is_empty():
		var data := match_data_for_slot(slot)
		var player := data.find_athlete(member)
		if player != null and data.is_available(player):
			command_queue.pending.append(MatchCommand.forced_removal(slot, member, removal))
			_apply_pending(slot, [MatchCommand.Type.FORCED_REMOVAL])
		elif player != null and removal == Sanctions.DISQUALIFICATION:
			# Already off (expelled for this set): now out for the match as well.
			data.out_for_set.erase(member)
			data.out_for_match[member] = removal
	return event

## A penalty (21.3, 16.2): a point and the service to `slot`, outside any rally. It can
## end a set or the match like any other point.
func _award_penalty_point(slot: String) -> void:
	if match_over:
		return
	var winner := match_data_for_slot(slot).team
	if serving_team != winner:
		match_data_for_slot(slot).rotate_on_sideout()
	serving_team = winner
	if slot == run_slot:
		run_length += 1
	else:
		run_slot = slot
		run_length = 1
	last_point_winner_slot = slot
	stats_recorder.record_penalty_point(slot)
	var score_event: Dictionary = score.award_point(winner)
	timeline_recorder.record_penalty_point(self, slot, score_event)
	_handle_score_event(score_event)

## A timeout's hidden effect on the next rally (M7c), scaled by the run it
## stopped and the score. Its other real effect, the chance to change tactics,
## is the decision point itself; both teams also rest for the timeout (M8).
func _on_timeout(slot: String) -> void:
	var opponent := other_slot(slot)
	var run := run_length if run_slot == opponent else 0
	var margin := points_for_slot(slot) - points_for_slot(opponent)
	_timeout_effect_by_slot[slot] = float(_timeout_effect_by_slot.get(slot, 0.0)) \
		+ timeout_effect.rally_effect(run, margin)
	condition_tracker.rest_everyone(MatchConditionTracker.TIMEOUT_SECONDS)

## Plays the rally. After a timeout with a non-zero hidden effect, the favoured
## team's chance to win is lifted by that effect: with probability
## effect / (1 - q) the rally is re-simulated until the favoured team wins it,
## where q is its estimated chance anyway. Every rally shown is a real simulated
## rally, and a zero effect draws no extra random numbers, so it changes nothing.
func _resolve_rally(rally_ctx: RallyState) -> RallyState:
	var result: RallyState = rally_engine.resolve(rally_ctx)
	if not result.awaiting_decision.is_empty():
		return result
	var net := float(_timeout_effect_by_slot.get("a", 0.0)) - float(_timeout_effect_by_slot.get("b", 0.0))
	if is_zero_approx(net):
		return result
	var favoured := "a" if net > 0.0 else "b"
	var chance := _estimated_win_chance(favoured)
	var force := clampf(absf(net) / maxf(1.0 - chance, 0.05), 0.0, 1.0)
	if rng.randf() >= force:
		return result
	var tries := 0
	while slot_for_team(result.point_winner) != favoured and tries < MAX_TIMEOUT_RESIMULATIONS:
		result = rally_engine.resolve(_create_rally_context())
		if not result.awaiting_decision.is_empty():
			return result
		tries += 1
	return result

## The team's rate of winning rallies in its phase (side-out when receiving,
## break-point when serving) so far this match, pulled towards 0.5 early on.
func _estimated_win_chance(slot: String) -> float:
	var stats := stats_recorder.result.team(slot)
	var receiving := serving_team != (team_a if slot == "a" else team_b)
	var won := stats.side_outs if receiving else stats.break_points
	var played := stats.receive_rallies if receiving else stats.serve_rallies
	return (float(won) + 5.0) / (float(played) + 10.0)

## Start of a set: undo last set's substitutions, let each team choose its six
## and rotation, open new ledgers, reset the run and pick the first server
## (alternating between sets, a fresh coin toss for the fifth).
func _run_set_break() -> void:
	_set_break_pending = false
	for slot in ["a", "b"]:
		# An expelled player may play again in the next set (M7d).
		match_data_for_slot(slot).out_for_set.clear()
	for slot in ["a", "b"]:
		_record_libero_event(LiberoReplacement.withdraw(match_data_for_slot(slot), rally_number + 1))
	if current_set_number() > 1:
		condition_tracker.rest_everyone(MatchConditionTracker.SET_BREAK_SECONDS)
	var set_types := [MatchCommand.Type.SET_LINEUP, MatchCommand.Type.TACTIC_CHANGE]
	for slot in _decision_order():
		var match_data := match_data_for_slot(slot)
		var previous_six: Array[AthleteData] = []
		previous_six.assign(_set_start_six[slot])
		if previous_six.is_empty():
			previous_six = match_data.court_players.duplicate()
		match_data.set_lineup(previous_six)
		# An assistant leaves the manager's own starting lineup (the match plan) alone.
		if _coached_by_ai(slot) and not (assisted_slots.has(slot) and current_set_number() == 1):
			command_queue.pending.append_array(set_review_stage.decide_set_commands(self, slot, previous_six))
		_apply_pending(slot, set_types)
		_replace_unavailable_starters(slot)
		_set_start_six[slot] = match_data.court_players.duplicate()
	command_queue.at_set_break = false
	command_queue.start_set(current_set_number(), team_a_match_data, team_b_match_data)
	run_slot = ""
	run_length = 0

	var set_number := current_set_number()
	if set_number == 1:
		first_server_of_set = serving_team
	elif rules.is_deciding_set(set_number):
		first_server_of_set = team_a if rng.randf() < 0.5 else team_b
	else:
		first_server_of_set = team_b if first_server_of_set == team_a else team_a
	serving_team = first_server_of_set
	if not match_over:
		timeline_recorder.record_set_start(self)

func _build_pending_court_snapshots(rally_result: RallyState) -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	if rally_result == null:
		return snapshots
	var setup_snapshot := {
		"phase": "serve_setup",
		"timestamp": 0.0,
		"teams": [],
		"target_position": {}
	}
	if rally_result.serving_team_match_data != null:
		setup_snapshot["teams"].append(
			rally_result.serving_team_match_data.build_phase_context(
				"serve",
				-1.0,
				rally_result.server,
				true,
				rally_result.initial_player_tracking_states,
				0.0
			)
		)
	if rally_result.receiving_team_match_data != null:
		setup_snapshot["teams"].append(
			rally_result.receiving_team_match_data.build_phase_context(
				"receive",
				1.0,
				null,
				false,
				rally_result.initial_player_tracking_states,
				0.0
			)
		)
	var setup_ball_position := {"x": -(CourtGeometry.HALF_LENGTH + 0.4), "y": 2.6, "z": 0.0}
	if not setup_snapshot["teams"].is_empty():
		for player_data in setup_snapshot["teams"][0].get("players", []):
			var internal_state: Dictionary = player_data.get("internal_state", {})
			if bool(internal_state.get("is_server", false)):
				setup_ball_position = player_data.get("position", {}).duplicate(true)
				setup_ball_position["y"] = 2.6
				break
		setup_snapshot["ball_state"] = {"position": setup_ball_position}
	snapshots.append(setup_snapshot)

	# The phase contexts are built once and never changed, so they are shared (P2).
	for phase_context in rally_result.phase_context_history:
		snapshots.append({
			"phase": str(phase_context.get("phase", "")),
			"timestamp": float(phase_context.get("timestamp", 0.0)),
			"ball_state": phase_context.get("ball_state", {}),
			"target_position": phase_context.get("target_position", {}),
			"teams": phase_context.get("teams", [])
		})

	return snapshots

func _snapshots_for_rally_steps(raw_snapshots: Array[Dictionary], step_count: int) -> Array[Dictionary]:
	if raw_snapshots.is_empty() or step_count <= 0:
		return []
	# Shared, not copied (P2): nothing changes a snapshot once it is built, and the
	# debug views that show them copy what they keep.
	if step_count == 1:
		return [raw_snapshots[0]]

	var aligned: Array[Dictionary] = []
	for step_index in range(step_count):
		var raw_index := roundi(float(step_index) * float(raw_snapshots.size() - 1) / float(step_count - 1))
		aligned.append(raw_snapshots[raw_index])
	return aligned

func create_save_data() -> MatchSaveData:
	var save := MatchSaveData.new()

	save.team_a = team_a
	save.team_b = team_b
	save.score_data = score.serialise()
	save.rally_number = rally_number
	save.serving_team_name = serving_team.team_name
	save.rally_replays = rally_replays.duplicate(true)
	save.match_events = match_events().duplicate(true)
	save.timeout_effect = timeout_effect
	save.rules = rules
	save.command_journal = command_journal.duplicate(true)
	#save.team_a_rotation_index = team_a_state.rotation_index
	#save.team_b_rotation_index = team_b_state.rotation_index

	return save
