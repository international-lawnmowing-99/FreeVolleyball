extends SceneTree

## Whether the players a viewer sees move like people (M15): samples the playback picture
## (MatchPlaybackController.state_at) at 60 Hz through seeded matches and counts, for each kind
## of fault, what a body can't do. It reads only the timeline, so it checks the planner, the
## recorder and the playback together:
## - teleport: a step faster than TOP_SPEED allows;
## - rejump: off the ground again within REJUMP_GAP of landing;
## - flat_spike / flat_block: a spike above standing reach, or a block touch, with the feet on
##   the floor;
## - far_touch: a toucher further from the ball than a lunge reaches.
##
##   godot --headless -s res://_newhierarchy/tools/replay/movement_audit.gd -- --matches=2 --seed=7
##   (--rallies=N stops each match early; --examples=N prints that many of each fault)

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]
const STEP: float = 1.0 / 60.0
## Faster than any player's top speed (about 7 m/s), with room for the sampling.
const TOP_SPEED: float = 8.5
const REJUMP_GAP: float = 0.15
const OFF_FLOOR: float = 0.05
## A lunge, and the arm's length from where the body is drawn.
const TOUCH_REACH: float = MovementModel.LUNGE_REACH + 0.1

func _initialize() -> void:
	var matches := 2
	var seed_value := 7
	var rallies := 100000
	var examples := 5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--rallies="):
			rallies = int(arg.trim_prefix("--rallies="))
		elif arg.begins_with("--examples="):
			examples = int(arg.trim_prefix("--examples="))
	var found: Array = []
	var played := 0
	for i in range(matches):
		var sim := make_sim(seed_value + i)
		while not sim.match_over and sim.rally_number < rallies:
			sim.play_point()
		played += sim.rally_number
		found.append_array(audit(sim.timeline))
	print("%d rallies" % played)
	var by_kind := {}
	for fault in found:
		if not by_kind.has(fault["kind"]):
			by_kind[fault["kind"]] = []
		by_kind[fault["kind"]].append(fault)
	for kind in ["teleport", "rejump", "flat_spike", "flat_block", "far_touch"]:
		var list: Array = by_kind.get(kind, [])
		print("%-11s %5d  (%.2f a rally)" % [kind, list.size(), float(list.size()) / maxf(played, 1.0)])
		var why := {}
		for fault in list:
			why[fault["why"]] = int(why.get(fault["why"], 0)) + 1
		var keys := why.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return int(why[a]) > int(why[b]))
		for key in keys.slice(0, 8):
			print("    %5d  %s" % [why[key], key])
		for fault in list.slice(0, examples):
			print("      rally %d at %.2f s: %s, %s" % [fault["rally"], fault["time"], fault["name"], fault["text"]])
	quit(0)

## Every movement fault in `timeline`: {"kind", "rally", "time", "athlete", "name", "why", "text"}.
static func audit(timeline: MatchTimeline) -> Array:
	var found: Array = []
	var controller := MatchPlaybackController.new(timeline)
	var events := timeline.events
	for i in range(events.size()):
		if events[i].type != "rally_start":
			continue
		var last := i
		while last + 1 < events.size() and events[last + 1].rally == events[i].rally and events[last].type != "point":
			last += 1
		_audit_rally(controller, i, last, found)
	return found

static func _audit_rally(controller: MatchPlaybackController, first: int, last: int, found: Array) -> void:
	var events := controller.timeline.events
	var from: float = controller.lead_in_start(first) if controller.has_method("lead_in_start") else events[first].time
	var to: float = controller.tail_end(last) if controller.has_method("tail_end") else events[last].time
	var before := {}
	var landed := {}
	var t := from
	while t <= to + 0.0001:
		var state := controller.state_at(t)
		var label := _label(state)
		for key in state["players"]:
			var player: Dictionary = state["players"][key]
			var at: Vector3 = player["position"]
			if before.has(key):
				var was: Vector3 = before[key]
				var step := Vector2(at.x - was.x, at.z - was.z).length()
				if step > TOP_SPEED * STEP + 0.02:
					found.append(_fault("teleport", events[first].rally, t, key, player, "%s, %s" % [label, player["action"]],
						"%.2f m in a frame" % step))
				if was.y > OFF_FLOOR and at.y <= OFF_FLOOR:
					landed[key] = t
				elif was.y <= OFF_FLOOR and at.y > OFF_FLOOR and landed.has(key) and t - float(landed[key]) < REJUMP_GAP:
					found.append(_fault("rejump", events[first].rally, t, key, player, "%s, %s" % [label, player["action"]],
						"up again %.2f s after landing" % (t - float(landed[key]))))
			before[key] = at
		t += STEP
	for i in range(first, last + 1):
		var event: TimelineEvent = events[i]
		if event.actor == "" or event.ball.is_empty() or event.type in ["landing", "fault", "net_cord"]:
			continue
		var player: Dictionary = controller.state_at(event.time)["players"].get(event.actor, {})
		if player.is_empty():
			continue
		var at: Vector3 = player["position"]
		var ball: Vector3 = event.ball["origin"]
		var gap := Vector2(at.x - ball.x, at.z - ball.z).length()
		if event.type != "block" and gap > TOUCH_REACH:
			found.append(_fault("far_touch", event.rally, event.time, event.actor, player, event.type, "%.2f m from the ball" % gap))
		# Nobody reaches 2.75 m with the feet on the floor and hits it.
		if event.type == "spike" and ball.y > 2.75 and at.y <= OFF_FLOOR:
			found.append(_fault("flat_spike", event.rally, event.time, event.actor, player, str(event.cause), "hit at %.2f m, feet at %.2f m" % [ball.y, at.y]))
		if event.type == "block" and event.cause != AttemptResults.BLOCK_NO_TOUCH and ball.y > 2.75 and at.y <= OFF_FLOOR:
			found.append(_fault("flat_block", event.rally, event.time, event.actor, player, str(event.cause), "touched at %.2f m, feet at %.2f m" % [ball.y, at.y]))

static func _label(state: Dictionary) -> String:
	var event: TimelineEvent = state["event"]
	return "during %s" % event.type if event != null else "before"

static func _fault(kind: String, rally: int, time: float, key: String, player: Dictionary, why: String, text: String) -> Dictionary:
	return {"kind": kind, "rally": rally, "time": time, "athlete": key, "name": str(player.get("name", key)), "why": why, "text": text}

static func make_sim(seed_value: int, rules: RulesProfile = null) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value, null, rules)
