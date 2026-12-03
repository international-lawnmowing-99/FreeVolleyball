extends SceneTree

## M10b: what happens to the first contact after an attack: by what the block did and what
## the dig became.
##
##   godot --headless -s res://_newhierarchy/tools/replay/dig_profile.gd -- --matches=2 --seed=7

const TouchGaps = preload("res://_newhierarchy/tools/replay/touch_gaps.gd")

func _initialize() -> void:
	var matches := 2
	var seed_value := 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var results := {}
	var count := 0
	for i in range(matches):
		var sim := TouchGaps._sim(seed_value + i)
		while not sim.match_over:
			sim.play_point()
		var previous: TimelineEvent = null
		for event in sim.timeline.events:
			if event.type == "dig" and previous != null and previous.rally == event.rally \
					and (previous.type == "spike" or previous.type == "block"):
				var key := "%s after %s %s" % [event.cause, previous.type, previous.cause]
				results[key] = int(results.get(key, 0)) + 1
				count += 1
			previous = event
	print("digs after an attack or block: %d" % count)
	var keys := results.keys()
	keys.sort()
	for key in keys:
		print("  %-40s %5d  %5.1f%%" % [key, results[key], 100.0 * results[key] / maxf(count, 1)])
	quit(0)
