extends SceneTree

## Headless test runner.
##
##   godot --headless -s res://_newhierarchy/tests/run_all.gd
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- match   # only files/tests containing "match"
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- --jobs=4
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- --serial  # one process, in file order
##
## Finds every *_test.gd under TEST_ROOT, runs each method starting with
## "test_", and exits with code 0 when everything passes, 1 otherwise. It never
## waits for input, so a failing test can't hang the process.
##
## By default the files run in parallel: one worker process per file (a worker is this
## script with --worker-files), up to --jobs at a time (default: the processor count),
## longest first by the times the last run recorded in user://test_timings.json. Each
## file's results print as it finishes; the summary lists failures in file order. A
## worker that dies without reporting fails its file; rerun that file with --serial to
## see why. A file whose tests share nothing (no fixture cached across tests) can declare
## `const PARALLEL_TESTS := true` to have each test run in its own worker.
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

const TIMINGS_PATH := "user://test_timings.json"
const RESULTS_DIR := "user://test_runs"
## Process start-up and script loading, added to a file's own time when scheduling.
const UNKNOWN_FILE_MS := 3000

var _capture := ErrorCapture.new()
## Workers share the parent's console, so they only report through their results file.
var _quiet := false

func _initialize() -> void:
	OS.add_logger(_capture)
	var options := _options()
	var files := _find_test_files(TEST_ROOT)
	files.sort()
	var started := Time.get_ticks_msec()
	var outcome: Dictionary
	if options["worker_files"] != "":
		_quiet = true
		var mine: Array[String] = []
		mine.assign((options["worker_files"] as String).split(","))
		outcome = _run_files(mine, options["filter"], options["worker_test"])
		_write_json(options["worker_out"], outcome)
		quit(0)
		return
	if options["serial"] or int(options["jobs"]) <= 1:
		outcome = _run_files(files, options["filter"])
	else:
		outcome = _run_parallel(_candidates(files, options["filter"]), options["filter"], int(options["jobs"]))
	_save_timings(outcome["timings"])
	var failed: Array = outcome["failed"]
	print("")
	print("%d passed, %d failed (%d ms)" % [outcome["passed"], failed.size(), Time.get_ticks_msec() - started])
	for label in failed:
		print("  FAILED: %s" % label)
	if outcome["passed"] == 0 and failed.is_empty():
		print("No tests matched.")
	quit(0 if failed.is_empty() and int(outcome["passed"]) > 0 else 1)

## Runs `files` in this process, printing as it goes:
## {"passed", "failed" (labels), "timings" ({path: ms}), "lines" (what was printed)}.
func _run_files(files: Array[String], filter: String, only_test: String = "") -> Dictionary:
	var outcome := {"passed": 0, "failed": [], "timings": {}, "lines": []}
	for path in files:
		var file_started := Time.get_ticks_msec()
		var file_matches := filter == "" or path.contains(filter)
		_capture.take()
		var script: Script = load(path)
		var load_errors := _capture.take()
		if script == null or not script.can_instantiate() or not load_errors.is_empty():
			if file_matches:
				outcome["failed"].append(path)
				_report_fail(outcome, path, "could not load", load_errors)
			continue

		var instance: Object = script.new()
		if not (instance is TestCaseScript):
			_emit(outcome, "SKIP %s (does not extend TestCase.gd)" % path)
			continue

		var ran := false
		for method_name in _test_methods(instance):
			var label := "%s::%s" % [path.get_file().get_basename(), method_name]
			if not (file_matches or label.contains(filter)) or (only_test != "" and method_name != only_test):
				continue
			ran = true
			var test_started := Time.get_ticks_msec()
			_capture.take()
			instance.call("before_each")
			instance.call(method_name)
			instance.call("after_each")
			var problems: Array[String] = instance.call("_take_failures")
			problems.append_array(_capture.take())
			var elapsed := Time.get_ticks_msec() - test_started
			if problems.is_empty():
				outcome["passed"] += 1
				_emit(outcome, "PASS %s (%d ms)" % [label, elapsed])
			else:
				outcome["failed"].append(label)
				_report_fail(outcome, label, "", problems)
		if ran and filter == "":
			outcome["timings"][path + ("::" + only_test if only_test != "" else "")] = Time.get_ticks_msec() - file_started
	return outcome

## Runs each file in its own worker process, up to `jobs` at once, longest first.
func _run_parallel(files: Array[String], filter: String, jobs: int) -> Dictionary:
	var outcome := {"passed": 0, "failed": [], "timings": {}, "lines": []}
	var known := _load_timings()
	# A job is a file, or one test of a file that runs its tests in parallel ("path::test").
	var queue: Array[String] = []
	for path in files:
		queue.append_array(_jobs_for(path))
	queue.sort_custom(func(a: String, b: String) -> bool:
		return int(known.get(a, UNKNOWN_FILE_MS)) > int(known.get(b, UNKNOWN_FILE_MS)))
	DirAccess.make_dir_recursive_absolute(RESULTS_DIR)
	var project := ProjectSettings.globalize_path("res://")
	var running := {}
	var results_by_file := {}
	var index := 0
	while not queue.is_empty() or not running.is_empty():
		while running.size() < jobs and not queue.is_empty():
			var job: String = queue.pop_front()
			var path := job.get_slice("::", 0)
			index += 1
			var out := "%s/%d_%d.json" % [RESULTS_DIR, OS.get_process_id(), index]
			DirAccess.remove_absolute(out)
			var args := PackedStringArray(["--headless", "--path", project, "-s", "res://_newhierarchy/tests/run_all.gd",
				"--", "--worker-files=" + path, "--worker-out=" + out])
			if job.contains("::"):
				args.append("--worker-test=" + job.get_slice("::", 1))
			if filter != "":
				args.append(filter)
			var pid := OS.create_process(OS.get_executable_path(), args)
			if pid <= 0:
				results_by_file[job] = {"passed": 0, "failed": [job], "timings": {},
					"lines": ["FAIL %s - could not start a worker" % job]}
				continue
			running[pid] = [job, out]
		OS.delay_msec(20)
		for pid in running.keys():
			if OS.is_process_running(pid):
				continue
			var job: String = running[pid][0]
			var result := _read_json(running[pid][1])
			DirAccess.remove_absolute(running[pid][1])
			if result.is_empty():
				result = {"passed": 0, "failed": [job], "timings": {},
					"lines": ["FAIL %s - the worker stopped without reporting (exit code %d); rerun it with --serial" % [
						job, OS.get_process_exit_code(pid)]]}
			for line in result["lines"]:
				print(line)
			results_by_file[job] = result
			running.erase(pid)
	for path in files:
		for job in _jobs_for(path):
			var result: Dictionary = results_by_file.get(job, {})
			if result.is_empty():
				continue
			outcome["passed"] += int(result["passed"])
			outcome["failed"].append_array(result["failed"])
			outcome["timings"].merge(result["timings"], true)
	return outcome

## The worker jobs for a file: the file, or each of its tests when it declares
## PARALLEL_TESTS (read from the source, so the runner needn't load it).
func _jobs_for(path: String) -> Array[String]:
	var source := FileAccess.get_file_as_string(path)
	if RegEx.create_from_string("(?m)^const PARALLEL_TESTS\\s*:?=\\s*true").search(source) == null:
		return [path]
	var jobs: Array[String] = []
	for found in RegEx.create_from_string("(?m)^func (test_\\w+)\\(").search_all(source):
		jobs.append("%s::%s" % [path, found.get_string(1)])
	return jobs if not jobs.is_empty() else [path]

## Files that may hold a test matching `filter`: its path, or a test name in its source.
func _candidates(files: Array[String], filter: String) -> Array[String]:
	if filter == "":
		return files
	var chosen: Array[String] = []
	for path in files:
		if path.contains(filter) or FileAccess.get_file_as_string(path).contains(filter):
			chosen.append(path)
	return chosen

func _emit(outcome: Dictionary, line: String) -> void:
	if not _quiet:
		print(line)
	outcome["lines"].append(line)

func _options() -> Dictionary:
	var options := {"filter": "", "jobs": OS.get_processor_count(), "serial": false, "worker_files": "", "worker_out": "",
		"worker_test": ""}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--jobs="):
			options["jobs"] = maxi(int(arg.trim_prefix("--jobs=")), 1)
		elif arg == "--serial":
			options["serial"] = true
		elif arg.begins_with("--worker-files="):
			options["worker_files"] = arg.trim_prefix("--worker-files=")
		elif arg.begins_with("--worker-test="):
			options["worker_test"] = arg.trim_prefix("--worker-test=")
		elif arg.begins_with("--worker-out="):
			options["worker_out"] = arg.trim_prefix("--worker-out=")
		elif not arg.begins_with("--"):
			options["filter"] = arg
	return options

func _load_timings() -> Dictionary:
	return _read_json(TIMINGS_PATH)

## Keeps the times of a full (unfiltered) run, merged into those already known.
func _save_timings(timings: Dictionary) -> void:
	if timings.is_empty():
		return
	var known := _load_timings()
	known.merge(timings, true)
	_write_json(TIMINGS_PATH, known)

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))

func _report_fail(outcome: Dictionary, label: String, headline: String, problems: Array[String]) -> void:
	_emit(outcome, "FAIL %s%s" % [label, (" - " + headline) if headline != "" else ""])
	for problem in problems:
		_emit(outcome, "     %s" % problem)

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
