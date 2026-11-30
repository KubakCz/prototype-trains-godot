extends SceneTree
## Finds, runs and reports the suites under [code]res://tests[/code].
##
## Not meant to be typed out by hand - use [code]tests/run.ps1[/code] (or
## [code]tests/run.sh[/code]), which finds the Godot binary and passes everything
## through. The long form is:
##
## [codeblock]
## Godot_v4.7.2-stable_win64_console.exe --headless --path . \
##     --script res://tests/framework/test_runner.gd -- [options] [filters]
## [/codeblock]
##
## Everything after the bare [code]--[/code] belongs to the runner:
##
## [codeblock]
## <filter>          run matching suites; "driving", "turnout_driving",
##                   "driving::held" or "::spanning" all work
## --list            list what would run and stop
## --json <path>     write a machine-readable report as well
## --speed <n>       run the clock n times faster (default 128)
## --window <where>  where a windowed run puts its window: desktop (the default,
##                   set up by the wrapper), minimized, offscreen or visible
## --jobs <n>        how many suites run at once, each in an engine of its own
##                   (default: half the logical processors; 1 runs everything in
##                   this process)
## --quiet           result lines only, no per-test notes
## --color <when>    always, never, or auto - the default, which colours unless
##                   NO_COLOR is set (run.ps1 / run.sh turn it off when redirected)
## --help
## [/codeblock]
##
## A suite is any [code]*_test.gd[/code] under [code]res://tests[/code] whose
## script extends [TestCase]; a test is any [code]test_*[/code] method on it, run
## in declaration order. Shared fixtures live in [code]tests/support[/code] and are
## not collected, since they do not match the suffix.
##
## Exits 0 when everything passed or skipped, 1 on any failure, 2 on bad arguments.
##
## [b]A run is parallel[/b] whenever more than one suite is planned and
## [code]--jobs[/code] allows it: every suite gets a headless engine of its own,
## the slowest first (by the last run's times, kept in [constant _HISTORY_PATH]),
## each suite's block is printed whole as it finishes, and the reports are added
## up here. A windowed run then reruns, in its own window, exactly the tests the
## headless engines skipped with [constant TestCase.NO_WINDOW]. The engines are
## this same script started with [code]--worker <suite>[/code].

const TESTS_ROOT := "res://tests"
const SUITE_SUFFIX := "_test.gd"

## Physics steps per second per unit of speed-up. The runner multiplies both
## [member Engine.physics_ticks_per_second] and [member Engine.time_scale] by the
## speed factor, which leaves the physics delta at exactly 1/60 s while stepping
## the simulation that many times faster than real time. Frame counts inside a test
## therefore mean the same thing at any speed.
const BASE_TICKS := 60

## What one suite may take, in milliseconds. A parallel run lasts about as long
## as its slowest suite plus an engine's start, so this is what keeps the whole
## suite inside a minute however many suites there are; past it the summary
## lists the suite under SLOW - split it, or load its level once in
## [method TestCase.before_all] instead of once per test (tests/README.md,
## "Keeping it fast").
const SUITE_BUDGET_MS := 15000
## What one test may take. Past it, a test is nearly always loading a level it
## does not need, or waiting out a clock it could have run faster.
const TEST_BUDGET_MS := 5000

## The last run's time per suite, in milliseconds, so a parallel run can start
## the slowest first. Only an ordering hint: a missing or stale file costs a
## second or two of wall time, nothing else.
const _HISTORY_PATH := "user://test_durations.json"
## Where the engines of a parallel run write their reports.
const _WORKER_DIR := "user://test_workers"
## How often a parallel run looks at its engines, in real seconds.
const _POLL_SECONDS := 0.02

const _LABELS: Dictionary[String, String] = {
	"passed": "PASS", "failed": "FAIL", "skipped": "SKIP",
}

## Terminal styling, as SGR parameters. Only bold, faint and the eight colours a
## terminal theme is free to redefine, so the report reads the same on a light
## background as on a dark one, and a terminal that ignores faint loses shading
## rather than text.
const _STYLES: Dictionary[String, String] = {
	"suite": "1",      # bold: suite headers, and the names in the failure list
	"faint": "2",      # notes, counts, rules - everything that is context
	"good": "32",      # green
	"bad": "1;31",     # bold red
	"warn": "33",      # yellow
	"fault": "31",     # red: what a failed assertion said
}

const _STATUS_STYLES: Dictionary[String, String] = {
	"PASS": "good", "FAIL": "bad", "SKIP": "warn",
}

const _COLOUR_CHOICES: PackedStringArray = ["auto", "always", "never"]

## Where a windowed run puts its window. See [method _place_window].
const _WINDOW_CHOICES: PackedStringArray = ["desktop", "minimized", "offscreen", "visible"]

## How far below the lowest screen [code]--window offscreen[/code] parks the
## window, so that no part of a frame or a shadow reaches back onto a desktop.
const _OFFSCREEN_MARGIN := 64

var _filters: PackedStringArray = []
var _json_path := ""
var _speed := 128
var _quiet := false
var _list_only := false
var _colour_when := "auto"
var _window_where := "desktop"
## How many suites run at once; 0 is half the logical processors.
var _jobs := 0
## Set on an engine a parallel run started: the one suite it runs, whose block
## it prints and whose totals it leaves to the parent, through the report.
var _worker_suite := ""
## Resolved from [member _colour_when] once the arguments are in.
var _colour := false

var _suites: Array[Dictionary] = []
var _passed := 0
var _failed := 0
var _skipped := 0
## Suites that could not be run at all, as opposed to tests that failed.
var _errors := 0


func _initialize() -> void:
	if not _parse_arguments():
		quit(2)
		return
	_colour = _colour_enabled()
	_size_headless_canvas()
	_place_window()
	_run()


## Headless gives the root window a 64x64 placeholder and refuses to be talked
## out of it - setting [member Window.size] sticks only until the first idle
## frame, because the dummy display server reports no window at all. The project
## runs with stretch mode "disabled", so that placeholder *is* the canvas, and
## everything that lays itself out on screen - the marker overlay above all - gets
## a 64 px screen to do it on. (Under the old "canvas_items" mode the canvas was
## the base size whatever the window did, which is why this was not needed
## before.)
##
## So headless runs are given a fixed canvas the size of the project's own window
## instead, which is the screen the layout tests are written against. A windowed
## run keeps the real window and the project's own stretch settings: that is the
## configuration the click tests measure.
func _size_headless_canvas() -> void:
	if DisplayServer.get_name() != "headless":
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = _project_window_size()


## The window size the project asks for, which is the screen every layout test is
## written against.
func _project_window_size() -> Vector2i:
	return Vector2i(
			ProjectSettings.get_setting("display/window/size/viewport_width", 1152),
			ProjectSettings.get_setting("display/window/size/viewport_height", 648))


## Gets the window out of the way. A windowed run exists for the click tests,
## which need a real display server rather than a window anybody looks at, and a
## window that appears in the middle of the screen every time the suite runs -
## taking the keyboard with it for the twenty seconds it lasts - is a tax on
## running the tests at all.
##
## Godot clamps the [code]--position[/code] given on the command line into the
## screen it lands on, so the window cannot be *created* out of sight; it can only
## be moved once the engine is up, which is here, before the first frame is drawn.
## Measured, the window is on screen for about 6 ms either way, so what is left to
## decide is how big it is while it is there: the wrappers ask for
## [code]--resolution 1x1[/code] and this restores the project's size, which turns
## the flash into a 120x1 sliver in a corner.
##
## [b]desktop[/b], the default, is the one placement this method does nothing for:
## [code]tests/private_desktop.ps1[/code] has already started the engine on a
## Windows desktop of its own, where the window is free to open wherever it likes
## because that desktop is not the one being composited. Nothing else gets closer
## than a few milliseconds.
##
## [b]minimized[/b] is the best that can be done on the desktop the user is looking
## at, and the only one there that also hands the keyboard back: Windows returns
## focus to whatever had it when a window minimises, while a window merely parked
## off the screen keeps the focus it stole. It parks the window first and minimises
## it second, so that the minimise animation - which is longer than the window was
## ever on screen - plays off the desktop as well. The window keeps its size, the
## canvas keeps its scale and physics picking carries on, because none of that is
## drawing.
##
## [b]offscreen[/b] only parks it, for a display server that will not minimise or a
## run being watched over remote desktop. [b]visible[/b] leaves it where it opened,
## which is what you want when a click test is failing and you would like to see
## what it is clicking on.
func _place_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _window_where == "visible" or _window_where == "desktop":
		return
	# run.ps1 / run.sh ask for a 1x1 window, which Windows rounds up to a sliver
	# about 120 px wide and one pixel tall: that is what is briefly on screen.
	# Full size before the first frame, so nothing ever lays itself out small.
	DisplayServer.window_set_size(_project_window_size())
	DisplayServer.window_set_position(_below_every_screen())
	if _window_where == "minimized":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


## A point far enough down that a window placed there is off every desktop, on
## any arrangement of monitors.
func _below_every_screen() -> Vector2i:
	var left := 0
	var bottom := 0
	for screen in DisplayServer.get_screen_count():
		var position := DisplayServer.screen_get_position(screen)
		left = position.x if screen == 0 else mini(left, position.x)
		bottom = maxi(bottom, position.y + DisplayServer.screen_get_size(screen).y)
	return Vector2i(left, bottom + _OFFSCREEN_MARGIN)


func _run() -> void:
	var paths: PackedStringArray = [_worker_suite] if not _worker_suite.is_empty() \
			else _discover()
	var plan: Array[Dictionary] = []
	for path: String in paths:
		var entry := _plan_suite(path)
		if not (entry["tests"] as PackedStringArray).is_empty() or entry.has("error"):
			plan.append(entry)

	if _list_only:
		_print_plan(plan)
		quit(0)
		return

	if plan.is_empty():
		printerr("no tests matched %s" % " ".join(_filters))
		quit(2)
		return

	Engine.physics_ticks_per_second = BASE_TICKS * _speed
	Engine.time_scale = float(_speed)
	Engine.max_physics_steps_per_frame = maxi(8, 2 * _speed)
	# The track meshes are most of what loading a level costs and no suite but
	# track_mesh_test looks at them; it switches them back on for itself.
	TrackMesher.build_on_load = false

	# Half the logical processors by default: measured on 20 of them, 8 engines
	# finished sooner than 20 contending for the same cores.
	var jobs := mini(_jobs if _jobs > 0 else maxi(1, OS.get_processor_count() / 2),
			plan.size())
	if _worker_suite.is_empty():
		var total := 0
		for entry: Dictionary in plan:
			total += (entry["tests"] as PackedStringArray).size()
		print(_paint("%d test%s in %d suite%s, clock x%d, %s%s"
				% [total, "" if total == 1 else "s", plan.size(),
				"" if plan.size() == 1 else "s", _speed,
				"headless" if DisplayServer.get_name() == "headless"
				else "windowed, %s" % _window_where,
				", %d at once" % jobs if jobs > 1 else ""], "faint"))

	var started := Time.get_ticks_msec()
	if jobs > 1:
		await _run_parallel(plan, jobs)
	else:
		for entry: Dictionary in plan:
			await _run_suite(entry)
	var duration := Time.get_ticks_msec() - started

	if _worker_suite.is_empty():
		_print_summary(duration)
	if not _json_path.is_empty():
		_write_json(duration)
	quit(1 if _failed + _errors > 0 else 0)


#region Running
func _run_suite(entry: Dictionary) -> void:
	var path: String = entry["path"]
	var report := {"path": path, "name": entry["name"], "tests": []}
	_suites.append(report)
	print("\n%s %s %s" % [_paint("===", "faint"),
			_paint(path.trim_prefix("res://"), "suite"), _paint("===", "faint")])

	if entry.has("error"):
		var message: String = entry["error"]
		print("  %s  %s" % [_paint("ERROR", "bad"), _paint(message, "fault")])
		report["error"] = message
		_errors += 1
		return

	var script: Script = entry["script"]
	var case := script.new() as TestCase
	case.tree = self

	case._begin_test()
	await _invoke(case, "before_all")
	var setup: Dictionary = case._take_result()
	var suite_skip: String = setup["skipped"]
	var setup_failures: Array = setup["failures"]
	if not setup_failures.is_empty():
		_print_name("before_all")
		_print_result("FAIL", setup, 0)
		report["tests"].append(_test_report("before_all", "failed", setup, 0))
		_failed += 1
		case._release_all_owned()
		return
	if not (setup["notes"] as Array).is_empty():
		_print_name("before_all")
		_print_result("PASS", setup, 0)

	for method: String in entry["tests"] as PackedStringArray:
		_print_name(method)
		var started := Time.get_ticks_msec()
		case._begin_test()
		if suite_skip.is_empty():
			await _invoke(case, "before_each")
			await _invoke(case, method)
			await _invoke(case, "after_each")
			case._release_owned()
			await process_frame
		else:
			case.skip(suite_skip)
		var result: Dictionary = case._take_result()
		var elapsed := Time.get_ticks_msec() - started

		var status := "passed"
		if not (result["failures"] as Array).is_empty():
			status = "failed"
			_failed += 1
		elif not (result["skipped"] as String).is_empty():
			status = "skipped"
			_skipped += 1
		else:
			_passed += 1
		_print_result(_LABELS[status], result, elapsed)
		report["tests"].append(_test_report(method, status, result, elapsed))

	case._begin_test()
	await _invoke(case, "after_all")
	var teardown: Dictionary = case._take_result()
	if not (teardown["failures"] as Array).is_empty():
		_print_name("after_all")
		_print_result("FAIL", teardown, 0)
		report["tests"].append(_test_report("after_all", "failed", teardown, 0))
		_failed += 1
	case._release_all_owned()
	await process_frame


## Hooks and tests may or may not be coroutines; awaiting the [method Object.call]
## covers both, because a suspended GDScript call hands back a signal to await and
## a plain one hands back its return value.
func _invoke(case: TestCase, method: String) -> void:
	await case.call(method)
#endregion


#region Parallel
## Runs every suite in [param plan] in an engine of its own, [param jobs] at a
## time, and adds their reports up as if they had run here.
func _run_parallel(plan: Array[Dictionary], jobs: int) -> void:
	var history := _load_history()
	var queue := plan.duplicate()
	# Longest first, so the slowest suite is not the one left running alone at the
	# end; a suite with no history yet goes first, as if it were the slowest.
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(history.get(a["name"], INF)) > float(history.get(b["name"], INF)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_WORKER_DIR))

	var running: Array[Dictionary] = []
	# Per suite path, the tests that skipped for want of a window.
	var windowless: Dictionary[String, PackedStringArray] = {}
	while not queue.is_empty() or not running.is_empty():
		while running.size() < jobs and not queue.is_empty():
			var entry: Dictionary = queue.pop_front()
			if entry.has("error"):
				await _run_suite(entry)
				continue
			running.append(_start_worker(entry))
		for worker: Dictionary in running.duplicate():
			if _drain(worker):
				running.erase(worker)
				var entry: Dictionary = worker["entry"]
				history[entry["name"]] = Time.get_ticks_msec() - int(worker["started"])
				_finish_worker(worker, windowless)
		await create_timer(_POLL_SECONDS, true, false, true).timeout
	_save_history(history)

	for path: String in windowless:
		var entry := _plan_suite(path)
		entry["tests"] = windowless[path]
		await _run_suite(entry)
		# One report per suite, as a serial run gives.
		var rerun: Dictionary = _suites.pop_back()
		for report: Dictionary in _suites:
			if report["path"] == path:
				(report["tests"] as Array).append_array(rerun["tests"])


func _start_worker(entry: Dictionary) -> Dictionary:
	var report := ProjectSettings.globalize_path(
			_WORKER_DIR.path_join("%s.json" % entry["name"]))
	DirAccess.remove_absolute(report)
	var args: PackedStringArray = ["--headless", "--path",
			ProjectSettings.globalize_path("res://"),
			"--script", (get_script() as Script).resource_path, "--",
			"--worker", entry["path"], "--json", report, "--speed", str(_speed),
			"--color", "always" if _colour else "never"]
	if _quiet:
		args.append("--quiet")
	args.append_array(_filters)
	var pipes := OS.execute_with_pipe(OS.get_executable_path(), args, false)
	return {
		"entry": entry, "report": report, "started": Time.get_ticks_msec(),
		"pid": pipes.get("pid", -1), "stdio": pipes.get("stdio"),
		"stderr": pipes.get("stderr"), "output": PackedByteArray(),
	}


## Reads what [param worker] has written so far - it would stall on a full pipe
## otherwise - and says whether it has finished.
func _drain(worker: Dictionary) -> bool:
	var pid: int = worker["pid"]
	var running := pid > 0 and OS.is_process_running(pid)
	var read := 0
	var output: PackedByteArray = worker["output"]
	for pipe_name: String in ["stdio", "stderr"]:
		var pipe := worker[pipe_name] as FileAccess
		if pipe == null:
			continue
		var chunk := pipe.get_buffer(1 << 16)
		read += chunk.size()
		output.append_array(chunk)
	worker["output"] = output
	return not running and read == 0


func _finish_worker(worker: Dictionary,
		windowless: Dictionary[String, PackedStringArray]) -> void:
	var entry: Dictionary = worker["entry"]
	var pid: int = worker["pid"]
	print("\n" + (worker["output"] as PackedByteArray).get_string_from_utf8().strip_edges())
	var parsed: Variant = null
	if FileAccess.file_exists(worker["report"]):
		parsed = JSON.parse_string(FileAccess.get_file_as_string(worker["report"]))
	var suites: Array = (parsed as Dictionary).get("suites", []) if parsed is Dictionary else []
	if suites.size() != 1:
		var message := "its engine exited with %d and left no report" \
				% (OS.get_process_exit_code(pid) if pid > 0 else -1)
		print("  %s  %s" % [_paint("ERROR", "bad"), _paint(message, "fault")])
		_suites.append({"path": entry["path"], "name": entry["name"], "tests": [],
				"error": message})
		_errors += 1
		return
	var report: Dictionary = suites[0]
	_suites.append(report)
	if report.has("error"):
		_errors += 1
	var kept: Array = []
	for test: Dictionary in report["tests"] as Array:
		if test["skipped"] == TestCase.NO_WINDOW and DisplayServer.get_name() != "headless":
			var path: String = report["path"]
			if not windowless.has(path):
				windowless[path] = PackedStringArray()
			windowless[path].append(test["name"])
			continue
		kept.append(test)
		match test["status"]:
			"passed": _passed += 1
			"failed": _failed += 1
			"skipped": _skipped += 1
	report["tests"] = kept


func _load_history() -> Dictionary:
	if not FileAccess.file_exists(_HISTORY_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_HISTORY_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}


func _save_history(history: Dictionary) -> void:
	var file := FileAccess.open(_HISTORY_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(history, "\t", true))
#endregion


#region Discovery
func _discover() -> PackedStringArray:
	var found: PackedStringArray = []
	_scan(TESTS_ROOT, found)
	found.sort()
	return found


func _scan(directory: String, into: PackedStringArray) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		printerr("cannot read %s" % directory)
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			_scan(path, into)
		elif entry.ends_with(SUITE_SUFFIX):
			into.append(path)
		entry = dir.get_next()
	dir.list_dir_end()


## Loads one suite and works out which of its tests the filters ask for.
func _plan_suite(path: String) -> Dictionary:
	var suite := _suite_name(path)
	var plan := {"path": path, "name": suite, "tests": PackedStringArray()}
	var script := load(path) as Script
	if script == null:
		plan["error"] = "does not load as a script"
		return plan
	# Walked rather than instantiated: building one to ask what it is would leak
	# an orphan node for any suite that turned out not to be a TestCase.
	if not _extends_test_case(script):
		plan["error"] = "extends %s, not TestCase" % script.get_instance_base_type()
		return plan
	plan["script"] = script

	var seen: PackedStringArray = []
	var wanted: PackedStringArray = []
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		# get_script_method_list() walks up the script chain, so an inherited test
		# shows up twice; the first sighting is the most derived one.
		if not method_name.begins_with("test_") or seen.has(method_name):
			continue
		seen.append(method_name)
		if _wanted(suite, method_name):
			wanted.append(method_name)
	plan["tests"] = wanted
	return plan


func _extends_test_case(script: Script) -> bool:
	var current := script
	while current != null:
		if current.get_global_name() == &"TestCase":
			return true
		current = current.get_base_script()
	return false


func _suite_name(path: String) -> String:
	return path.get_file().trim_suffix(SUITE_SUFFIX)


## A filter is [code]suite[/code], [code]suite::test[/code] or [code]::test[/code],
## and both halves match on substrings, so [code]driving[/code] finds
## [code]turnout_driving_test.gd[/code] and [code]::held[/code] finds every test
## about being held at the points.
func _wanted(suite: String, method: String) -> bool:
	if _filters.is_empty():
		return true
	for filter: String in _filters:
		var suite_part := filter
		var method_part := ""
		var split := filter.find("::")
		if split >= 0:
			suite_part = filter.substr(0, split)
			method_part = filter.substr(split + 2)
		if not suite_part.is_empty() and not suite.containsn(suite_part):
			continue
		if not method_part.is_empty() and not method.containsn(method_part):
			continue
		return true
	return false
#endregion


#region Reporting
func _print_name(method: String) -> void:
	print("  %s %s" % [_paint("-", "faint"), method])


func _print_result(status: String, result: Dictionary, elapsed: int) -> void:
	if not _quiet:
		for line: String in result["notes"] as Array:
			print("        %s" % _paint(line, "faint"))
	print("    %s %s" % [_paint("%-4s" % status, _STATUS_STYLES[status]),
			_paint("%d assertions in %d ms" % [result["assertions"], elapsed], "faint")])
	var skipped: String = result["skipped"]
	if not skipped.is_empty():
		print("      %s" % _paint("~ %s" % skipped, "warn"))
	for failure: Dictionary in result["failures"] as Array:
		print("      %s" % _paint(_failure_line(failure), "fault"))


func _failure_line(failure: Dictionary) -> String:
	var detail: String = failure["detail"]
	if detail.is_empty():
		return "! %s" % failure["what"]
	return "! %s: %s" % [failure["what"], detail]


func _print_summary(duration: int) -> void:
	print("\n" + _paint("".lpad(70, "="), "faint"))
	var total := _passed + _failed + _skipped
	var tally := "%d tests: %s, %s, %s" % [total, _tally(_passed, "passed", "good"),
			_tally(_failed, "failed", "bad"), _tally(_skipped, "skipped", "warn")]
	if _errors > 0:
		tally += ", " + _paint("%d suite%s could not run"
				% [_errors, "" if _errors == 1 else "s"], "bad")
	print("%s   %s" % [tally, _paint("(%.1f s)" % (duration / 1000.0), "faint")])
	if _failed + _errors > 0:
		print("\n" + _paint("FAILED", "bad"))
		for suite: Dictionary in _suites:
			if suite.has("error"):
				print("  %s: %s" % [_paint(suite["path"], "suite"),
						_paint(suite["error"], "fault")])
			for test: Dictionary in suite["tests"] as Array:
				if test["status"] != "failed":
					continue
				print("  %s" % _paint("%s::%s"
						% [_suite_name(suite["path"]), test["name"]], "suite"))
				for failure: Dictionary in test["failures"] as Array:
					print("      %s" % _paint(_failure_line(failure), "fault"))
	var slow := _print_over_budget()
	# One stable line for whatever is reading the log rather than the report file.
	print("\nRESULT ok=%s tests=%d passed=%d failed=%d skipped=%d errors=%d slow=%d duration_ms=%d"
			% ["true" if _failed + _errors == 0 else "false", total, _passed,
					_failed, _skipped, _errors, slow, duration])


## Lists the suites and tests over [constant SUITE_BUDGET_MS] and
## [constant TEST_BUDGET_MS], and names the slowest suite either way - in a
## parallel run, that one is most of the run's length. Returns how many were over.
func _print_over_budget() -> int:
	var lines: PackedStringArray = []
	var slowest := ""
	var slowest_ms := -1
	for suite: Dictionary in _suites:
		var suite_ms := 0
		for test: Dictionary in suite["tests"] as Array:
			var test_ms := int(test["duration_ms"])
			suite_ms += test_ms
			if test_ms > TEST_BUDGET_MS:
				lines.append("  %s  %s" % [_paint("%s::%s" % [suite["name"], test["name"]],
						"suite"), _paint("%.1f s, budget %.0f s per test"
						% [test_ms / 1000.0, TEST_BUDGET_MS / 1000.0], "warn")])
		if suite_ms > SUITE_BUDGET_MS:
			lines.append("  %s  %s" % [_paint(suite["name"], "suite"),
					_paint("%.1f s, budget %.0f s per suite"
					% [suite_ms / 1000.0, SUITE_BUDGET_MS / 1000.0], "warn")])
		if suite_ms > slowest_ms:
			slowest_ms = suite_ms
			slowest = suite["name"]
	if not slowest.is_empty():
		print(_paint("slowest suite: %s, %.1f s" % [slowest, slowest_ms / 1000.0], "faint"))
	if not lines.is_empty():
		print("\n%s %s" % [_paint("SLOW", "warn"),
				_paint("(see tests/README.md, \"Keeping it fast\")", "faint")])
		for line in lines:
			print(line)
	return lines.size()


## One count in the summary line, coloured only when it has something to say -
## a zero is context, whatever it is counting.
func _tally(count: int, word: String, style: String) -> String:
	return _paint("%d %s" % [count, word], style if count > 0 else "faint")


func _test_report(method: String, status: String, result: Dictionary,
		elapsed: int) -> Dictionary:
	return {
		"name": method,
		"status": status,
		"duration_ms": elapsed,
		"assertions": result["assertions"],
		"failures": result["failures"],
		"notes": result["notes"],
		"skipped": result["skipped"],
	}


func _print_plan(plan: Array[Dictionary]) -> void:
	for entry: Dictionary in plan:
		if entry.has("error"):
			print("%s  %s" % [entry["path"], _paint("(%s)" % entry["error"], "fault")])
			continue
		for method: String in entry["tests"] as PackedStringArray:
			print("%s%s%s" % [_paint(entry["name"], "suite"), _paint("::", "faint"), method])


func _write_json(duration: int) -> void:
	var report := {
		"ok": _failed + _errors == 0,
		"duration_ms": duration,
		"totals": {
			"suites": _suites.size(),
			"tests": _passed + _failed + _skipped,
			"passed": _passed,
			"failed": _failed,
			"skipped": _skipped,
			"errors": _errors,
		},
		"suites": _suites,
	}
	var target := _json_path
	if not target.is_absolute_path():
		target = "res://".path_join(target)
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		printerr("cannot write %s: %s"
				% [target, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	if _worker_suite.is_empty():
		print(_paint("report written to %s" % target, "faint"))
#endregion


#region Colour
## Wraps [param text] in the codes for [param style], or hands it back untouched
## when colour is off. Pad before painting and never after: the escapes count
## towards a format's field width.
func _paint(text: String, style: String) -> String:
	if not _colour:
		return text
	return "\u001b[%sm%s\u001b[0m" % [_STYLES[style], text]


## Godot does no terminal detection of its own - [method print_rich] emits the
## same escapes into a pipe as into a console - so the decision is made here.
## [code]run.ps1[/code] and [code]run.sh[/code] pass [code]--color never[/code]
## when their own output is redirected, which covers the piped case; this covers
## the rest.
func _colour_enabled() -> bool:
	if _colour_when != "auto":
		return _colour_when == "always"
	if not OS.get_environment("NO_COLOR").is_empty():
		return false
	return OS.get_environment("TERM") != "dumb"
#endregion


#region Arguments
func _parse_arguments() -> bool:
	var args := OS.get_cmdline_user_args()
	var index := 0
	while index < args.size():
		var arg := args[index]
		var value := ""
		var equals := arg.find("=")
		if arg.begins_with("--") and equals > 0:
			value = arg.substr(equals + 1)
			arg = arg.substr(0, equals)
		match arg:
			"--help", "-h":
				_print_usage()
				return false
			"--list":
				_list_only = true
			"--windowed":
				# Acted on by run.ps1 / run.sh, which decide whether to pass
				# --headless to the engine. Accepted here so that spelling it
				# out is never an error.
				pass
			"--quiet":
				_quiet = true
			"--jobs", "-j":
				var raw: String = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
				if not raw.is_valid_int() or raw.to_int() < 1:
					printerr("--jobs wants a whole number of suites at once")
					return false
				_jobs = raw.to_int()
			"--worker":
				# Internal: see "A run is parallel" at the top.
				_worker_suite = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
				_jobs = 1
			"--no-color", "--no-colour":
				_colour_when = "never"
			"--color", "--colour":
				var when: String = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
				if not _COLOUR_CHOICES.has(when):
					printerr("--color wants always, never or auto")
					return false
				_colour_when = when
			"--window":
				var where: String = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
				if not _WINDOW_CHOICES.has(where):
					printerr("--window wants desktop, minimized, offscreen or visible")
					return false
				_window_where = where
			"--json":
				_json_path = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
			"--speed":
				var raw: String = value if not value.is_empty() else _next(args, index)
				if value.is_empty():
					index += 1
				if not raw.is_valid_int() or raw.to_int() < 1:
					printerr("--speed wants a whole number of times real time")
					return false
				_speed = raw.to_int()
			_:
				if arg.begins_with("-"):
					printerr("unknown option %s" % arg)
					_print_usage()
					return false
				_filters.append(arg)
		index += 1
	return true


func _next(args: PackedStringArray, index: int) -> String:
	if index + 1 >= args.size():
		return ""
	return args[index + 1]


func _print_usage() -> void:
	print("""usage: run.ps1 [options] [filters]

  <filter>        run matching suites or tests: "driving", "turnout_driving",
                  "driving::held" and "::spanning" all work
  --list          list what would run and stop
  --json <path>   also write a machine-readable report
  --speed <n>     run the clock n times faster than real time (default 128)
  --jobs <n>      suites at once, each in its own engine (default: half the
                  logical processors; 1 runs them one after another here)
  --quiet         result lines only, no per-test notes
  --color <when>  always, never or auto (the default; honours NO_COLOR)
  --windowed      keep a window, so the click tests run too (or -Windowed)
  --window <where>  where that window goes: desktop (the default), minimized,
                  offscreen or visible - see run.ps1, which sets the desktop up""")
#endregion
