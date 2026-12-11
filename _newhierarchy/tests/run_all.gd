extends SceneTree

## Headless test runner.
##
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- --quick  # everyday run: no slow tests
##   godot --headless -s res://_newhierarchy/tests/run_all.gd             # everything
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- match   # only files/tests containing "match"
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- --jobs=4
##   godot --headless -s res://_newhierarchy/tests/run_all.gd -- --serial  # one process, in file order
##
## Finds every *_test.gd under TEST_ROOT, runs each method starting with
## "test_", and exits with code 0 when everything passes, 1 otherwise. It never
## waits for input, so a failing test can't hang the process.
##
## A file lists its slow tests in `const SLOW_TESTS := ["test_…", …]`: --quick leaves them
## out, and any other run includes them.
##
## By default the files run in parallel worker processes (a worker is this script with
## --worker-jobs), up to --jobs at a time (default: the processor count), longest first by
## the times the last run recorded in user://. Starting a process and compiling the sim
## costs more than most files' tests, so short files share a worker. Each worker's results
## print as it finishes; the summary lists failures by name. If a shared worker dies without
## reporting, its files run again one to a worker; one that dies alone fails its file (rerun
## it with --serial to see why). A file whose tests share nothing (no fixture cached across
## tests) can declare `const PARALLEL_TESTS := true` so its tests can run in different workers.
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
## A quick run leaves tests out, so its times are kept apart.
const QUICK_TIMINGS_PATH := "user://test_timings_quick.json"
const RESULTS_DIR := "user://test_runs"
## Process start-up and script loading, added to a file's own time when scheduling.
const UNKNOWN_FILE_MS := 3000
## Jobs shorter than this share a worker, up to about BATCH_MS of work each.
const BATCH_JOB_MS := 4000
const BATCH_MS := 8000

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
	if options["worker_jobs"] != "":
		_quiet = true
		var mine: Array[String] = []
		mine.assign((options["worker_jobs"] as String).split(","))
		outcome = _run_jobs(mine, options["filter"], options["quick"])
		_write_json(options["worker_out"], outcome)
		quit(0)
		return
	files = _candidates(files, options["filter"])
	if options["serial"] or int(options["jobs"]) <= 1:
		outcome = _run_jobs(files, options["filter"], options["quick"])
	else:
		outcome = _run_parallel(files, options["filter"], int(options["jobs"]), options["quick"])
	var timings_path := QUICK_TIMINGS_PATH if options["quick"] else TIMINGS_PATH
	_save_timings(timings_path, outcome["timings"])
	var failed: Array = outcome["failed"]
	print("")
	print("%d passed, %d failed (%d ms)" % [outcome["passed"], failed.size(), Time.get_ticks_msec() - started])
	if options["quick"]:
		print("Quick run: slow tests were left out (run without --quick for all of them).")
	for label in failed:
		print("  FAILED: %s" % label)
	if outcome["passed"] == 0 and failed.is_empty():
		print("No tests matched.")
	quit(0 if failed.is_empty() and int(outcome["passed"]) > 0 else 1)

## Runs `jobs` (a file's path, or "path::test") in this process, printing as it goes:
## {"passed", "failed" (labels), "timings" ({job: ms}), "lines" (what was printed)}.
func _run_jobs(jobs: Array[String], filter: String, quick: bool) -> Dictionary:
	var outcome := {"passed": 0, "failed": [], "timings": {}, "lines": []}
	for job in jobs:
		var path := job.get_slice("::", 0)
		var only_test := job.get_slice("::", 1) if job.contains("::") else ""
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
		var methods := _test_methods(instance)
		var slow := _slow_tests(FileAccess.get_file_as_string(path))
		for slow_name in slow:
			if not methods.has(slow_name):
				outcome["failed"].append(path)
				_report_fail(outcome, path, "SLOW_TESTS names %s, which doesn't exist" % slow_name, [] as Array[String])
		for method_name in methods:
			if quick and slow.has(method_name):
				continue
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
			problems.append_array(instance.call("_unexpected", _capture.take()))
			var elapsed := Time.get_ticks_msec() - test_started
			if problems.is_empty():
				outcome["passed"] += 1
				_emit(outcome, "PASS %s (%d ms)" % [label, elapsed])
			else:
				outcome["failed"].append(label)
				_report_fail(outcome, label, "", problems)
		if ran and filter == "":
			outcome["timings"][job] = Time.get_ticks_msec() - file_started
	return outcome

## Runs the files in worker processes, up to `jobs` at once, longest first.
func _run_parallel(files: Array[String], filter: String, jobs: int, quick: bool) -> Dictionary:
	var outcome := {"passed": 0, "failed": [], "timings": {}, "lines": []}
	# A job is a file, or one test of a file that runs its tests in parallel ("path::test").
	var all_jobs: Array[String] = []
	for path in files:
		all_jobs.append_array(_jobs_for(path, quick))
	# A queue entry is one worker's jobs, joined with commas.
	var queue := _batched(all_jobs, _read_json(QUICK_TIMINGS_PATH if quick else TIMINGS_PATH))
	DirAccess.make_dir_recursive_absolute(RESULTS_DIR)
	var project := ProjectSettings.globalize_path("res://")
	var running := {}
	var index := 0
	while not queue.is_empty() or not running.is_empty():
		while running.size() < jobs and not queue.is_empty():
			var batch: String = queue.pop_front()
			index += 1
			var out := "%s/%d_%d.json" % [RESULTS_DIR, OS.get_process_id(), index]
			DirAccess.remove_absolute(out)
			# The crash handler can take over a minute to print a backtrace: --serial has it.
			var args := PackedStringArray(["--headless", "--disable-crash-handler", "--path", project, "-s", "res://_newhierarchy/tests/run_all.gd",
				"--", "--worker-jobs=" + batch, "--worker-out=" + out])
			if quick:
				args.append("--quick")
			if filter != "":
				args.append(filter)
			var pid := OS.create_process(OS.get_executable_path(), args)
			if pid <= 0:
				outcome["failed"].append(batch)
				_emit(outcome, "FAIL %s - could not start a worker" % batch)
				continue
			running[pid] = [batch, out]
		OS.delay_msec(20)
		for pid in running.keys():
			if OS.is_process_running(pid):
				continue
			var batch: String = running[pid][0]
			var result := _read_json(running[pid][1])
			DirAccess.remove_absolute(running[pid][1])
			running.erase(pid)
			if result.is_empty() and batch.contains(","):
				# One job took the whole batch down: run each on its own to find it.
				queue.append_array(Array(batch.split(",")))
				continue
			if result.is_empty():
				result = {"passed": 0, "failed": [batch], "timings": {},
					"lines": ["FAIL %s - the worker stopped without reporting (exit code %d); rerun it with --serial" % [
						batch, OS.get_process_exit_code(pid)]]}
			for line in result["lines"]:
				print(line)
			outcome["passed"] += int(result["passed"])
			outcome["failed"].append_array(result["failed"])
			outcome["timings"].merge(result["timings"], true)
	(outcome["failed"] as Array).sort()
	return outcome

## Groups short jobs so that each worker's start-up is spread over several of them; longest
## worker first.
func _batched(jobs: Array[String], known: Dictionary) -> Array[String]:
	var cost := func(job: String) -> int: return int(known.get(job, UNKNOWN_FILE_MS))
	var entries: Array = []
	var batch: PackedStringArray = []
	var total := 0
	for job in jobs:
		var ms: int = cost.call(job)
		if ms >= BATCH_JOB_MS:
			entries.append([ms, job])
			continue
		batch.append(job)
		total += ms
		if total >= BATCH_MS:
			entries.append([total, ",".join(batch)])
			batch = []
			total = 0
	if not batch.is_empty():
		entries.append([total, ",".join(batch)])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var queue: Array[String] = []
	queue.assign(entries.map(func(entry: Array) -> String: return entry[1]))
	return queue

## The worker jobs for a file: the file, or each of its tests when it declares
## PARALLEL_TESTS (read from the source, so the runner needn't load it). None in a quick run
## if every test in it is slow.
func _jobs_for(path: String, quick: bool) -> Array[String]:
	var source := FileAccess.get_file_as_string(path)
	var slow := _slow_tests(source) if quick else ([] as Array[String])
	var tests: Array[String] = []
	for found in RegEx.create_from_string("(?m)^func (test_\\w+)\\(").search_all(source):
		if not slow.has(found.get_string(1)):
			tests.append(found.get_string(1))
	if tests.is_empty() and not slow.is_empty():
		return []
	if tests.is_empty() or RegEx.create_from_string("(?m)^const PARALLEL_TESTS\\s*:?=\\s*true").search(source) == null:
		return [path]
	var jobs: Array[String] = []
	for test in tests:
		jobs.append("%s::%s" % [path, test])
	return jobs

## The names in a file's SLOW_TESTS constant, read from its source.
func _slow_tests(source: String) -> Array[String]:
	var names: Array[String] = []
	var list := RegEx.create_from_string("(?m)^const SLOW_TESTS\\s*(?::[^=\\n]*)?=\\s*\\[([^\\]]*)\\]").search(source)
	if list != null:
		for found in RegEx.create_from_string("\"(\\w+)\"").search_all(list.get_string(1)):
			names.append(found.get_string(1))
	return names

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
	var options := {"filter": "", "jobs": OS.get_processor_count(), "serial": false, "quick": false, "worker_jobs": "",
		"worker_out": ""}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--jobs="):
			options["jobs"] = maxi(int(arg.trim_prefix("--jobs=")), 1)
		elif arg == "--serial":
			options["serial"] = true
		elif arg == "--quick":
			options["quick"] = true
		elif arg.begins_with("--worker-jobs="):
			options["worker_jobs"] = arg.trim_prefix("--worker-jobs=")
		elif arg.begins_with("--worker-out="):
			options["worker_out"] = arg.trim_prefix("--worker-out=")
		elif not arg.begins_with("--"):
			options["filter"] = arg
	return options

## Keeps the times of a full (unfiltered) run, merged into those already known.
func _save_timings(path: String, timings: Dictionary) -> void:
	if timings.is_empty():
		return
	var known := _read_json(path)
	known.merge(timings, true)
	_write_json(path, known)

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
