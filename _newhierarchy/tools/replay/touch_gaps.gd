extends SceneTree

## M12: how far each toucher is from the ball at their touch, as the timeline records it
## (R2b's measure), and how fast they had to move to get there from where they stood at the
## touch before (the honest measure once change 1 puts every toucher at their contact).
## Prints the median and 90th percentile per touch type over seeded matches, so each
## movement change can be judged by numbers.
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
	var speeds := {}
	for i in range(matches):
		var sim := _sim(seed_value + i)
		while not sim.match_over:
			sim.play_point()
		_merge(gaps, gaps_by_type(sim.timeline))
		_merge(speeds, speeds_by_type(sim.timeline))
	print("touch      n   gap: median  90th   speed needed (m/s): median  90th  over 7")
	for type in ["serve", "receive", "set", "spike", "block", "dig"]:
		var list: Array = gaps.get(type, [])
		if list.is_empty():
			continue
		list.sort()
		var needed: Array = speeds.get(type, [])
		needed.sort()
		var over := needed.filter(func(v: float) -> bool: return v > 7.0).size()
		print("%-8s %5d       %6.2f %6.2f                %6.2f %6.2f  %4.0f%%" % [type, list.size(), list[list.size() / 2],
			list[int(list.size() * 0.9)], needed[needed.size() / 2] if not needed.is_empty() else 0.0,
			needed[int(needed.size() * 0.9)] if not needed.is_empty() else 0.0,
			100.0 * over / maxf(needed.size(), 1.0)])
	quit(0)

static func _merge(into: Dictionary, more: Dictionary) -> void:
	for type in more:
		if not into.has(type):
			into[type] = []
		into[type].append_array(more[type])

## Touch type -> [horizontal speed the toucher needed, in m/s, from where they stood at the
## rally's touch before to this touch's contact].
static func speeds_by_type(timeline: MatchTimeline) -> Dictionary:
	var speeds := {}
	var previous: TimelineEvent = null
	for event in timeline.events:
		if event.players.is_empty() or event.ball.is_empty():
			continue
		# Blockers reach with their arms from where they jump; the gap shows them.
		if previous != null and previous.rally == event.rally and event.actor != "" and event.time > previous.time \
				and event.type != "block":
			var before: Vector3 = Vector3.INF
			for player in previous.players:
				if str(player["athlete"]) == event.actor:
					before = player["position"]
			var contact: Vector3 = event.ball["origin"]
			if before != Vector3.INF:
				var distance := Vector2(before.x - contact.x, before.z - contact.z).length()
				if not speeds.has(event.type):
					speeds[event.type] = []
				speeds[event.type].append(distance / (event.time - previous.time))
		previous = event
	return speeds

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
