class_name MatchCommand
extends RefCounted

## A manager's instruction to the match, applied at the next legal decision point
## (before the next rally) by MatchCommandQueue (M7). Human managers submit them
## through MatchSimulation.submit_command(); AI teams get them from
## PointBreakStage and SetReviewStage.
##
## Players are named by athlete key (MatchStatsRecorder.athlete_key), not by
## object, so a command can come from a UI, a script or a save.

enum Type {
	## One or more player swaps in one go. Two pairs make a double substitution.
	SUBSTITUTION,
	TIMEOUT,
	## Changes one whitelisted TeamStrategy setting for the rest of the match.
	TACTIC_CHANGE,
	## Swaps the acting libero for the team's other designated libero. Not a
	## substitution, so it doesn't count against the limit. M6 fills the liberos.
	LIBERO_CHANGE,
	## The six (in position order 1..6) for the next set. Only legal at a set break.
	SET_LINEUP,
	## A player forced off (M7d): `players_out[0]` with a `removal` reason ("injury",
	## "illness", "expulsion", "disqualification"). Stands in for A3b's injuries and P6's
	## sanctions; the team follows the rules' chain (ForcedRemoval).
	FORCED_REMOVAL,
}

## TeamStrategy settings a TACTIC_CHANGE may set, with their allowed range. They
## change the match's own strategy copy (TeamMatchData.strategy), so in-match
## changes never reach the club's saved tactics.
const TACTIC_RANGES := {
	"block_commit_tendency": Vector2(0.3, 1.7),
	"dog_shot_rate": Vector2(0.0, 1.0),
	"setter_chase": Vector2(0.0, 1.0),
	"set_distribution_preference": Vector2(0.0, 1.0),
	"prefer_front_court_sets": Vector2(0.2, 2.5),
	"prefer_back_court_sets": Vector2(0.2, 2.5),
	"prefer_middle_sets": Vector2(0.2, 2.5),
	"prefer_outside_sets": Vector2(0.2, 2.5),
}

## G4.1: the serve and receive editors' settings, as "<group>:<name>" keys. A serve group's
## weights steer which target, serve type and aggression the servers pick (TeamServeStrategy);
## a receive priority (0 none, 1 secondary, 2 primary: PlayerRoleDefinition.ReceivePriority)
## overrides what a player's role asks of them in serve receive, named by athlete key.
const SERVE_WEIGHT_GROUPS := {
	"serve_target": TeamServeStrategy.DEFAULT_SERVE_TARGET_WEIGHTS,
	"serve_type": TeamServeStrategy.DEFAULT_SERVE_TYPE_WEIGHTS,
	"serve_aggression": TeamServeStrategy.DEFAULT_SERVE_AGGRESSION_WEIGHTS,
}
const SERVE_WEIGHT_RANGE := Vector2(0.0, 3.0)
const RECEIVE_PRIORITY := "receive_priority"

## The allowed range of a tactic key (TACTIC_RANGES, a serve weight or a receive priority),
## or null when the key can't change during a match. A receive priority's athlete is checked
## by the queue, which knows the team.
static func tactic_range(key: String) -> Variant:
	if TACTIC_RANGES.has(key):
		return TACTIC_RANGES[key]
	var parts := key.split(":")
	if parts.size() != 2:
		return null
	if SERVE_WEIGHT_GROUPS.has(parts[0]) and (SERVE_WEIGHT_GROUPS[parts[0]] as Dictionary).has(parts[1]):
		return SERVE_WEIGHT_RANGE
	if parts[0] == RECEIVE_PRIORITY and parts[1] != "":
		return Vector2(PlayerRoleDefinition.ReceivePriority.NONE, PlayerRoleDefinition.ReceivePriority.PRIMARY)
	return null

## Slot value meaning "the incoming player takes the outgoing player's slot" (their role
## in the team's system).
const KEEP_OUTGOING_SLOT := -1

var type: Type = Type.TIMEOUT
## "a" or "b".
var team_slot: String = ""
## SUBSTITUTION: paired by index, out[i] leaves and in[i] takes their place.
var players_out: Array[String] = []
var players_in: Array[String] = []
## SUBSTITUTION: the system slot (0–5) whose role each incoming player plays, or
## KEEP_OUTGOING_SLOT. A setter/opposite double sub swaps the slots over.
var slots_in: Array[int] = []
## TACTIC_CHANGE.
var tactic_key: String = ""
var tactic_value: float = 0.0
## SET_LINEUP: six athlete keys, position 1 first. LIBERO_CHANGE: the new libero.
var lineup: Array[String] = []
var libero: String = ""
## FORCED_REMOVAL: why the player must leave (ForcedRemoval.REASONS).
var removal: String = ""
## Free text for logs and the replay ("planned double sub", "run of 3").
var reason: String = ""

static func timeout(slot: String, why: String = "") -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.TIMEOUT
	command.team_slot = slot
	command.reason = why
	return command

static func substitution(slot: String, out_key: String, in_key: String,
		slot_in: int = KEEP_OUTGOING_SLOT, why: String = "") -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.SUBSTITUTION
	command.team_slot = slot
	command.add_pair(out_key, in_key, slot_in)
	command.reason = why
	return command

## Several swaps applied together; each must be legal after the ones before it.
static func multi_substitution(slot: String, why: String = "") -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.SUBSTITUTION
	command.team_slot = slot
	command.reason = why
	return command

static func tactic_change(slot: String, key: String, value: float, why: String = "") -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.TACTIC_CHANGE
	command.team_slot = slot
	command.tactic_key = key
	command.tactic_value = value
	command.reason = why
	return command

static func libero_change(slot: String, new_libero_key: String) -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.LIBERO_CHANGE
	command.team_slot = slot
	command.libero = new_libero_key
	return command

static func set_lineup(slot: String, six_keys: Array[String], why: String = "") -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.SET_LINEUP
	command.team_slot = slot
	command.lineup = six_keys.duplicate()
	command.reason = why
	return command

static func forced_removal(slot: String, athlete_key: String, why: String) -> MatchCommand:
	var command := MatchCommand.new()
	command.type = Type.FORCED_REMOVAL
	command.team_slot = slot
	command.players_out.append(athlete_key)
	command.removal = why
	return command

func add_pair(out_key: String, in_key: String, slot_in: int = KEEP_OUTGOING_SLOT) -> MatchCommand:
	players_out.append(out_key)
	players_in.append(in_key)
	slots_in.append(slot_in)
	return self

## The command to_dict() describes, or null if the data isn't a command.
static func from_dict(data: Dictionary) -> MatchCommand:
	var type_key := str(data.get("type", "")).to_upper()
	if not Type.has(type_key):
		return null
	var command := MatchCommand.new()
	command.type = Type[type_key]
	command.team_slot = str(data.get("team", ""))
	command.reason = str(data.get("reason", ""))
	for key in data.get("players_out", []):
		command.players_out.append(str(key))
	for key in data.get("players_in", []):
		command.players_in.append(str(key))
	for slot_value in data.get("slots_in", []):
		command.slots_in.append(int(slot_value))
	if command.type == Type.SUBSTITUTION and command.slots_in.size() < command.players_in.size():
		# Events from before N0 had no slots: every pair kept the outgoing slot.
		command.slots_in.resize(command.players_in.size())
		command.slots_in.fill(KEEP_OUTGOING_SLOT)
	command.tactic_key = str(data.get("tactic_key", ""))
	command.tactic_value = float(data.get("tactic_value", 0.0))
	for key in data.get("lineup", []):
		command.lineup.append(str(key))
	command.libero = str(data.get("libero", ""))
	command.removal = str(data.get("removal", ""))
	return command

func type_name() -> String:
	return str(Type.keys()[type]).to_lower()

## Plain-data form for the match event list, replays, saves and the command journal
## (N0). from_dict() rebuilds the same command.
func to_dict() -> Dictionary:
	var data := {"type": type_name(), "team": team_slot}
	match type:
		Type.SUBSTITUTION:
			data["players_out"] = players_out.duplicate()
			data["players_in"] = players_in.duplicate()
			data["slots_in"] = slots_in.duplicate()
		Type.TACTIC_CHANGE:
			data["tactic_key"] = tactic_key
			data["tactic_value"] = tactic_value
		Type.LIBERO_CHANGE:
			data["libero"] = libero
		Type.SET_LINEUP:
			data["lineup"] = lineup.duplicate()
		Type.FORCED_REMOVAL:
			data["players_out"] = players_out.duplicate()
			data["removal"] = removal
	if not reason.is_empty():
		data["reason"] = reason
	return data
