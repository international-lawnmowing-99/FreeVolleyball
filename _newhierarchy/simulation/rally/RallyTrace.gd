class_name RallyTrace
extends RefCounted

## What the sim was thinking (R2c): every choice, read, rule check and roll of a rally, kept
## as plain data on `RallyState.trace` for the match log beside the 2D court. It only writes
## down what the engine has already worked out: it rolls nothing and decides nothing, so a
## traced rally plays exactly like an untraced one.
##
## Callers guard with `if ctx.tracing:` (off for background matches, P2), so a match nobody
## watches builds none of this. A function that has its own rolls to report takes a `rows`
## argument from `RallyState.trace_rows()`: an Array to append lines to, or null.
##
## A note is {"type", "phase", "team" (slot), "actor" (athlete key), "text", "rows", "touch"
## (index of the touch it belongs to, -1 for before the rally), "after" (whether it came after
## that touch's contact)}. A row is a String, or {"text", "team", "actor"} when it is about one
## player, so that the log can filter on them.

## Note types. ROLL notes are the dice behind a touch: the log folds them into its execution.
const INTENTION := "intention"
const READ := "read"
const CHECK := "check"
const ROLL := "roll"
const MOVEMENT := "movement"
const CONDITION := "condition"
const CALL := "call"

const SERVE_TARGETS := {
	"target_weakest_receiver": "serve to the weakest passer", "target_libero": "serve to the libero",
	"target_strongest_receiver": "serve to the strongest passer", "target_middle_attacker": "serve to the middle attacker",
	"target_deep_middle": "serve deep middle", "target_short_zone": "serve short", "target_seam": "serve into the seam",
	"manager": "serve where the manager called",
}

static func note(ctx: RallyState, type: String, phase: String, team: TeamData, athlete: AthleteData, text: String, rows: Variant = null) -> void:
	_append(ctx, type, phase, team, athlete, text, rows, ctx.touch_count, ctx.event_log.events.size() > ctx.touch_count)

## A note about what follows a touch that is resolved but not in the rally's record yet.
static func note_after(ctx: RallyState, type: String, phase: String, team: TeamData, athlete: AthleteData, text: String, rows: Variant = null) -> void:
	_append(ctx, type, phase, team, athlete, text, rows, ctx.touch_count, true)

## A note from before the rally (the players' condition, the calls between rallies).
static func note_before_rally(ctx: RallyState, type: String, phase: String, team: TeamData, athlete: AthleteData, text: String, rows: Variant = null) -> void:
	_append(ctx, type, phase, team, athlete, text, rows, -1, false)

## One roll behind the touch being resolved. `short` is how it reads in the touch's own line;
## empty for a roll only worth seeing when that line is opened.
static func roll(ctx: RallyState, text: String, short: String = "") -> void:
	_append(ctx, ROLL, "", null, null, text, null, ctx.touch_count, false)
	ctx.trace.back()["short"] = short

static func _append(ctx: RallyState, type: String, phase: String, team: TeamData, athlete: AthleteData, text: String,
		rows: Variant, touch: int, after: bool) -> void:
	var match_data := ctx.match_data_for(team) if team != null else null
	ctx.trace.append({
		"type": type, "phase": phase, "team": match_data.team_slot if match_data != null else "",
		"actor": MatchStatsRecorder.athlete_key(athlete) if athlete != null else "",
		"text": text, "rows": rows if rows != null else [], "touch": touch, "after": after,
	})

# --- wording -----------------------------------------------------------------

static func name_of(athlete: AthleteData) -> String:
	return "%s %s" % [athlete.first_name, athlete.last_name] if athlete != null else "nobody"

static func at(point: Vector3) -> String:
	return "(%.1f, %.1f)" % [point.x, point.z]

static func percent(chance: float) -> String:
	return "%.1f %%" % (chance * 100.0)

static func plain(key: String) -> String:
	return key.replace("_", " ")

## A hit's execution error, for its own line.
static func error_short(elevation: float, azimuth: float, speed: float) -> String:
	return "rolled %+.1f° up/down, %+.1f° across, %+.0f %% speed" % [rad_to_deg(elevation), rad_to_deg(azimuth), speed * 100.0]

## "rolled 0.420 against a chance of 0.350: no": it happens when the roll is under the chance.
static func against(value: float, chance: float) -> String:
	return "rolled %.3f against a chance of %.3f: %s" % [value, chance, "yes" if value < chance else "no"]

static func player_row(ctx: RallyState, team: TeamData, athlete: AthleteData, text: String) -> Dictionary:
	var match_data := ctx.match_data_for(team)
	return {"text": text, "team": match_data.team_slot if match_data != null else "",
		"actor": MatchStatsRecorder.athlete_key(athlete) if athlete != null else ""}

## A weighted draw as one line: each option's share, and the roll. `draw` is what
## TeamServeStrategy.weighted_choice filled in.
static func draw_row(label: String, draw: Dictionary, chosen: String) -> String:
	var total := float(draw.get("total", 0.0))
	var weights: Dictionary = draw.get("weights", {})
	var parts := PackedStringArray()
	for key in weights:
		parts.append("%s %d%%" % [plain(str(key).trim_prefix("target_")), roundi(100.0 * maxf(float(weights[key]), 0.0) / total) if total > 0.0 else 0])
	return "%s: rolled %.2f of %.2f -> %s  [%s]" % [label, float(draw.get("roll", 0.0)), total,
		plain(chosen.trim_prefix("target_")), ", ".join(parts)]

# --- the rally's decisions ---------------------------------------------------

static func serve_plan(ctx: RallyState, plan: Dictionary) -> void:
	var text := str(SERVE_TARGETS.get(ctx.serve_target_strategy, plain(ctx.serve_target_strategy)))
	if ctx.serve_target_receiver_name != "":
		text += ", %s (reception %.0f)" % [ctx.serve_target_receiver_name, ctx.serve_target_reception]
	text += ", with a %s serve, %s" % [ctx.serve_type, {"safety": "playing safe", "aggressive": "going for it"}.get(ctx.serve_aggression, "moderate risk")]
	var rows: Array = []
	var draws: Dictionary = plan.get("draws", {})
	if draws.has("target"):
		rows.append(draw_row("target", draws["target"], str(draws["target"].get("choice", ""))))
	if draws.has("serve_type"):
		rows.append(draw_row("serve type", draws["serve_type"], str(draws["serve_type"].get("choice", ""))))
	if draws.has("aggression"):
		rows.append(draw_row("aggression", draws["aggression"], str(draws["aggression"].get("choice", ""))))
	rows.append("aims at %s; serve rating %.1f" % [at(ctx.serve_target), float(ctx.server.serve)])
	note(ctx, INTENTION, "serve", ctx.serving_team, ctx.server, text, rows)

## The setter's choice: every option weighed, and the one picked.
static func set_choice(ctx: RallyState, setter: AthleteData, rows: Array) -> void:
	var total := 0.0
	for option in ctx.set_options:
		total += maxf(float(option.get("attack_weight", 0.0)), 0.0)
	for option in ctx.set_options:
		rows.append(player_row(ctx, ctx.team_with_ball, option.get("attacker"),
			"%s %s: %s %s set, weight %.3f (%d%%), reads a %s chance to score (really %s), difficulty %.2f, %.2f s in the air, contact %s at %.2f m%s" % [
			">" if is_same(option, ctx.chosen_set_option) else "-", str(option.get("attacker_name", "")),
			str(option.get("attack_lane", "")), str(option.get("court_bucket", "")) + "-row", float(option.get("attack_weight", 0.0)),
			roundi(100.0 * float(option.get("attack_weight", 0.0)) / total) if total > 0.0 else 0,
			percent(float(option.get("setter_read_score_chance", 0.0))), percent(float(option.get("score_chance", 0.0))),
			float(option.get("set_difficulty", 0.0)), float(option.get("set_time", 0.0)),
			at(option.get("contact_position", Vector3.ZERO)), (option.get("contact_position", Vector3.ZERO) as Vector3).y,
			", still recovering from the pass" if bool(option.get("hitter_recovering", false)) else ""]))
	var text := "no hitter to set: a high ball to the left side"
	if not ctx.chosen_set_option.is_empty():
		text = "set %s on the %s, out of %d option%s" % [str(ctx.chosen_set_option.get("attacker_name", "")),
			str(ctx.chosen_set_option.get("attack_lane", "")), ctx.set_options.size(), "" if ctx.set_options.size() == 1 else "s"]
	note(ctx, INTENTION, "set", ctx.team_with_ball, setter, text, rows)

## The other side of it: how the block reads the threats and where each blocker goes.
static func block_plan(ctx: RallyState, option_threats: Array, blocking_read: float) -> void:
	var rows: Array = []
	for i in range(mini(option_threats.size(), ctx.set_options.size())):
		rows.append("threat %.3f from %s (%s)" % [float(option_threats[i]), str(ctx.set_options[i].get("attacker_name", "")),
			str(ctx.set_options[i].get("attack_lane", ""))])
	for blocker in ctx.defensive_positioning_plan.get("blockers", []):
		var committed: AthleteData = blocker.get("committed_to")
		rows.append(player_row(ctx, ctx.team_without_ball, blocker.get("athlete"), "%s blocks: from %s to %s, threat in their lanes %.3f%s" % [
			str(blocker.get("athlete_name", "")), at(blocker.get("base_position", Vector3.ZERO)),
			at(blocker.get("start_position", blocker.get("base_position", Vector3.ZERO))), float(blocker.get("threat", 0.0)),
			", commits to %s" % name_of(committed) if committed != null else ", reads the set"]))
	for defender in ctx.defensive_positioning_plan.get("backcourt", []):
		rows.append(player_row(ctx, ctx.team_without_ball, defender.get("athlete"), "%s defends around %s%s" % [
			str(defender.get("athlete_name", "")), at(defender.get("base_position", Vector3.ZERO)),
			", dropped off the net (nothing to block)" if bool(defender.get("dropped_off", false)) else ""]))
	rows.append("the blockers' mean game read is %.2f; this setter's lanes so far: %s" % [blocking_read,
		str(ctx.team_with_ball_match_data.set_lane_history) if ctx.team_with_ball_match_data != null else "{}"])
	var text := "%s is to take the block" % name_of(ctx.chosen_blocker) if ctx.chosen_blocker != null else "no blocker can get to this set"
	note(ctx, INTENTION, "block", ctx.team_without_ball, ctx.chosen_blocker, text, rows)

static func second_ball(ctx: RallyState, rows: Variant) -> void:
	var player: AthleteData = ctx.second_ball.get("player")
	var text := "nobody can play the second ball"
	if player != null:
		text = "%s the second ball%s" % ["play over" if bool(ctx.second_ball.get("free_ball", false)) else "set",
			" at a lunge (%d%%)" % roundi(100.0 * float(ctx.second_ball.get("lunge", 0.0))) if float(ctx.second_ball.get("lunge", 0.0)) > 0.0 else ""]
	note(ctx, INTENTION, "set", ctx.team_with_ball, player, text, rows)

## Where everyone was at the contact and where they are going now. `before` is each tracked
## player's position (tracking key -> Vector3) when the planner was asked to move them.
static func movement(ctx: RallyState, phase: String, teams: Array, before: Dictionary, start_time: float) -> void:
	for team in teams:
		var match_data := ctx.match_data_for(team)
		if match_data == null:
			continue
		var rows: Array = []
		for athlete in match_data.court_players:
			var state: Dictionary = ctx.tracking_by_athlete.get(athlete, {})
			if state.is_empty():
				continue
			rows.append(player_row(ctx, team, athlete, _movement_text(athlete, state, before.get(athlete, state["position"]), start_time, ctx.movement_time)))
		_append(ctx, MOVEMENT, phase, team, null, "%s move" % team.team_name, rows, ctx.touch_count - 1, true)

static func _movement_text(athlete: AthleteData, state: Dictionary, from: Vector3, start_time: float, end_time: float) -> String:
	var goal: Vector3 = state.get("goal_position", from)
	var reached: Vector3 = state.get("position", from)
	var distance := Vector2(goal.x - from.x, goal.z - from.z).length()
	var line := "P%d %s  %s" % [int(athlete.rotation_position), name_of(athlete), at(from)]
	if distance < 0.05:
		line += " holds"
	else:
		line += " -> %s  %.1f m" % [at(goal), distance]
		if str(state.get("plan_type", "")) == "ground":
			line += " %s" % str(state.get("footwork", ""))
	line += "  [%s: %s]" % [plain(str(state.get("movement_state", ""))), plain(str(state.get("movement_intent", "")))]
	if bool(state.get("is_airborne", false)):
		line += "  in the air"
	if distance >= 0.05:
		if bool(state.get("movement_complete", true)):
			line += "  there in %.2f s" % maxf(float(state.get("expected_arrival_time", start_time)) - start_time, 0.0)
		else:
			line += "  reaches %s in %.2f s, %.2f s short" % [at(reached), end_time - start_time, float(state.get("time_remaining", 0.0))]
	return line
