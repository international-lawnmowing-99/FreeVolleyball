class_name ForcedRemoval
extends RefCounted

## A player forced off (M7d; rules 6.4, 15.7, 15.8, 17.1, 19.4): injured (A3b's
## MatchInjuries), ill, expelled or disqualified (P6). A FORCED_REMOVAL command
## stands in for illness, and in tests. The team goes down the rules' chain until one step works:
##
## 1. A legal substitution within the set's limits and the re-entry rules (15.6).
## 2. An exceptional substitution (15.7, 15.8): any player not on court except the
##    liberos and the player the libero has replaced. It doesn't use up the set's limit,
##    and the player who left may not return in the match.
## 3. For injury or illness only, a 3-minute recovery (17.1.2), once per player per match:
##    the player stays on.
## 4. Otherwise the team is incomplete (6.4.3, 7.3.1): it loses the set, or the match if
##    it can't field six eligible players for the next set either.
##
## A libero who is removed leaves the court (the player they replaced comes back), and
## the other libero takes over, or else a player not on court is re-designated (19.4).
## A player removed while on the bench just becomes unavailable.
##
## Who may play again: an expelled player misses the rest of the set; a disqualified one,
## an exceptionally replaced one and (until A3b models recovery) an injured or ill one
## miss the rest of the match.

const REASONS: Array[String] = ["injury", "illness", "expulsion", "disqualification"]
const RECOVERY_SECONDS: float = 180.0

## Applies the removal to the match. Returns what happened, merged into the command's
## event: {"outcome": "substitution" | "exceptional_substitution" | "recovery" |
## "incomplete_set" | "incomplete_match" | "bench", "player_in": key, ...}.
static func apply(sim: MatchSimulation, slot: String, athlete: AthleteData, reason: String) -> Dictionary:
	var match_data := sim.match_data_for_slot(slot)
	var ledger: TeamSetLedger = sim.command_queue.ledger(slot)
	var key := MatchStatsRecorder.athlete_key(athlete)
	var result := {}

	if athlete == match_data.libero_replaced:
		# The libero can only be replaced by this player; bring them back first.
		var back := LiberoReplacement.withdraw(match_data, sim.rally_number + 1)
		if not back.is_empty():
			result["libero_off"] = back["libero"]

	if match_data.is_libero(athlete):
		if athlete == match_data.libero_on_court:
			LiberoReplacement.withdraw(match_data, sim.rally_number + 1)
		_mark_out(match_data, key, reason)
		result["outcome"] = "libero_removed"
		result["new_libero"] = _redesignate_libero(match_data, athlete)
		return result

	if not match_data.court_players.has(athlete):
		_mark_out(match_data, key, reason)
		result["outcome"] = "bench"
		return result

	var legal := _legal_replacement(match_data, ledger, athlete)
	if legal != null:
		ledger.record_substitution(athlete, legal)
		match_data.substitute(athlete, legal)
		_mark_out(match_data, key, reason)
		result["outcome"] = "substitution"
		result["player_in"] = MatchStatsRecorder.athlete_key(legal)
		return result

	var exceptional := _exceptional_replacement(match_data, athlete)
	if exceptional != null:
		ledger.record_exceptional(athlete, exceptional)
		match_data.substitute(athlete, exceptional)
		match_data.out_for_match[key] = "exceptionally replaced (%s)" % reason
		result["outcome"] = "exceptional_substitution"
		result["player_in"] = MatchStatsRecorder.athlete_key(exceptional)
		return result

	# A3b: an injury that keeps him out for days (MatchInjuries) doesn't pass in three minutes.
	if reason in ["injury", "illness"] and not match_data.recovery_used.has(key) and not sim.injured_beyond_recovery.has(key):
		match_data.recovery_used[key] = true
		sim.condition_tracker.rest_everyone(RECOVERY_SECONDS)
		result["outcome"] = "recovery"
		return result

	_mark_out(match_data, key, reason)
	var for_match := match_data.eligible_players(false).size() < 6
	result["outcome"] = "incomplete_match" if for_match else "incomplete_set"
	sim.declare_incomplete(slot, for_match)
	return result

## A bench player who may legally replace `outgoing` now, the best fit for their role.
static func _legal_replacement(match_data: TeamMatchData, ledger: TeamSetLedger, outgoing: AthleteData) -> AthleteData:
	if ledger == null:
		return null
	var role := RoleResolver.role_of(match_data, outgoing)
	var best: AthleteData = null
	var best_fit := -INF
	for candidate in _candidates(match_data):
		if not ledger.validate_substitution(match_data.court_players, match_data.bench_players,
				match_data.liberos, outgoing, candidate).is_empty():
			continue
		var fit := RoleFit.fit(candidate, role)
		if fit > best_fit:
			best = candidate
			best_fit = fit
	return best

## Any player not on court who may still play, apart from the liberos and the player the
## libero has replaced, the best fit for the role (15.7).
static func _exceptional_replacement(match_data: TeamMatchData, outgoing: AthleteData) -> AthleteData:
	var role := RoleResolver.role_of(match_data, outgoing)
	var best: AthleteData = null
	var best_fit := -INF
	for candidate in _candidates(match_data):
		var fit := RoleFit.fit(candidate, role)
		if fit > best_fit:
			best = candidate
			best_fit = fit
	return best

static func _candidates(match_data: TeamMatchData) -> Array[AthleteData]:
	var found: Array[AthleteData] = []
	for athlete in match_data.bench_players:
		if match_data.is_libero(athlete) or athlete == match_data.libero_replaced:
			continue
		if not match_data.is_available(athlete):
			continue
		found.append(athlete)
	return found

## The other designated libero takes over, or a player not on court is re-designated as
## libero for the rest of the match (19.4). Returns the new acting libero's key, or "".
static func _redesignate_libero(match_data: TeamMatchData, removed: AthleteData) -> String:
	for other in match_data.liberos:
		if other != removed and match_data.is_available(other):
			match_data.acting_libero = other
			return MatchStatsRecorder.athlete_key(other)
	var best: AthleteData = null
	var best_fit := -INF
	for candidate in _candidates(match_data):
		var fit := RoleFit.fit(candidate, match_data.libero_role)
		if fit > best_fit:
			best = candidate
			best_fit = fit
	match_data.acting_libero = best
	if best == null:
		return ""
	match_data.liberos.append(best)
	return MatchStatsRecorder.athlete_key(best)

## An expelled player misses the rest of the set; anyone else removed (disqualified,
## or injured or ill and unable to go on) misses the rest of the match.
static func _mark_out(match_data: TeamMatchData, key: String, reason: String) -> void:
	if reason == "expulsion":
		match_data.out_for_set[key] = reason
	else:
		match_data.out_for_match[key] = reason
