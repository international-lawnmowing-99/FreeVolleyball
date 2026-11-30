extends "res://_newhierarchy/tests/framework/TestCase.gd"

## The simulation must compile and run without autoloads. The runner itself
## can't prove that (autoloads exist by the time tests load), so this launches a
## fresh Godot process on a probe script that compiles the sim first.

const PROBE := "res://_newhierarchy/tests/framework/standalone_sim_probe.gd"

func test_simulation_compiles_and_runs_without_autoloads() -> void:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", PROBE], output, true)
	var text := "\n".join(output)
	if not check_eq(code, 0, "probe exit code"):
		for line in text.split("\n"):
			if line.contains("ERROR"):
				fail(line.strip_edges())
		return
	check(text.contains("STANDALONE_OK"), "probe should report STANDALONE_OK")
	check_false(text.contains("SCRIPT ERROR"), "probe output should have no script errors")
