class_name LoadTrackingStage
extends RefCounted

## Per-touch load (M8): reads a finished rally's event log and returns the load
## each athlete took, in max-effort jump equivalents (see JumpDecayModel).
##
## It only reads committed rallies, never a rally being resolved, so a rally
## re-simulated after a timeout (M7c) is counted once.

## Jump equivalents per contact. Spikes, blocks and jump serves are full
## max-effort jumps; a set is often a jump set; digs and receptions cost a
## little for the movement and dives around them.
const LOAD_BY_ACTION := {
	"spike": 1.0,
	"block": 1.0,
	"set": 0.5,
	"dig": 0.2,
	"receive": 0.2,
}
const JUMP_SERVE_LOAD := 1.0
const OTHER_SERVE_LOAD := 0.1

var event_log: SimulationEventLog

func _init(_log: SimulationEventLog = null) -> void:
	event_log = _log

## Athlete key (MatchStatsRecorder.athlete_key) -> load taken in this rally.
## Every blocker in a multi-player block jumps, not just the one credited.
static func rally_load(state: RallyState) -> Dictionary:
	var loads: Dictionary = {}
	for outcome in state.event_log.events:
		var action := str(outcome.metadata.get("action", ""))
		if action == "serve":
			var is_jump := str(outcome.metadata.get("serve_type", "")) == "jump"
			_add(loads, MatchStatsRecorder.athlete_key(outcome.actor), JUMP_SERVE_LOAD if is_jump else OTHER_SERVE_LOAD)
		elif action == "block" and outcome.metadata.has("blocker_ids"):
			for blocker_id in outcome.metadata["blocker_ids"]:
				_add(loads, str(blocker_id), LOAD_BY_ACTION["block"])
		elif LOAD_BY_ACTION.has(action):
			_add(loads, MatchStatsRecorder.athlete_key(outcome.actor), LOAD_BY_ACTION[action])
	loads.erase("")
	return loads

static func _add(loads: Dictionary, key: String, amount: float) -> void:
	loads[key] = float(loads.get(key, 0.0)) + amount

## Kept for SimulationDirector's world-level flow; the match uses rally_load().
func apply_rally_load(player: AthleteStats, _ctx: RallyState) -> void:
	if event_log != null:
		event_log.log("load", "Applying movement and action load for rally event.", player.team, player)
