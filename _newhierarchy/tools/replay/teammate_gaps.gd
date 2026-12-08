extends SceneTree

## R2b.1: whether two team-mates stand on the same spot. Plays seeded matches, samples the
## replay every --step seconds through MatchPlaybackController.state_at() (what the 2D
## player draws), and reports, per touch type of the event on show, how often two players of
## one team are closer than --near metres, with the worst moments.
##
##   godot --headless -s res://_newhierarchy/tools/replay/teammate_gaps.gd -- --matches=2 --seed=7
##   godot --headless -s res://_newhierarchy/tools/replay/teammate_gaps.gd -- --seed=7 --near=0.3 --worst=10

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _initialize() -> void:
	var matches := 1
	var seed_value := 7
	var near := 0.5
	var step := 0.1
	var worst_count := 8
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--near="):
			near = float(arg.trim_prefix("--near="))
		elif arg.begins_with("--step="):
			step = float(arg.trim_prefix("--step="))
		elif arg.begins_with("--worst="):
			worst_count = int(arg.trim_prefix("--worst="))
	var samples := {}
	var close := {}
	var worst: Array = []
	for m in range(matches):
		var sim := _sim(seed_value + m)
		sim.play_match()
		var controller := MatchPlaybackController.new(sim.timeline)
		var t := 0.0
		var end := controller.end_time()
		while t <= end:
			var state := controller.state_at(t)
			var event: TimelineEvent = state["event"]
			if event != null and event.rally > 0 and event.type != "point":
				var kind: String = event.type
				samples[kind] = int(samples.get(kind, 0)) + 1
				var gap := closest_pair(state["players"])
				if float(gap["distance"]) < near:
					close[kind] = int(close.get(kind, 0)) + 1
					worst.append({"seed": seed_value + m, "rally": event.rally, "time": t, "after": kind,
						"distance": gap["distance"], "names": gap["names"]})
			t += step
	print("samples every %.2f s; team-mates closer than %.2f m:" % [step, near])
	var kinds: Array = samples.keys()
	kinds.sort()
	var total_close := 0
	var total := 0
	for kind in kinds:
		total += int(samples[kind])
		total_close += int(close.get(kind, 0))
		print("  after %-18s %6d samples  %5d close (%.1f %%)" % [kind, samples[kind], int(close.get(kind, 0)),
			100.0 * int(close.get(kind, 0)) / float(samples[kind])])
	print("  all                      %6d samples  %5d close (%.1f %%)" % [total, total_close, 100.0 * total_close / maxf(total, 1.0)])
	worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	for entry in worst.slice(0, worst_count):
		print("  seed %d rally %d at %.1f s (after %s): %s %.2f m apart" % [entry["seed"], entry["rally"], entry["time"],
			entry["after"], " and ".join(entry["names"]), entry["distance"]])
	quit(0)

## The two closest players of one team in a state_at() players dictionary:
## {"distance" (horizontal, metres), "names"}.
static func closest_pair(players: Dictionary) -> Dictionary:
	var best := {"distance": INF, "names": []}
	var keys: Array = players.keys()
	for i in range(keys.size()):
		var a: Dictionary = players[keys[i]]
		for j in range(i + 1, keys.size()):
			var b: Dictionary = players[keys[j]]
			if a["team"] != b["team"]:
				continue
			var pa: Vector3 = a["position"]
			var pb: Vector3 = b["position"]
			var distance := Vector2(pa.x - pb.x, pa.z - pb.z).length()
			if distance < float(best["distance"]):
				best = {"distance": distance, "names": [a["name"], b["name"]]}
	return best

static func _sim(seed_value: int) -> MatchSimulation:
	var a := TeamData.new()
	a.team_name = "Alpha"
	var b := TeamData.new()
	b.team_name = "Bravo"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	a.populate_squad(rng, NAMES, NAMES)
	b.populate_squad(rng, NAMES, NAMES)
	return MatchSimulation.new(a, b, seed_value)
