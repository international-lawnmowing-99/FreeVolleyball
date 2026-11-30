extends SceneTree

## Headless test runner.
##
##   godot --headless -s res://_newhierarchy/tests/run_all.gd
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- match   # only files/tests containing "match"
##
## Finds every *_test.gd under TEST_ROOT, runs each method starting with
## "test_", and exits with code 0 when everything passes, 1 otherwise. It never
## waits for input, so a failing test can't hang the process.
##
## Autoloads are still created when running with -s, so their availability
## proves nothing. match/sim_boundary_test.gd checks instead that simulation
## code doesn't reference UI autoloads or the scene tree.

const TEST_ROOT := "res://_newhierarchy/tests"
const TEST_SUFFIX := "_test.gd"
const TestCaseScript := preload("res://_newhierarchy/tests/framework/TestCase.gd")

class ErrorCapture extends Logger:
	var errors: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text := rationale if rationale != "" else code
		_mutex.lock()
		errors.append("%s (%s:%d in %s)" % [text, file, line, function])
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array[String]:
		_mutex.lock()
		var taken := errors.duplicate()
		errors.clear()
		_mutex.unlock()
		return taken

var _capture := ErrorCapture.new()

func _initialize() -> void:
	OS.add_logger(_capture)
	var filter := _filter_from_args()
	var files := _find_test_files(TEST_ROOT)
	files.sort()

	var passed := 0
	var failed: Array[String] = []
	var started := Time.get_ticks_msec()

	for path in files:
		var file_matches := filter == "" or path.contains(filter)
		_capture.take()
		var script: Script = load(path)
		var load_errors := _capture.take()
		if script == null or not script.can_instantiate() or not load_errors.is_empty():
			if file_matches:
				failed.append(path)
				_report_fail(path, "could not load", load_errors)
			continue

		var instance: Object = script.new()
		if not (instance is TestCaseScript):
			print("SKIP %s (does not extend TestCase.gd)" % path)
			continue

		for method_name in _test_methods(instance):
			var label := "%s::%s" % [path.get_file().get_basename(), method_name]
			if not (file_matches or label.contains(filter)):
				continue
			var test_started := Time.get_ticks_msec()
			_capture.take()
			instance.call("before_each")
			instance.call(method_name)
			instance.call("after_each")
			var problems: Array[String] = instance.call("_take_failures")
			problems.append_array(_capture.take())
			var elapsed := Time.get_ticks_msec() - test_started
			if problems.is_empty():
				passed += 1
				print("PASS %s (%d ms)" % [label, elapsed])
			else:
				failed.append(label)
				_report_fail(label, "", problems)

	var total_ms := Time.get_ticks_msec() - started
	print("")
	print("%d passed, %d failed (%d ms)" % [passed, failed.size(), total_ms])
	for label in failed:
		print("  FAILED: %s" % label)
	if passed == 0 and failed.is_empty():
		print("No tests matched.")
	quit(0 if failed.is_empty() and passed > 0 else 1)

func _report_fail(label: String, headline: String, problems: Array[String]) -> void:
	print("FAIL %s%s" % [label, (" - " + headline) if headline != "" else ""])
	for problem in problems:
		print("     %s" % problem)

func _test_methods(instance: Object) -> Array[String]:
	var names: Array[String] = []
	for method in instance.get_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_") and not names.has(method_name):
			names.append(method_name)
	return names

func _find_test_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		found.append_array(_find_test_files(dir_path.path_join(sub)))
	for file in dir.get_files():
		if file.ends_with(TEST_SUFFIX):
			found.append(dir_path.path_join(file))
	return found

func _filter_from_args() -> String:
	var args := OS.get_cmdline_user_args()
	return args[0] if args.size() > 0 else ""
