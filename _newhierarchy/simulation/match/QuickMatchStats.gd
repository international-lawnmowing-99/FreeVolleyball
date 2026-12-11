class_name QuickMatchStats
extends RefCounted

## M11b: box-score lines for a quick-model match (QuickMatchModel), so scouts have touches
## to count in matches nobody plays in detail. The quick model decides only who wins each
## rally; this class then tells a short story of the rally that ends that way (the serve,
## the reception, each set that went wrong, each attack and how it ended, who blocked or dug it) and counts it the
## way MatchStatsRecorder counts a detailed rally. Stories are drawn from each player's
## ratings and role, and redrawn until one ends with the quick model's winner, so the box
## score always reconciles with the score.
##
## Roles come from the team's system: the starting six are in slot order (RoleFit's best
## lineup), so each plays its slot's built-in role. A custom role falls back to a guess
## from the six (roles_by_guess). The libero is the bench's best libero by role fit, as
## LiberoReplacement designates, and takes the back-row middle's place in reception and
## defence.
##
## Rates are first guesses tuned against the detailed engine with
## tools/calibration/quick_stats.gd (by role and strength gap). Its own RNG, so the quick
## model's scores are the same with or without statistics.

const SETTER := "setter"
const OPPOSITE := "opposite"
const MIDDLE := "middle"
const OUTSIDE := "outside"
const LIBERO := "libero"

## Serve: logit of a service error, and of an ace given the serve is in. Ratings move
## them per point of the server's serve against the match's mean skill (errors) or
## against the receiver's reception (aces).
static var SERVICE_ERROR_LOGIT: float = -1.75
static var SERVICE_ERROR_SLOPE: float = -0.035
static var ACE_LOGIT: float = -2.7
static var ACE_SLOPE: float = 0.035
## Share of aces the receiver touched (a reception error) rather than never reached.
static var ACE_TOUCHED: float = 0.6
## Reception grades given the serve is in and not an ace: logits of perfect and of good
## against poor, moved by reception − serve.
static var PERFECT_LOGIT: float = 1.3
static var GOOD_LOGIT: float = 1.1
static var GRADE_SLOPE: float = 0.02
## Attack outcome weights (log, against "in play and dug" = 0): kill, error, blocked and a
## blocker's net fault, at a perfect pass between even teams.
static var KILL_LOG: float = 0.75
static var ERROR_LOG: float = -1.35
static var BLOCKED_LOG: float = -1.25
static var NET_FAULT_LOG: float = -4.0
## Per point of the hitter's attack against the defence (kills) or the block (blocked).
static var KILL_SLOPE: float = 0.035
static var BLOCKED_SLOPE: float = 0.025
static var ERROR_SLOPE: float = -0.02
## Kill weight (log) by the hitter's role: middles hit quicks against a late block.
const ROLE_KILL := {"middle": 0.45, "setter": -0.3}
## How the attack's set quality (1 off a perfect pass) moves kills and errors.
static var QUALITY_KILL: float = 1.2
static var QUALITY_ERROR: float = -0.8
## Set quality off each reception grade, and off a dig.
const QUALITY := {"perfect": 1.0, "good": 0.8, "poor": 0.5, "dig": 0.55}
## Share of blocked attacks stopped by one blocker; the rest by two (two assists).
static var SOLO_BLOCK: float = 0.65
## Chance the setter makes the set (and so the assist) off a reception, and off a dig.
static var SETTER_SETS_FIRST: float = 0.97
static var SETTER_SETS_TRANSITION: float = 0.88
## Setting errors (M11b.2): the logit of the set going wrong (a ball-handling fault or a set
## nobody can play) before an attack, moved per point of the setter's set rating against the
## match's mean skill and by the quality of the ball they set (1 off a perfect pass).
static var SET_ERROR_LOGIT: float = -5.9
static var SET_ERROR_SLOPE: float = -0.18
static var SET_ERROR_QUALITY: float = -1.5
## Safety cap on attacks in one story, and on redraws to match the quick model's winner.
const MAX_ATTACKS := 20
const MAX_DRAWS := 40

var rng := RandomNumberGenerator.new()
var result := MatchResult.new()
## Per team (0 = a, 1 = b): the six in rotation order, their roles, the libero (or null)
## and each athlete's line.
var _sixes: Array = []
var _roles: Array = []
var _liberos: Array = []
var _lines: Array = [{}, {}]
var _mean_skill: float = 0.0

func _init(team_a: TeamData, team_b: TeamData, sixes: Array, rules: RulesProfile, seed_value: int) -> void:
	rng.seed = seed_value
	result.team_a.team_name = team_a.team_name
	result.team_b.team_name = team_b.team_name
	_sixes = sixes
	var total := 0.0
	for index in range(2):
		var team: TeamData = team_a if index == 0 else team_b
		_roles.append(roles_of(team, sixes[index]))
		_liberos.append(libero_of(team, rules))
		for athlete in sixes[index]:
			total += float(athlete.serve + athlete.reception + athlete.set + athlete.spike + athlete.block) / 5.0
	_mean_skill = total / 12.0

## Roles of a team's six (in slot order, as TeamData keeps its starting six).
static func roles_of(team: TeamData, six: Array) -> Array[String]:
	var system: TeamSystem = team.team_strategy.playing_system() if team.team_strategy != null else team.active_system
	var guessed := roles_by_guess(six)
	var roles: Array[String] = []
	for i in range(6):
		var role_id := system.role_for_slot(i).id if system != null else ""
		match role_id:
			RoleTemplates.SETTER_ID:
				roles.append(SETTER)
			RoleTemplates.OPPOSITE_ID:
				roles.append(OPPOSITE)
			RoleTemplates.MIDDLE_ID:
				roles.append(MIDDLE)
			RoleTemplates.OUTSIDE_ID:
				roles.append(OUTSIDE)
			_:
				roles.append(guessed[i])
	return roles

## Roles of a six in rotation order without a system: the best setter, the player opposite
## them, and of the two remaining pairs the one that blocks more than it passes as middles.
static func roles_by_guess(six: Array) -> Array[String]:
	var roles: Array[String] = []
	roles.resize(6)
	var setter := 0
	for i in range(6):
		if float(six[i].set) > float(six[setter].set):
			setter = i
	roles[setter] = SETTER
	roles[(setter + 3) % 6] = OPPOSITE
	var pair_one := [(setter + 1) % 6, (setter + 4) % 6]
	var pair_two := [(setter + 2) % 6, (setter + 5) % 6]
	var middles := pair_one if _blocks_more(six, pair_one) > _blocks_more(six, pair_two) else pair_two
	for i in range(6):
		if roles[i] == "":
			roles[i] = MIDDLE if middles.has(i) else OUTSIDE
	return roles

static func _blocks_more(six: Array, pair: Array) -> float:
	var total := 0.0
	for i in pair:
		total += float(six[i].block) - float(six[i].reception) + 20.0 * (float(six[i].block_height) - 3.0)
	return total

## The libero a detailed match would designate: the bench's best fit for the libero role.
static func libero_of(team: TeamData, rules: RulesProfile) -> AthleteData:
	if team.bench_players.is_empty() or LiberoReplacement.libero_count(team.match_players.size(), rules) == 0:
		return null
	var role := RoleTemplates.libero()
	var best: AthleteData = null
	var best_fit := -INF
	for athlete in team.bench_players:
		var fit := RoleFit.fit(athlete, role)
		if fit > best_fit:
			best = athlete
			best_fit = fit
	return best

## Counts one rally the quick model has decided: team `serving` (0 or 1) served, each team
## had rotated `rotations` times, and `winner` won it.
func rally(serving: int, rotations: Array, winner: int) -> void:
	var story: Array = []
	for _draw in range(MAX_DRAWS):
		story = _story(serving, rotations)
		if int(story[-1]["winner"]) == winner:
			break
	if int(story[-1]["winner"]) != winner:
		# Nothing ended the right way (a mismatch the quick model makes very rarely): count
		# the serve and the reception, and give the point to the winner unattributed.
		story = story.slice(0, 1)
		story[0] = {"winner": winner, "serve": story[0]["serve"], "unattributed": true}
	_count(story, serving, winner)

## One drawn rally: a list of steps, the last carrying "winner".
func _story(serving: int, rotations: Array) -> Array:
	var receiving := 1 - serving
	var server: AthleteData = _at(serving, rotations[serving], 1)
	var steps: Array = []
	var serve_skill := float(server.serve)
	if rng.randf() < _logistic(SERVICE_ERROR_LOGIT + SERVICE_ERROR_SLOPE * (serve_skill - _mean_skill)):
		steps.append({"serve": server, "service_error": true, "winner": receiving})
		return steps
	var receiver := _receiver(receiving, rotations[receiving])
	var edge := float(receiver.reception) - serve_skill
	if rng.randf() < _logistic(ACE_LOGIT - ACE_SLOPE * edge):
		var touched := rng.randf() < ACE_TOUCHED
		steps.append({"serve": server, "ace": true, "receiver": receiver if touched else null, "winner": serving})
		return steps
	var perfect := exp(PERFECT_LOGIT + GRADE_SLOPE * edge)
	var good := exp(GOOD_LOGIT + 0.5 * GRADE_SLOPE * edge)
	var roll := rng.randf() * (perfect + good + 1.0)
	var grade := "perfect" if roll < perfect else ("good" if roll < perfect + good else "poor")
	steps.append({"serve": server, "receiver": receiver, "grade": grade})
	var attacking := receiving
	var quality: float = QUALITY[grade]
	var first := true
	for _attack in range(MAX_ATTACKS):
		var step := _attack_step(attacking, rotations, quality, first)
		steps.append(step)
		if step.has("winner"):
			return steps
		attacking = 1 - attacking
		quality = QUALITY["dig"]
		first = false
	# The cap: the last dig fails, as in the detailed engine.
	steps[-1]["dig_failed"] = true
	steps[-1]["winner"] = 1 - attacking
	return steps

## One attack by `attacking` and how it ended.
func _attack_step(attacking: int, rotations: Array, quality: float, first: bool) -> Dictionary:
	var defending := 1 - attacking
	var hitter := _hitter(attacking, rotations[attacking], quality)
	var setter := _set_by(attacking, rotations[attacking], first)
	if setter != null and setter != hitter and rng.randf() < _logistic(SET_ERROR_LOGIT
			+ SET_ERROR_SLOPE * (float(setter.set) - _mean_skill) + SET_ERROR_QUALITY * (quality - 1.0)):
		return {"hitter": hitter, "setter": setter, "attacking": attacking, "set_error": true, "winner": defending}
	var front: Array = _front(defending, rotations[defending])
	var attack := _attack_skill(hitter)
	var block := _mean_block(front)
	var defence := _mean_defence(defending, rotations[defending])
	var weights := [
		exp(KILL_LOG + float(ROLE_KILL.get(_role_of(attacking, rotations[attacking], hitter), 0.0))
			+ KILL_SLOPE * (attack - (block + defence) / 2.0) + QUALITY_KILL * (quality - 1.0)),
		exp(ERROR_LOG + ERROR_SLOPE * (float(hitter.spike) - _mean_skill) + QUALITY_ERROR * (quality - 1.0)),
		exp(BLOCKED_LOG + BLOCKED_SLOPE * (block - attack)),
		exp(NET_FAULT_LOG),
		1.0,
	]
	var outcome := _pick_index(weights)
	var step := {"hitter": hitter, "setter": setter, "attacking": attacking}
	match outcome:
		0:
			step["kill"] = true
			step["winner"] = attacking
		1:
			step["error"] = true
			step["winner"] = defending
		2:
			step["blocked"] = true
			step["blockers"] = _blockers(defending, rotations[defending])
			step["winner"] = defending
		3:
			step["net_fault"] = _blockers(defending, rotations[defending])[0]
			step["winner"] = attacking
		_:
			step["digger"] = _digger(defending, rotations[defending])
	return step

func _count(story: Array, serving: int, winner: int) -> void:
	var receiving := 1 - serving
	var serve_team := result.team(_slot(serving))
	var receive_team := result.team(_slot(receiving))
	result.total_rallies += 1
	serve_team.serve_rallies += 1
	receive_team.receive_rallies += 1
	if winner == serving:
		serve_team.break_points += 1
	else:
		receive_team.side_outs += 1
	var winning := result.team(_slot(winner))
	winning.points_won += 1
	var first: Dictionary = story[0]
	_line(serving, first["serve"]).serve_attempts += 1
	if first.get("unattributed", false):
		winning.points_unattributed += 1
		return
	if first.get("service_error", false):
		_line(serving, first["serve"]).service_errors += 1
		winning.points_from_opponent_errors += 1
		return
	if first.get("ace", false):
		_line(serving, first["serve"]).aces += 1
		winning.points_from_aces += 1
		if first["receiver"] != null:
			var touched := _line(receiving, first["receiver"])
			touched.reception_attempts += 1
			touched.reception_errors += 1
		return
	var reception := _line(receiving, first["receiver"])
	reception.reception_attempts += 1
	match str(first["grade"]):
		"perfect":
			reception.reception_perfect += 1
		"good":
			reception.reception_good += 1
		_:
			reception.reception_poor += 1
	for i in range(1, story.size()):
		var step: Dictionary = story[i]
		var attacking := int(step["attacking"])
		var defending := 1 - attacking
		var hitter: AthleteData = step["hitter"]
		if step.get("set_error", false):
			# The set went wrong, so nobody attacked.
			_line(attacking, step["setter"]).setting_errors += 1
			winning.points_from_opponent_errors += 1
			continue
		_line(attacking, hitter).attack_attempts += 1
		if step.get("kill", false):
			_line(attacking, hitter).kills += 1
			winning.points_from_kills += 1
			var setter: AthleteData = step["setter"]
			if setter != null and setter != hitter:
				_line(attacking, setter).set_assists += 1
		elif step.get("error", false):
			_line(attacking, hitter).attack_errors += 1
			winning.points_from_opponent_errors += 1
		elif step.get("blocked", false):
			_line(attacking, hitter).attacks_blocked += 1
			winning.points_from_blocks += 1
			var blockers: Array = step["blockers"]
			if blockers.size() == 1:
				_line(defending, blockers[0]).block_solos += 1
			else:
				for blocker in blockers:
					_line(defending, blocker).block_assists += 1
		elif step.has("net_fault"):
			_line(defending, step["net_fault"]).blocking_errors += 1
			winning.points_from_opponent_errors += 1
		elif step.get("dig_failed", false):
			winning.points_from_kills += 1
			_line(attacking, hitter).kills += 1
		else:
			_line(defending, step["digger"]).digs += 1

## Starts set `set_number`'s line (M9.1): what is counted from here on is that set's.
func begin_set(set_number: int) -> void:
	_publish_lines(false)
	result.mark_set(set_number)

## Puts the player lines kept while counting into the result, sorted by athlete id at the end.
func _publish_lines(sorted: bool) -> void:
	for index in range(2):
		var ordered: Array = _lines[index].values()
		if sorted:
			ordered.sort_custom(func(x: PlayerMatchStats, y: PlayerMatchStats) -> bool: return x.athlete_id < y.athlete_id)
		result.team(_slot(index)).players.assign(ordered)

## Fills in the set scores, the winner and the per-set lines once the match is over.
func finish(sets: Array, sets_to_win: int) -> MatchResult:
	result.set_scores.assign(sets)
	var won := [0, 0]
	for set_score in sets:
		won[0 if set_score.x > set_score.y else 1] += 1
	result.winner_slot = "a" if won[0] >= sets_to_win else ("b" if won[1] >= sets_to_win else "")
	_publish_lines(true)
	result.refresh_set_lines()
	return result

# --- who plays the ball ---

## The athlete at rotation position `position` (1-6) after `rotation` rotations.
func _at(team: int, rotation: int, position: int) -> AthleteData:
	return _sixes[team][(position - 1 + rotation) % 6]

func _role_of(team: int, rotation: int, athlete: AthleteData) -> String:
	for position in range(1, 7):
		if _at(team, rotation, position) == athlete:
			return _role_at(team, rotation, position)
	return LIBERO

func _role_at(team: int, rotation: int, position: int) -> String:
	return _roles[team][(position - 1 + rotation) % 6]

func _front(team: int, rotation: int) -> Array:
	return [_at(team, rotation, 2), _at(team, rotation, 3), _at(team, rotation, 4)]

## Who passes a serve: the libero (or the back-row middle without one) and the two
## outside hitters, the setter and opposite hidden as reception formations hide them.
func _receiver(team: int, rotation: int) -> AthleteData:
	var candidates: Array = []
	var weights: Array = []
	for position in range(1, 7):
		var role := _role_at(team, rotation, position)
		var athlete := _at(team, rotation, position)
		var back := position in [1, 5, 6]
		var weight := 0.0
		if role == OUTSIDE:
			weight = 1.0
		elif role == OPPOSITE:
			weight = 0.6
		elif role == MIDDLE and back:
			if _liberos[team] != null:
				athlete = _liberos[team]
				weight = 1.15
			else:
				weight = 0.8
		if weight > 0.0:
			candidates.append(athlete)
			weights.append(weight)
	return candidates[_pick_index(weights)]

## Who attacks off a set of `quality`: front-row outsides and opposite most, middles off
## good sets, back-row hitters now and then, the setter's dump rarely.
func _hitter(team: int, rotation: int, quality: float) -> AthleteData:
	var candidates: Array = []
	var weights: Array = []
	for position in range(1, 7):
		var role := _role_at(team, rotation, position)
		var front := position in [2, 3, 4]
		var weight := 0.0
		match role:
			OUTSIDE:
				weight = 1.1 if front else 0.35
			OPPOSITE:
				weight = 0.9 if front else 0.3
			MIDDLE:
				weight = 0.75 * quality * quality if front else 0.0
			SETTER:
				weight = 0.12 if front else 0.0
		if weight > 0.0:
			var athlete := _at(team, rotation, position)
			candidates.append(athlete)
			weights.append(weight * exp(0.02 * (float(athlete.spike) - _mean_skill)))
	return candidates[_pick_index(weights)]

## Who sets the attack: the setter almost always off a reception, less often off a dig
## (when the setter dug it, or chased a poor one), else the libero or another player.
func _set_by(team: int, rotation: int, first: bool) -> AthleteData:
	if rng.randf() < (SETTER_SETS_FIRST if first else SETTER_SETS_TRANSITION):
		for position in range(1, 7):
			if _role_at(team, rotation, position) == SETTER:
				return _at(team, rotation, position)
	if _liberos[team] != null and rng.randf() < 0.5:
		return _liberos[team]
	return _at(team, rotation, 1 + rng.randi() % 6)

## The blockers who stop an attack: one or two from the front row, middles most.
func _blockers(team: int, rotation: int) -> Array:
	var front := _front(team, rotation)
	var weights: Array = []
	for position in [2, 3, 4]:
		var role := _role_at(team, rotation, position)
		var weight := 1.2 if role == MIDDLE else (0.9 if role == SETTER else 1.0)
		weights.append(weight * exp(0.03 * (float(_at(team, rotation, position).block) - _mean_skill)))
	var first := _pick_index(weights)
	if rng.randf() < SOLO_BLOCK:
		return [front[first]]
	weights[first] = 0.0
	return [front[first], front[_pick_index(weights)]]

## Who digs an attack: anyone on court about as often, the outsides and the front-row
## middle (balls off the block) a little more, the libero a little less (as the detailed
## engine plays, M11b).
const DIG_WEIGHT := {"setter": 1.45, "opposite": 1.5, "outside": 1.6, "middle": 1.8, "libero": 0.95}

func _digger(team: int, rotation: int) -> AthleteData:
	var candidates: Array = []
	var weights: Array = []
	for position in range(1, 7):
		var athlete := _at(team, rotation, position)
		var role := _role_at(team, rotation, position)
		if role == MIDDLE and position in [1, 5, 6] and _liberos[team] != null:
			athlete = _liberos[team]
			role = LIBERO
		candidates.append(athlete)
		weights.append(float(DIG_WEIGHT[role]) * exp(0.02 * (float(athlete.reception) - _mean_skill)))
	return candidates[_pick_index(weights)]

# --- strengths, as QuickMatchModel measures them ---

static func _attack_skill(hitter: AthleteData) -> float:
	return float(hitter.spike) + 10.0 * (float(hitter.spike_height) - 3.0)

static func _mean_block(front: Array) -> float:
	var total := 0.0
	for athlete in front:
		total += float(athlete.block) + 10.0 * (float(athlete.block_height) - 2.9)
	return total / front.size()

func _mean_defence(team: int, rotation: int) -> float:
	var total := 0.0
	for position in [1, 5, 6]:
		var athlete := _at(team, rotation, position)
		if _role_at(team, rotation, position) == MIDDLE and _liberos[team] != null:
			athlete = _liberos[team]
		total += float(athlete.reception)
	return total / 3.0

# --- plumbing ---

func _line(team: int, athlete: AthleteData) -> PlayerMatchStats:
	var key := MatchStatsRecorder.athlete_key(athlete)
	var lines: Dictionary = _lines[team]
	if not lines.has(key):
		var line := PlayerMatchStats.new()
		line.athlete_id = key
		line.player_name = "%s %s" % [athlete.first_name, athlete.last_name]
		line.team_slot = _slot(team)
		lines[key] = line
	return lines[key]

static func _slot(team: int) -> String:
	return "a" if team == 0 else "b"

func _pick_index(weights: Array) -> int:
	var total := 0.0
	for weight in weights:
		total += float(weight)
	var roll := rng.randf() * total
	for i in range(weights.size()):
		roll -= float(weights[i])
		if roll < 0.0:
			return i
	return weights.size() - 1

static func _logistic(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))
