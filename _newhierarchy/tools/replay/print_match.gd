extends SceneTree

## Prints a seeded match as a text timeline (R1b): the quickest way to see what the sim
## did, rally by rally and touch by touch.
##
##   godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7
##   godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7 --rallies=20 --no-players
##
## With --log it prints the match log instead (R2c): every intention, read, rule check, roll, ball
## flight and movement, as the panel beside the 2D court shows them with every step open.
##
##   godot --headless -s res://_newhierarchy/tools/replay/print_match.gd -- --seed=7 --rallies=2 --log

const NAMES: Array[String] = ["Ana", "Bea", "Cleo", "Dani", "Eva", "Fran", "Gia", "Hana"]

func _initialize() -> void:
	var seed_value := 7
	var rallies := 0
	var full_log := false
	var printer := TimelineTextPrinter.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--rallies="):
			rallies = int(arg.trim_prefix("--rallies="))
		elif arg == "--log":
			full_log = true
		elif arg == "--no-players":
			printer.show_players = false
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var team_a := TeamData.new()
	team_a.team_name = "Alpha"
	team_a.populate_squad(rng, NAMES, NAMES)
	var team_b := TeamData.new()
	team_b.team_name = "Bravo"
	team_b.populate_squad(rng, NAMES, NAMES)
	var sim := MatchSimulation.new(team_a, team_b, seed_value + 1)
	while not sim.match_over and (rallies <= 0 or sim.rally_number < rallies):
		sim.play_point()
	if full_log:
		_print_log(MatchLog.new(sim.timeline))
	else:
		print(printer.print_text(sim.timeline))
	quit(0)

func _print_log(match_log: MatchLog) -> void:
	for group in match_log.groups():
		print("\n" + match_log.group_title(group, int(group["last"])))
		for index in range(int(group["first"]), int(group["last"]) + 1):
			for message in match_log.messages_for(index):
				print("  %s | %s | %s | %s | %s" % [str(message["phase"]).to_upper(), message["type"],
					match_log.team_name(message["team"]) if message["team"] != "" else "-",
					match_log.name_of(message["actor"]) if message["actor"] != "" else "-", message["text"]])
				for row in message["rows"]:
					print("      " + str(row["text"]))
