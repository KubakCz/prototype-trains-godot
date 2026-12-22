# Tests

The regression suite for the prototype. It drives the real scenes — `scenes/testing/playground.tscn`,
`scenes/testing/turnouts.tscn`, `scenes/testing/signals.tscn`,
`scenes/testing/compound_turnouts.tscn`, `scenes/testing/trains.tscn`, `scenes/testing/structures.tscn`,
`scenes/testing/stations.tscn` and `scenes/levels/desert.tscn`
— so these are integration tests
more than unit tests: they instantiate a level, run the physics, and assert on what the trains,
turnouts and signals did.

There is no third-party framework in here. GUT and gdUnit4 both exist and both would work, but
they are thousands of lines vendored into `addons/` for a prototype whose tests are all
"instantiate a level, run the physics, look at the trains" — `tests/framework/` is under a
thousand lines and produces exactly the report we want. If the suite ever outgrows it, that is
the moment to reconsider, not before.

## Running them

```bash
tests/run.sh                       # everything, headless
tests/run.sh driving               # one suite
tests/run.sh driving passage       # several
tests/run.sh driving::held         # tests whose name contains "held", in that suite
tests/run.sh ::spanning            # by test name, whichever suite it is in
tests/run.sh --list                # what would run, as suite::test lines
tests/run.sh --windowed            # keep a window, so the click tests run too
tests/run.sh --window visible      # ... on your own desktop, where you can watch it
tests/run.sh --json results.json   # machine-readable report as well
tests/run.sh --speed 1             # real time instead of the default 128x
tests/run.sh --color always        # colour even through a pipe (--no-color for none)
tests/run.sh --jobs 4              # suites at once (default: half the logical processors)
tests/run.sh --jobs 1              # one engine, one suite after another
```

It finds `godot` on `PATH` (`tools/setup_godot.sh` installs it) unless `$GODOT` says otherwise,
rebuilds the script class cache if it has never been built, and exits **0** when everything
passed or skipped, **1** on a failure, **2** on a bad argument. A windowed run with no display
(a sandbox) goes through `xvfb-run`; see CLAUDE.md's project facts for the packages.

On Windows, `tests\run.ps1` is the same runner in PowerShell (`-Windowed`, `-Window visible`,
`-Json`, `-Speed`, `-Color always` / `-NoColor`) and looks for
`C:\Godot\Godot_v4.7.2-stable_win64_console.exe` unless `$env:GODOT` says otherwise;
`run.sh` also works under Git Bash there.

Filters match on substrings and `::` splits suite from test, so a filter can be as vague or as
exact as you like.

### Suites run in parallel

Whenever more than one suite is planned, each runs in a headless engine of its own, `--jobs` of
them at a time (default: half the logical processors - on 20 of them, 8 engines finished sooner
than 20). The runner that started them prints each suite's block whole as it finishes, adds up
their reports into the usual summary, `RESULT` line and `--json`, and exits as a serial run
would. Slowest suites start first, by the times the last run left in
`user://test_durations.json` (only an ordering hint - delete it freely). An engine that dies
mid-suite shows up as a suite that could not run.

A **windowed** run does the same, then reruns in its own window exactly the tests the headless
engines skipped with `TestCase.NO_WINDOW` - which is why a test that needs a window must skip
with that constant and nothing else. `--jobs 1` gives the old behaviour: one engine, every suite
in turn, which is also what a run of a single suite does anyway.

Measured on the 20-thread sandbox, 351 tests: serial 169 s before the change below, 72 s serial
after it, 12 s at `--jobs 8`, 23 s at `--jobs 4`; windowed 36 s.

### How fast to run the clock

**Time is counted in physics frames, never in wall clock.** The runner sets
`Engine.physics_ticks_per_second = 60 * speed` *and* `Engine.time_scale = speed`, which leaves
the physics delta at exactly 1/60 s while stepping the simulation `speed` times faster than real
time. `--speed 1` and `--speed 128` print identical numbers — verified by diffing the runs.

**"Unlimited" speed is not a thing — there's a real floor, and past it the number actively
hurts.** Each physics tick still costs whatever it costs regardless of `speed` (the delta is
always 1/60 s), so the total tick count for a fixed suite is fixed too; `speed` only controls
how many of them the engine is *allowed* to cram into one real second before it renders a frame.
Once `speed` is high enough that the engine is already CPU-bound and catching up every frame,
raising it further cannot shrink the floor — and measured, it does not stay flat, it gets worse.

### The window a windowed run opens

The click tests need a real display server, not a window anybody looks at. On Linux that is
the desktop's own (the window is minimized) or Xvfb. On Windows `-Windowed`
**opens it on a private Windows desktop**: a session can hold more than one desktop, only one
is composited, and a window only exists on the desktop its process started on. Nothing of the
run reaches the screen, nothing takes the keyboard, and the window is free to be its normal
size - see [private_desktop.ps1](private_desktop.ps1), which `run.ps1` and `run.sh` both hand
the launch to. A run costs about three seconds more than a minimized one, because a window
nobody can see is still drawn.

`-Window` picks something else, and naming one implies `-Windowed`:

| where | what happens |
| --- | --- |
| `desktop` | the default, above |
| `minimized` | parked below every screen and minimized, on your own desktop |
| `offscreen` | parked below every screen, keeping the focus it took |
| `visible` | left where it opened, for watching a click test fail |

The three that stay on your desktop cannot hide the window completely. Godot clamps the
`--position` given on its command line back onto the screen, so the window cannot be *created*
out of sight; the wrappers ask for `--resolution 1x1` and the runner restores the size, parks
it and minimizes it before the first frame, which leaves a 120x1 sliver in a corner for about
6 ms. `minimized` is the best of the three because it is the one that hands the keyboard back:
Windows returns focus to whatever had it when a window minimizes, while a parked window keeps
the focus it took for the whole run.

Two things that did *not* work, so nobody tries them again: `--position` off the desktop (Godot
clamps it at startup - `--position 0,1200` landed at y=785) and `--wid <hwnd>`, which makes the
game window *owned* by the given window rather than a child of it, so it still opens at the
screen centre and still takes focus.

If the machine refuses a private desktop, both wrappers say so and fall back to `minimized`.

### Reading the output

Each test prints its name, the context lines it recorded, and a verdict:

```
=== tests/turnout_driving_test.gd ===
  - test_a_facing_move_puts_it_on_the_loop_and_the_far_points_hold_it
        after diverging: on LoopLine  @   18.1 /  126.0 m  nose along rail   throttle +1  clear
        at the far end:  on LoopLine  @  118.0 /  126.0 m  nose along rail   throttle +1  held by LoopEast
    PASS 9 assertions in 1494 ms
```

`PASS` is green, `FAIL` red, `SKIP` yellow, and everything that is context — the notes, the
assertion counts, the rules — is faint, so the verdicts are what the eye lands on. Colour is on
when the output is going to a console and off when it is piped, redirected, or `NO_COLOR` is
set; `-Color always` / `--color always` forces it back on for `| less -R`, and `-NoColor` off.
Godot itself cannot tell the difference, so it is the wrapper that decides — see
[run.ps1](run.ps1).

Failures repeat at the bottom under `FAILED`, and the run ends with one line meant to be
grepped:

```
RESULT ok=true tests=23 passed=23 failed=0 skipped=0 errors=0 slow=0 duration_ms=13862
```

`--json` writes the same information with the notes and failures attached to each test, for
anything that wants to read a report rather than a log.

## Writing them

A suite is a `*_test.gd` file anywhere under `tests/` that extends
[`TestCase`](framework/test_case.gd); a test is a `test_*` method on it, run in declaration
order. Nothing needs registering, and no `class_name` is needed on the suite itself.

```gdscript
extends TestCase

var _demo: Node

func before_each() -> void:
    _demo = await load_scene("res://scenes/testing/turnouts.tscn")

func test_the_points_start_normal() -> void:
    var west: Turnout = _demo.get_node("Turnouts/LoopWest")
    note("LoopWest is %s" % Turnout.Position.keys()[west.turnout_position])
    assert_eq(west.turnout_position, Turnout.Position.NORMAL, "LoopWest starts normal")
```

Hooks: `before_all` / `after_all` per suite, `before_each` / `after_each` per test. Any of them,
and any test, may be a coroutine — `await` what you need.

Assertions: `assert_true`, `assert_false`, `assert_eq`, `assert_ne`, `assert_near`,
`assert_less`, `assert_greater`, `assert_between`, `assert_null`, `assert_not_null`, plus
`fail` and `succeed`. Each takes the claim as its last argument, phrased as a statement of fact
("the branch is welded to the points"), because that string is what the report prints.

`load_scene(path, prepare)` takes an optional callable that is handed the instance *before* it
enters the tree - what has to be set before the scene's own `_ready`, like a spawner's seed or
its initial trains.

Alongside them: `note()` for a line of context, `skip()` for a test that does not apply here,
`load_scene()` / `own()` for anything that should be freed afterwards, `frames()` and
`physics_frames()` for waiting, `has_display()` for tests that need a window, and three that
feed the real input path for those that have one: `click_at()`, `hover_at()` and `hover_probe()`
(a 3D collider's hover is a pulse rather than a state under synthetic input — see the gotcha in
[tests.md](../.claude/rules/tests.md)).

Four things that are not like Python or TypeScript:

- **One suite instance, not one per test.** `before_all` can stash state in members; nothing is
  reset between tests, so per-test state goes in `before_each`.
- **A failed assertion does not abort the test.** GDScript has no exceptions, so assertions
  record their verdict and return it — the rest of the test still runs, which is usually what
  you want in a scene test. Bail out by hand where carrying on would be nonsense:
  `if not assert_not_null(x, "..."): return`.
- **Time is counted in frames, never in seconds of wall clock.** The runner speeds the clock up
  128x by stepping physics that much more often while leaving the physics delta at exactly
  1/60 s, so `await physics_frames(60)` is one second of game time at any `--speed` — see
  [How fast to run the clock](#how-fast-to-run-the-clock).
- **Only physics frames are steady.** Anything animated on the idle frame - a turnout's blades
  swinging across - gets that frame's delta, which the sped-up clock stretches to 128/60 s: one
  idle frame and it is over. Step such a thing by hand (the blade test calls
  `TrackMesher._swing_blades` with the delta it wants).
- **One scene at a time, if it has a `MarkerOverlay`.** The overlay collects turnouts and signals
  from the whole tree, not its own scene, so while two scenes are loaded each overlay holds the
  other's - and when one is freed the survivor's widgets point at freed nodes and every frame
  errors. A suite that keeps scenes for its whole run (`track_mesh_test.gd` loads four in
  `before_all`) loads nothing else meanwhile.
- **`await` works on every hook and test without either of you declaring anything**, because a
  GDScript call that suspends hands back a signal to await and one that does not hands back its
  value. That is what `await case.call(name)` in the runner relies on, and why a plain method and
  a coroutine are written the same way here.

Shared fixtures live in `tests/support/` and are not collected as suites, because they do not
end in `_test.gd`. There are six (`StationsDemoCase` and `BlocksDemoCase` are described after the others, and a shared check after them): [`TurnoutDemoCase`](support/turnout_demo_case.gd) builds a
fresh copy of the turnout demo for every test and exposes its rails, turnouts and the shuttle
(and frees the parked `LoopShunter`, which is in the way of everything the shuttle does);
[`SignalDemoCase`](support/signal_demo_case.gd) does the same for the signal demo and exposes
its seven signals, its turnout and its three trains; [`CompoundDemoCase`](support/compound_demo_case.gd)
does it for the compound demo, exposing its four assemblies and three crossings, with helpers to
walk from a named rail and to print a walk or a train in one line;
[`TrainDemoCase`](support/train_demo_case.gd) does it for the trains demo, with every train
stopped, and helpers to place a train by its nose and to drive until something is true.

[`StationsDemoCase`](support/stations_demo_case.gd) does it for the stations demo with the spawner
switched off, so no train is there that the test did not put there: `make_train()` builds one by
hand with a route, `park()` one that stands still, `reload(prepare)` starts the scene again with
the spawner configured, and `stops()` makes the typed array a route is. Every signal in that demo
starts at danger, so a test that drives a train clears what lies on its way (`clear()`,
`clear_all()`) and sets its points (`throw()`); `mark()` and `stop_mark()` read a point's mark
and the platform end a train stops its nose on off a rail rather than having them written down,
and `nose_on()` says where a train's nose is on a given rail. Two traps it exists to remember: a train that leaves
the level frees itself, so a lambda must not capture it (ask by instance id - the error is only
a message and the test still passes), and a test that frees `demo` itself relies on
`_release_owned` skipping what is already gone.

[`BlocksDemoCase`](support/blocks_demo_case.gd) does it for the block-locking demo, with the four
trains stopped and turned towards their nearest buffer stop, out of every signal's approach, and
every signal at danger. It puts the `Interlocking` settings back to their defaults and lets go
of ctrl (`override_lock`) before and after every test, because they are statics and outlive the
scene: any other suite that changes them has to do the same. `sig()` finds a signal by name,
`at_x()` turns an x into a main's rail distance, `park()` puts a train down standing and
`place_nose()` puts its nose a given distance short of a point, rolling or not.

[`JunctionProtection`](support/junction_protection.gd) is not a fixture but the two rules levels
are checked against: `ways_in()` lists every way into every junction; `check()` asserts each meets
a signal governing it first (one signal per junction, `main_scene_test.gd`), and
`check_signalled()` that every way back from it, through any points, meets one before the end of
the line (signalled the way stations are, entry and exit signals only, `stations_demo_test.gd`).

**Trains have to get going and stop now** (step 5), so a test that places a train decides how
fast it is moving. The first three fixtures' `place()` give a **rolling start** at the train's
top speed (`Train.roll()`), which keeps the passage and signal tests about the points and the
signals; `TrainDemoCase.place()` starts it from rest unless told a speed. Either way a stop takes
seconds - 4.4 s from 16 m/s for a lone passenger locomotive - and a test that checks a train is
*held* has to give it time to come to a stand: `blocking_signal` and friends are only set once
it has. Anything placed over another train collides with it, so park the others out of the way.

## Keeping it fast

**The suite has a budget: under a minute for everything, on a four-core machine.** A parallel
run lasts about as long as its slowest suite plus an engine's start (~1 s), so the budget is
kept per suite and per test, and the runner enforces both: a suite over **15 s** or a test over
**5 s** (`SUITE_BUDGET_MS`, `TEST_BUDGET_MS` in the runner) is listed under `SLOW` at the end
of the run and counted in `RESULT ... slow=N`. It does not fail the run - timings wobble between
machines - but `slow` should read 0 before a step is reported done. The summary also names the
slowest suite, which is the number to watch.

Where the time goes, and what to do when a suite turns up under `SLOW`:

- **Loading a level is the expensive part, not the test.** A test that drives a train for a
  minute of game time costs a few hundred milliseconds at x128; loading
  `scenes/testing/stations.tscn` costs ~80 ms - and cost ~750 ms before the runner stopped the
  track being meshed (`TrackMesher.build_on_load`, off for every suite but `track_mesh_test`). A
  suite that only *reads* a level - configuration, geometry, warnings - loads it once in
  `before_all` (as `main_scene_test` and `track_mesh_test` do), not once per test in
  `before_each`.
- **A suite that has grown past its budget is split**, along the lines its tests already fall
  into (`spawner_test` is the first candidate: spawning, placement, leaving). Each part runs in
  its own engine, so splitting is the one fix that always shortens the run.
- **Something new built as a level loads** - meshes, bakes, anything only drawn - gets the same
  treatment as the track: a switch the runner turns off, and the one suite that checks it turns
  it back on. `--json` gives every test's `duration_ms`, which finds it.

There is deliberately **no "run only the tests affected by my change"** mode. Nearly every suite
loads a whole level, and a level reaches nearly every script, so the affected set of almost any
change is almost everything - and getting it wrong means a regression the run said was clean.
Under a minute for all of it is the cheaper rule; filters (`tests/run.sh driving`) are there for
the inner loop while working on one thing.

## What is here

One row per suite, saying what it covers, is in [suites.md](suites.md) - add a row there when
you add a suite.
