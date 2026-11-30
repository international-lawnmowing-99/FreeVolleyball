extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Checks the TestCase helpers themselves, without going through the runner.

func test_check_helpers_record_failures() -> void:
	var probe = get_script().new()
	probe.check(false, "a")
	probe.check_eq(1, 2, "b")
	probe.check_eq(1, 1.0, "int vs float are different")
	probe.check_true(true)
	probe.check_not_null(null, "c")
	var failures: Array[String] = probe._take_failures()
	check_eq(failures.size(), 4, "recorded failure count")
	check_eq(probe._take_failures().size(), 0, "failures cleared after taking")
