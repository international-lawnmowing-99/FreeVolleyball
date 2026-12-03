extends SceneTree

## M12: how far each toucher is from the ball at their touch, as the timeline records it
## (R2b's measure). Prints the median and 90th percentile per touch type over seeded
## matches, so each movement change can be judged by numbers.
##
##   godot --headless -s res://_newhierarchy/tools/replay/touch_gaps.gd -- --matches=2 --seed=7

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _initialize() -> void:
	var matches := 2
	var seed_value := 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var gaps := {}
	for i in range(matches):
		var sim := _sim(seed_value + i)
		while not sim.match_over:
			sim.play_point()
		for type in gaps_by_type(sim.timeline):
			if not gaps.has(type):
				gaps[type] = []
			gaps[type].append_array(gaps_by_type(sim.timeline)[type])
	print("touch      n     median   90th pct (metres from toucher to ball at contact)")
	for type in ["serve", "receive", "set", "spike", "block", "dig"]:
		var list: Array = gaps.get(type, [])
		if list.is_empty():
			continue
		list.sort()
		print("%-8s %5d   %6.2f   %6.2f" % [type, list.size(), list[list.size() / 2], list[int(list.size() * 0.9)]])
	quit(0)

## Touch type -> [horizontal distance from the toucher to where the ball was touched].
static func gaps_by_type(timeline: MatchTimeline) -> Dictionary:
	var gaps := {}
	for event in timeline.events:
		if event.actor == "" or event.players.is_empty() or event.ball.is_empty():
			continue
		var contact: Vector3 = event.ball["origin"]
		for player in event.players:
			if str(player["athlete"]) != event.actor:
				continue
			var position: Vector3 = player["position"]
			var gap := Vector2(position.x - contact.x, position.z - contact.z).length()
			if not gaps.has(event.type):
				gaps[event.type] = []
			gaps[event.type].append(gap)
	return gaps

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
