extends SceneTree

## How bad sets end up (M3, decision 40(e)): for seeded matches, every set's quality and,
## for imperfect ones, how the hitter adjusted and how late they were. Report only.
##   godot --headless -s res://_newhierarchy/tools/replay/bad_sets.gd -- --matches=4 --seed=7

func _initialize() -> void:
	var matches := 4
	var seed_value := 7
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--matches="):
			matches = int(arg.trim_prefix("--matches="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var counts := {}
	var late := [0, 0, 0, 0]  # in time, < 0.5 m, < 1.5 m, more
	var sets := 0
	var rescues := {}
	for i in range(matches):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value * 1000 + i
		var names: Array[String] = ["Ana", "Bea", "Cleo", "Dee"]
		var a := TeamData.new()
		a.populate_squad(rng, names, names)
		var b := TeamData.new()
		b.populate_squad(rng, names, names)
		var sim := MatchSimulation.new(a, b, seed_value + i)
		sim.record_detail = false
		sim.play_match()
		for event in sim.timeline.events:
			var d: Dictionary = event.details
			if str(event.type) == "set":
				sets += 1
				var key := "%s/%s" % [d.get("set_quality", "?"), d.get("contact_adjustment", "-")]
				counts[key] = int(counts.get(key, 0)) + 1
				if d.has("hitter_late_by"):
					var by := float(d["hitter_late_by"])
					late[0 if by <= 0.0 else (1 if by < 0.5 else (2 if by < 1.5 else 3))] += 1
			if d.has("bad_set_rescue"):
				rescues[str(d["bad_set_rescue"])] = int(rescues.get(str(d["bad_set_rescue"]), 0)) + 1
	print("sets: %d" % sets)
	for key in counts:
		print("  %s: %d (%.1f %%)" % [key, counts[key], 100.0 * counts[key] / sets])
	print("imperfect, hitter late by: none %d, <0.5 m %d, <1.5 m %d, more %d" % late)
	print("rescues: %s" % str(rescues))
	quit(0)
