class_name TeamMatchData
extends RefCounted

var team: TeamData
## This match's own copy of the team's strategy. In-match tactic changes (M7)
## go here, never onto the club's TeamStrategy (AGENTS.md sim rule 6).
var strategy: TeamStrategy
var team_slot: String
var court_players: Array[AthleteData]
var bench_players: Array[AthleteData]
var sideout_rotations: int = 0
## Where this team's setter has set so far this match, by attack lane ({lane: count}).
## Opponents read it to adapt their block (M3b, ThreatModel.threats). Match-local.
var set_lane_history: Dictionary = {}
## Designated liberos and the one currently acting (M6 designates them through
## LiberoReplacement; a LIBERO_CHANGE swaps the acting one).
var liberos: Array[AthleteData] = []
var acting_libero: AthleteData = null
## The libero on court now (M6), the player they replaced (on the bench meanwhile) and
## that player's system slot, kept for their return. Null / -1 when the libero is off.
var libero_on_court: AthleteData = null
var libero_replaced: AthleteData = null
var libero_replaced_slot: int = -1
## The rally before which the last libero replacement happened (19.3.2.1 pacing).
var last_libero_replacement_rally: int = -1000
## The role the libero plays on court. The built-in libero role until the role editor
## lets a team define its own (docs/role-model.md 2.7).
var libero_role: PlayerRoleDefinition = RoleTemplates.libero()
## How this team uses its liberos in this match (LiberoReplacement.designate sets it from
## the strategy, or the AI's choice), and whether this competition lets a libero serve.
var libero_plan: LiberoPlan
var libero_may_serve: bool = false
## Players who may not play (M7d), by athlete key -> why: for the rest of the match
## (disqualified, exceptionally replaced, or injured and replaced) and for the rest of
## this set (expelled; cleared at the set break).
var out_for_match: Dictionary = {}
var out_for_set: Dictionary = {}
## Athlete keys that have had their one injury recovery time this match (17.1.2).
var recovery_used: Dictionary = {}
## Who makes this team's in-rally choices (M7b): the AI unless a manager's provider is set
## (MatchSimulation.set_decision_provider).
var decision_provider: DecisionProvider = DecisionProvider.new()
## The optional serve clock (M7b, rule 12.4.4): when a manager turns it on, a serve plan
## that took longer than the allowed time is a serve fault.
var serve_clock_enabled: bool = false
## Resolved role behaviours while a rally is being played (P2; RallyEngine turns it on and
## off). Null outside rallies, when lineups and roles may change.
var behaviour_cache: Variant = null
## P2: role behaviours resolved with no situation, kept from rally to rally
## (RoleResolver.behaviours_for): athlete -> phase -> read-only result; and phase positions
## (get_phase_position_for_player), which follow from those and the strategy's tables. They
## depend only on the court (who, in which order), the system slots, the liberos, the
## match's exceptions and receive priorities, and the strategy, so
## `refresh_resolved_behaviours()` picks the set kept for exactly that state at a rally's
## start (the court cycles through its rotations and libero swaps, so they come back), and
## every applied command but a timeout forgets them all (MatchCommandQueue), since a tactic
## change writes the strategy in place.
var resolved_behaviours: Dictionary = {}
var resolved_positions: Dictionary = {}
## P2: other answers worked out from those alone (kept_answer): athlete -> KeptAnswer ->
## value.
var resolved_answers: Dictionary = {}
## P2: the defensive positioning plan before the threats move it
## (SetPlayAnalysis.build_defensive_positioning_plan), by court side. It follows from the
## kept behaviours and positions alone, so it is kept with them; the set assessment builds
## one at nearly every second ball.
var resolved_plans: Dictionary = {}
## What they depend on (a copy, compared by value) -> [behaviours, positions, answers, plans].
var _resolved_by_state: Dictionary = {}
## The answers kept with the behaviours (kept_answer): the attack strategy's waiting spot
## (TeamAttackStrategy.attack_transition_local) and cover job (_cover_role_bucket), the
## block strategy's back-court spot (TeamBlockStrategy.backcourt_defence_local), and the
## kind of attacker the role makes a player (RoleResolver.attack_kind).
enum KeptAnswer { ATTACK_TRANSITION, COVER_BUCKET, BACKCOURT_DEFENCE, ATTACK_KIND }
## P2: athlete -> [stats key, "first last", rotation spot -> track keys] (labels_for,
## keys_for), for the movement planner's tracks, the set assessment and the engine's
## tracked-position lookups, which were formatting them for every player they asked about.
## None changes during a match.
var track_labels: Dictionary = {}

## The athlete's labels for the match (track_labels): [stats key, "first last", {spot: keys}].
func labels_for(athlete: AthleteData) -> Array:
	var labels: Variant = track_labels.get(athlete)
	if labels == null:
		labels = [MatchStatsRecorder.athlete_key(athlete), "%s %s" % [athlete.first_name, athlete.last_name], {}]
		track_labels[athlete] = labels
	return labels

## The athlete's player key (player_key_for_athlete) and tracking key ("team::player key", as
## RallyState.player_tracking_states is keyed) at their rotation spot now. P2: the set
## assessment and the engine's reach checks formatted these for every player they asked about.
func keys_for(athlete: AthleteData) -> PackedStringArray:
	var by_spot: Dictionary = labels_for(athlete)[2]
	var keys: Variant = by_spot.get(athlete.rotation_position)
	if keys == null:
		var player_key: String = player_key_for_athlete(athlete)
		keys = PackedStringArray([player_key, tracking_key_of(team, player_key)])
		by_spot[athlete.rotation_position] = keys
	return keys

## The tracking key for a player key: the team's name, then the player key.
static func tracking_key_of(of_team: TeamData, player_key: String) -> String:
	return "%s::%s" % [of_team.team_name if of_team != null else "UnknownTeam", player_key]

## Picks the kept behaviours and positions for the team's state now (new, empty ones for a
## state not seen since the last command). Slots are assigned first, as the rally's first
## role question would, so the state is the one the rally plays with.
func refresh_resolved_behaviours() -> void:
	var rotations: Array[int] = []
	for athlete in court_players:
		RoleResolver.slot_for(self, athlete)
		rotations.append(athlete.rotation_position if athlete != null else 0)
	var state := [court_players.duplicate(), rotations, liberos.duplicate(), role_slots.duplicate(),
		role_exceptions.duplicate(), receive_priorities.duplicate(), libero_role, strategy,
		strategy.active_system if strategy != null else null,
		strategy.preferred_setter_system if strategy != null else -1,
		team.active_system if team != null else null]
	var kept: Variant = _resolved_by_state.get(state)
	if kept == null:
		kept = [{}, {}, {}, {}]
		_resolved_by_state[state] = kept
	resolved_behaviours = kept[0]
	resolved_positions = kept[1]
	resolved_answers = kept[2]
	resolved_plans = kept[3]

func forget_resolved_behaviours() -> void:
	_resolved_by_state.clear()
	resolved_behaviours = {}
	resolved_positions = {}
	resolved_answers = {}
	resolved_plans = {}

## P2: an answer kept with the behaviours (KeptAnswer), or null when it isn't known yet or
## no rally is being played. Only for answers that follow from the athlete's rotation
## spot, slot and role, their behaviours with no situation and constant tables, which
## change only when the kept behaviours do; the movement planner and the set assessment
## ask for them for nearly every player at every contact.
func kept_answer(athlete: AthleteData, answer: KeptAnswer) -> Variant:
	if behaviour_cache == null or athlete == null:
		return null
	var by_answer: Variant = resolved_answers.get(athlete)
	return null if by_answer == null else (by_answer as Dictionary).get(answer)

## Keeps an answer worked out during a rally (see kept_answer); does nothing outside one.
func keep_answer(athlete: AthleteData, answer: KeptAnswer, value: Variant) -> void:
	if behaviour_cache == null or athlete == null:
		return
	var by_answer: Variant = resolved_answers.get(athlete)
	if by_answer == null:
		by_answer = {}
		resolved_answers[athlete] = by_answer
	by_answer[answer] = value
## Match-local role state (M5c). Which system slot each court athlete plays, kept by
## `RoleResolver` (a substitute inherits the free slot of their role), and the match's
## own role exceptions: between-rally tactic changes such as "our setter now blocks
## their opposite". The club's TeamSystem is never written.
var role_slots: Dictionary = {}
var role_exceptions: Array[PlayerRoleException] = []
## G4.1: receive priorities the manager set during the match, by athlete key
## (PlayerRoleDefinition.ReceivePriority); they override the player's role in serve receive.
var receive_priorities: Dictionary = {}

const CourtCoordinates = preload("res://_newhierarchy/simulation/team/roles/CourtCoordinateSystem.gd")
const ROTATION_BASE_POSITIONS := CourtCoordinates.ROTATION_ANCHORS

func _init(_team: TeamData):
	team = _team

	if team.court_players.is_empty():
		team.select_starting_lineup()

	# The match plays with its own copies of the athletes, so everything it
	# writes on them (rotation spots, the role a substitute takes on) stays
	# match-local. Copies keep their athlete_id, which stats and commands use.
	court_players = _copy_athletes(team.court_players)
	bench_players = _copy_athletes(team.bench_players)
	strategy = copy_strategy(team.team_strategy, team)
	# The club's starting six is in slot order (TeamLineupStrategy), so each starter
	# plays the role of the slot they're listed in.
	for slot in range(mini(court_players.size(), 6)):
		role_slots[court_players[slot]] = slot
	_sync_rotation_positions()

static func _copy_athletes(athletes: Array[AthleteData]) -> Array[AthleteData]:
	var copies: Array[AthleteData] = []
	for athlete in athletes:
		copies.append(athlete.duplicate() as AthleteData)
	return copies

## A per-match copy of a TeamStrategy. Exported settings are copied; the
## back-reference and the role system (not exported) are carried over.
static func copy_strategy(source: TeamStrategy, owner: TeamData) -> TeamStrategy:
	if source == null:
		return null
	var copy := source.duplicate() as TeamStrategy
	copy.team_data = owner
	copy.active_system = source.active_system
	return copy

func rotate_on_sideout() -> void:
	if court_players.size() < 2:
		return

	# Keep court_players in position order [1..6]. On side-out, team rotates:
	# P2 -> P1 (new server), P3 -> P2 ... P1 -> P6.
	var former_p1: AthleteData = court_players[0]
	for i in range(court_players.size() - 1):
		court_players[i] = court_players[i + 1]
	court_players[court_players.size() - 1] = former_p1
	sideout_rotations += 1
	_sync_rotation_positions()

## Swaps a bench player onto court in the outgoing player's spot (M7). The
## caller checks legality (TeamSetLedger). `slot` is the system slot whose role the
## incoming player plays, or MatchCommand.KEEP_OUTGOING_SLOT for the outgoing player's.
func substitute(outgoing: AthleteData, incoming: AthleteData, slot: int = MatchCommand.KEEP_OUTGOING_SLOT) -> void:
	var index := court_players.find(outgoing)
	if index == -1 or incoming == null:
		return
	var new_slot: int = RoleResolver.slot_for(self, outgoing) if slot == MatchCommand.KEEP_OUTGOING_SLOT else slot
	court_players[index] = incoming
	bench_players.erase(incoming)
	bench_players.append(outgoing)
	role_slots.erase(outgoing)
	if new_slot >= 0:
		role_slots[incoming] = new_slot
	_sync_rotation_positions()

## Puts `six` on court in position order (index 0 is position 1) and everyone
## else from the squad on the bench. Used at the start of each set.
func set_lineup(six: Array[AthleteData]) -> void:
	var squad: Array[AthleteData] = court_players + bench_players
	court_players = six.duplicate()
	bench_players.clear()
	for athlete in squad:
		if not court_players.has(athlete):
			bench_players.append(athlete)
	_sync_rotation_positions()

## Cuts the match squad to the score sheet's size (F8, rule 4.1.1): the six on court
## stay and the bench is cut from its end. Club squads can be bigger than a score
## sheet; picking *which* bench players dress is a manager choice that arrives with G5,
## so for now the bench order (the lineup strategy's) decides.
func limit_squad(max_squad_size: int) -> void:
	var bench_room: int = maxi(max_squad_size - court_players.size(), 0)
	# A libero the manager named (G5) makes the squad: the bench is cut from the end,
	# passing over them.
	var keep := strategy.libero_choice if strategy != null else ""
	var index := bench_players.size() - 1
	while bench_players.size() > bench_room and index >= 0:
		if bench_players[index].athlete_id != keep:
			liberos.erase(bench_players[index])
			bench_players.remove_at(index)
		index -= 1

## Whether the athlete may take part now (not removed for the match or this set).
func is_available(athlete: AthleteData) -> bool:
	var key := MatchStatsRecorder.athlete_key(athlete)
	return not out_for_match.has(key) and not out_for_set.has(key)

## Players who could stand in the six now: available and not a libero.
func eligible_players(include_set_removals: bool = true) -> Array[AthleteData]:
	var eligible: Array[AthleteData] = []
	for athlete in court_players + bench_players:
		if is_libero(athlete):
			continue
		var key := MatchStatsRecorder.athlete_key(athlete)
		if out_for_match.has(key) or (include_set_removals and out_for_set.has(key)):
			continue
		eligible.append(athlete)
	return eligible

func squad_size() -> int:
	return court_players.size() + bench_players.size()

func is_libero(athlete: AthleteData) -> bool:
	return liberos.has(athlete)

## The squad member with this athlete key (MatchStatsRecorder.athlete_key), or null.
func find_athlete(key: String) -> AthleteData:
	for athlete in court_players + bench_players:
		if MatchStatsRecorder.athlete_key(athlete) == key:
			return athlete
	return null

## court_players rotated so that `offset` players move back one spot each:
## the player at position offset+1 becomes the server.
static func rotated(six: Array[AthleteData], offset: int) -> Array[AthleteData]:
	var result: Array[AthleteData] = []
	for i in range(six.size()):
		result.append(six[(i + offset) % six.size()])
	return result

func get_server() -> AthleteData:
	if court_players.is_empty():
		push_error("No court players available for serving.")
		return null
	return court_players[0]

func player_key_for_athlete(athlete: AthleteData) -> String:
	if athlete == null:
		return ""
	return "%s %s#%d" % [athlete.first_name, athlete.last_name, int(athlete.rotation_position)]

func get_phase_position_for_player(athlete: AthleteData, phase: String, team_side: float, highlighted_player: AthleteData = null, has_ball_control: bool = false) -> Vector3:
	if athlete == null:
		return Vector3.ZERO
	# P2: within a rally the answer can't change (the lineup, rotations, roles and strategy
	# are fixed while the ball is in play), and from rally to rally only when the role
	# behaviours kept across rallies are forgotten, so it is kept with them.
	if behaviour_cache == null:
		return _phase_court_position(athlete, phase, team_side, highlighted_player, has_ball_control)
	# Kept by athlete, then phase, then the rest as a small number in the usual cases (no
	# player highlighted, or this one, on either end): building and hashing an array key
	# for every question was most of the cost.
	var by_phase: Variant = resolved_positions.get(athlete)
	if by_phase == null:
		by_phase = {}
		resolved_positions[athlete] = by_phase
	var by_rest: Variant = (by_phase as Dictionary).get(phase)
	if by_rest == null:
		by_rest = {}
		by_phase[phase] = by_rest
	var rest: Variant
	if (highlighted_player == null or highlighted_player == athlete) and (team_side == 1.0 or team_side == -1.0):
		rest = (1 if team_side > 0.0 else 0) + (2 if has_ball_control else 0) + (4 if highlighted_player != null else 0)
	else:
		rest = [team_side, highlighted_player, has_ball_control]
	var cached: Variant = (by_rest as Dictionary).get(rest)
	if cached == null:
		cached = _phase_court_position(athlete, phase, team_side, highlighted_player, has_ball_control)
		by_rest[rest] = cached
	return cached

## The libero on court, for serves aimed at them: a designated libero, or (until M6
## designates them) whoever carries the libero label.
func get_libero_on_court() -> AthleteData:
	for athlete in court_players:
		if RoleResolver.is_libero(self, athlete):
			return athlete
	return null

## Who takes the serve, from each player's resolved `receive_priority` (M5d): the
## primary receivers; if there are none, the secondary ones; if there are none of those
## either, everyone. In court order.
func get_serve_receive_candidates() -> Array[AthleteData]:
	var primary: Array[AthleteData] = []
	var secondary: Array[AthleteData] = []
	for athlete in court_players:
		var priority := int(RoleResolver.behaviours_for(self, athlete, PlayerRoleException.Phase.RECEIVE).receive_priority)
		if priority == PlayerRoleDefinition.ReceivePriority.PRIMARY:
			primary.append(athlete)
		elif priority == PlayerRoleDefinition.ReceivePriority.SECONDARY:
			secondary.append(athlete)

	if not primary.is_empty():
		return primary
	if not secondary.is_empty():
		return secondary
	return court_players.duplicate()

func get_best_receiver() -> AthleteData:
	var candidates: Array[AthleteData] = get_serve_receive_candidates()
	if candidates.is_empty():
		return null

	var best: AthleteData = candidates[0]
	for athlete in candidates:
		if athlete.reception > best.reception:
			best = athlete
	return best

func get_worst_receiver() -> AthleteData:
	var candidates: Array[AthleteData] = get_serve_receive_candidates()
	if candidates.is_empty():
		return null

	var worst: AthleteData = candidates[0]
	for athlete in candidates:
		if athlete.reception < worst.reception:
			worst = athlete
	return worst

## The strongest middle attacker on court (by role, M5f), for serves aimed at them.
func get_best_middle_attacker() -> AthleteData:
	var best: AthleteData = null
	var best_score: float = -INF
	for athlete in court_players:
		if RoleResolver.attack_kind(self, athlete) != "middle":
			continue
		var score: float = athlete.spike + athlete.spike_height * 100.0 * 0.35
		if score > best_score:
			best = athlete
			best_score = score
	return best

## True while this team serves the current rally. Set by MatchSimulation at the
## start of each rally; only the serving team's position-1 player is the server.
var is_serving: bool = false

func build_phase_context(
	phase: String,
	team_side: float,
	highlighted_player: AthleteData = null,
	has_ball_control: bool = false,
	movement_states: Dictionary = {},
	current_time: float = 0.0
) -> Dictionary:
	var players: Array[Dictionary] = []
	for athlete in court_players:
		# P2: the keys kept for the match rather than formatted for every snapshot.
		var keys: PackedStringArray = keys_for(athlete) if athlete != null else PackedStringArray(["", "%s::" % team.team_name])
		var player_key: String = keys[0]
		var tracking_key: String = keys[1]
		var movement_state: PlayerTrack = movement_states.get(tracking_key)
		# Only work out the formation spot when the movement planner has no position (P2:
		# as a get() default it was computed for every player of every snapshot).
		var court_position: Vector3 = movement_state.position if movement_state != null \
			else _phase_court_position(athlete, phase, team_side, highlighted_player, has_ball_control)
		players.append(_serialise_player_context(
			athlete,
			court_position,
			phase,
			highlighted_player,
			has_ball_control,
			movement_state,
			current_time
		))

	return {
		"team_name": team.team_name,
		"team_slot": team_slot,
		"phase": phase,
		"sideout_rotations": sideout_rotations,
		"players": players
	}

func _sync_rotation_positions() -> void:
	for i in range(court_players.size()):
		court_players[i].rotation_position = i + 1

func _phase_court_position(athlete: AthleteData, phase: String, team_side: float, highlighted_player: AthleteData, has_ball_control: bool) -> Vector3:
	var local: Vector3 = ROTATION_BASE_POSITIONS.get(int(clamp(athlete.rotation_position, 1, 6)), Vector3(6.0, 0.0, 0.0))
	if strategy != null:
		local = strategy.phase_local_target(
			athlete,
			self,
			phase,
			highlighted_player,
			has_ball_control
		)
	return CourtGeometry.to_world(local, team_side)

func _serialise_player_context(
	athlete: AthleteData,
	court_position: Vector3,
	phase: String,
	highlighted_player: AthleteData,
	has_ball_control: bool,
	movement_state: PlayerTrack = null,
	current_time: float = 0.0
) -> Dictionary:
	var role_id: int = RoleResolver.slot_for(self, athlete)
	var rotation_position: int = int(athlete.rotation_position)
	var is_highlighted: bool = athlete == highlighted_player
	var is_front_row: bool = rotation_position >= 2 and rotation_position <= 4
	var stamina: float = float(athlete.stamina)
	var animation_state := _build_replay_animation_state(athlete, phase, is_highlighted, has_ball_control, is_front_row)
	var internal_state := {
		"role_id": role_id,
		"role_name": _role_name(athlete),
		"rotation_position": rotation_position,
		"is_front_row": is_front_row,
		"is_back_row": not is_front_row,
		"is_server": is_serving and rotation_position == 1,
		"is_in_serving_position": rotation_position == 1,
		"is_highlighted": is_highlighted,
		"has_ball_control": has_ball_control,
		"phase_focus": _phase_focus_label(phase, is_highlighted, has_ball_control, is_front_row),
		"phase_readiness": _phase_readiness(athlete, phase, is_front_row),
		"stamina": stamina,
		"fatigue": float(clamp(1.0 - stamina, 0.0, 1.0)),
		"game_read": float(athlete.game_read),
		"speed": float(athlete.speed),
		"vertical_jump": float(athlete.vertical_jump),
		"spike_height": float(athlete.spike_height),
		"block_height": float(athlete.block_height),
		"skills": {
			"serve": float(athlete.serve),
			"reception": float(athlete.reception),
			"set": float(athlete.set),
			"spike": float(athlete.spike),
			"block": float(athlete.block)
		}
	}
	if movement_state != null:
		internal_state["movement"] = {
			"current_position": {
				"x": court_position.x,
				"y": court_position.y,
				"z": court_position.z
			},
			"goal_position": VectorData.to_dict(movement_state.goal_position),
			"start_position": VectorData.to_dict(movement_state.start_position),
			"phase": movement_state.phase,
			"state": movement_state.movement_state,
			"intent": movement_state.movement_intent,
			"plan_type": movement_state.plan_type,
			"plan_start_time": movement_state.plan_start_time,
			"expected_arrival_time": movement_state.expected_arrival_time,
			"time_remaining": movement_state.time_remaining,
			"distance_to_goal": movement_state.distance_to_goal,
			"movement_complete": movement_state.movement_complete,
			"is_airborne": movement_state.is_airborne,
			"takeoff_time": movement_state.takeoff_time,
			"contact_time": movement_state.contact_time,
			"landing_time": movement_state.landing_time,
			"jump_height": movement_state.jump_height,
			"substeps": movement_state.substeps.duplicate(true),
			# Shared, not copied: the planner makes a new path for each plan (P2).
			"path": movement_state.path
		}

	return {
		"player_key": player_key_for_athlete(athlete),
		"athlete_key": MatchStatsRecorder.athlete_key(athlete),
		"player_name": "%s %s" % [athlete.first_name, athlete.last_name],
		"position": {
			"x": court_position.x,
			"y": court_position.y,
			"z": court_position.z
		},
		"animation": animation_state,
		"internal_state": internal_state
	}

func _build_replay_animation_state(
	athlete: AthleteData,
	phase: String,
	is_highlighted: bool,
	has_ball_control: bool,
	is_front_row: bool
) -> Dictionary:
	var animation_name := "idle_base_stub"
	var playback_mode := "loop"
	var intent := "hold_shape"

	if is_highlighted:
		match phase:
			"serve":
				animation_name = "serve_contact_stub"
				playback_mode = "one_shot"
				intent = "strike_ball"
			"receive":
				animation_name = "dig_contact_stub"
				playback_mode = "one_shot"
				intent = "absorb_ball"
			"set":
				animation_name = "jump_set_stub"
				playback_mode = "one_shot"
				intent = "distribute_ball"
			"attack":
				animation_name = "spike_contact_stub"
				playback_mode = "one_shot"
				intent = "terminal_attack"
			"block":
				animation_name = "block_press_stub"
				playback_mode = "one_shot"
				intent = "seal_net"
	else:
		match phase:
			"serve":
				animation_name = "serve_receive_shape_stub"
				intent = "prepare_transition"
			"receive":
				animation_name = "receive_ready_stub"
				intent = "form_passing_shape"
			"set":
				animation_name = "approach_adjust_stub" if is_front_row else "coverage_balance_stub"
				intent = "attack_window_adjustment" if is_front_row else "coverage_balance"
			"attack":
				animation_name = "approach_run_stub" if is_front_row else "coverage_read_stub"
				intent = "attack_approach" if is_front_row else "coverage_read"
			"block":
				animation_name = "block_ready_stub" if is_front_row else "defensive_cover_stub"
				intent = "net_press_ready" if is_front_row else "dig_cover"

	if has_ball_control and not is_highlighted:
		animation_name = "transition_support_stub"
		intent = "support_ball_control"

	return {
		"name": animation_name,
		"intent": intent,
		"playback_mode": playback_mode,
		"speed_scale": clamp(0.8 + float(athlete.speed) * 0.08, 0.7, 1.5),
		"is_stub": true,
		"source": "phase_context_heuristic"
	}

func _phase_focus_label(phase: String, is_highlighted: bool, has_ball_control: bool, is_front_row: bool) -> String:
	if is_highlighted:
		match phase:
			"serve":
				return "ball_contact"
			"receive":
				return "first_contact"
			"set":
				return "distribution"
			"attack":
				return "terminal_swing"
			"block":
				return "block_contact"

	if has_ball_control:
		match phase:
			"receive":
				return "passing_shape"
			"set":
				return "transition_support"
			"attack":
				return "coverage"

	if phase == "block":
		return "net_press" if is_front_row else "defensive_cover"

	return "base_defence" if is_front_row else "backcourt_balance"

func _phase_readiness(athlete: AthleteData, phase: String, is_front_row: bool) -> float:
	var primary_skill: float = 50.0
	match phase:
		"serve":
			primary_skill = float(athlete.serve)
		"receive":
			primary_skill = float(athlete.reception)
		"set":
			primary_skill = float(athlete.set)
		"attack":
			primary_skill = float(athlete.spike if is_front_row else athlete.reception)
		"block":
			primary_skill = float(athlete.block if is_front_row else athlete.reception)

	return float(clamp(primary_skill / 100.0 * 0.65 + athlete.game_read * 0.4 + athlete.stamina * 0.15, 0.0, 1.0))

## The name the replay shows for a player's job: "libero" for a designated libero, else
## the display name of their slot's role ("unknown" without one). `role_id` is the slot.
func _role_name(athlete: AthleteData) -> String:
	if RoleResolver.is_libero(self, athlete):
		return "libero"
	if RoleResolver.slot_for(self, athlete) < 0:
		return "unknown"
	return RoleResolver.role_of(self, athlete).display_name
