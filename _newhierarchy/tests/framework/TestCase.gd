extends RefCounted

## Base class for headless tests run by res://_newhierarchy/tests/run_all.gd.
##
## Write a file named *_test.gd that extends this script and add methods whose
## names start with "test_". Use the check helpers instead of assert(): a failed
## assert stops the method silently in debug builds and never reaches the
## runner. Script errors raised while a test runs (null access, bad calls,
## push_error) are also captured by the runner and reported as failures.

var _failures: Array[String] = []

## Called before every test method. Override as needed.
func before_each() -> void:
	pass

## Called after every test method. Override as needed.
func after_each() -> void:
	pass

func check(condition: bool, message: String = "check failed") -> bool:
	if not condition:
		_failures.append(message)
	return condition

func check_eq(actual: Variant, expected: Variant, message: String = "") -> bool:
	var equal: bool = typeof(actual) == typeof(expected) and actual == expected
	if not equal:
		var prefix := message + ": " if message != "" else ""
		_failures.append("%sexpected %s, got %s" % [prefix, var_to_str(expected), var_to_str(actual)])
	return equal

func check_true(value: bool, message: String = "expected true") -> bool:
	return check(value, message)

func check_false(value: bool, message: String = "expected false") -> bool:
	return check(not value, message)

func check_not_null(value: Variant, message: String = "expected a non-null value") -> bool:
	return check(value != null, message)

func fail(message: String) -> void:
	_failures.append(message)

# --- used by the runner ---

func _take_failures() -> Array[String]:
	var taken := _failures.duplicate()
	_failures.clear()
	return taken
