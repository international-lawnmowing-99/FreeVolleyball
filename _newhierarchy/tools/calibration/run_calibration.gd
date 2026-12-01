extends SceneTree

## Prints the M10 calibration report.
##
##   godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd
##   godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd -- --large
##   godot --headless -s res://_newhierarchy/tools/calibration/run_calibration.gd -- --matches=20 --gaps=0,10,20 --seed=1
##
## The default run (5 gaps x 6 matches) takes about 110 s; --large plays 60
## matches per gap. Exits 0 after printing the report, 2 on a bad argument.

func _initialize() -> void:
	var harness := CalibrationHarness.new()
	var error := harness.configure(OS.get_cmdline_user_args())
	if not error.is_empty():
		printerr(error)
		printerr("usage: -- [--large] [--matches=N] [--gaps=0,5,10] [--seed=N] [--timeout-effect=PP]")
		quit(2)
		return
	print("Playing %d matches..." % harness.match_count())
	harness.run(func(done: int, total: int) -> void:
		if done % 10 == 0 or done == total:
			print("  %d/%d" % [done, total]))
	print("")
	print(harness.format_report())
	quit(0)
