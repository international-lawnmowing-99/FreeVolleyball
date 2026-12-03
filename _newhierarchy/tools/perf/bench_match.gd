extends SceneTree

## Times seeded full matches, in detail and in background mode, for checking that a
## performance change helps (P2). Run it before and after, and check the fingerprint probe
## (tests/framework/fingerprint_probe.gd) is unchanged when the change shouldn't alter play.
##
##   godot --headless -s res://_newhierarchy/tools/perf/bench_match.gd
##   godot --headless -s res://_newhierarchy/tools/perf/bench_match.gd -- --seeds=3,5,9

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran"]

func _initialize() -> void:
	var seeds: Array[int] = [3, 5]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds.assign(Array(arg.trim_prefix("--seeds=").split(",")).map(func(s: String) -> int: return int(s)))
	for detail in [true, false]:
		var rallies := 0
		var started := Time.get_ticks_usec()
		for seed_value in seeds:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var a := TeamData.new()
			a.team_name = "A"
			a.populate_squad(rng, NAMES, NAMES)
			var b := TeamData.new()
			b.team_name = "B"
			b.populate_squad(rng, NAMES, NAMES)
			var sim := MatchSimulation.new(a, b, seed_value + 1)
			sim.record_detail = detail
			while not sim.match_over:
				sim.play_point()
			rallies += sim.rally_number
		var seconds := (Time.get_ticks_usec() - started) / 1e6
		print("%s: %d matches, %d rallies in %.2f s (%.1f ms a rally)" % [
			"detail" if detail else "background", seeds.size(), rallies, seconds, seconds * 1000.0 / rallies])
	quit(0)
