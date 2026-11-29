# The menu, game modes and points

Step 9: a main menu to pick a map and a mode, three modes, points, and the readout that shows
them. The classes are `GameSession`, `GameRound`, `RoundUi` and `MainMenu`; the scene is
`scenes/main_menu.tscn`, the project's main scene.

## Points

One point per train per interest point of its route reached:

- **+1 for each station it stops at** - `Train.reached`, the moment it stands on the stop mark.
- **+1 for leaving by its destination, only if it missed no station** - `Train.route_finished`
  with `completed` true. A train that ran past one of its stations (the player routed it the
  wrong way) leaves for nothing; the stations it did make still count.
- **Nothing for where it came on.** A route's entries are not among its `stops`, so neither a
  connection a train spawned at nor the station an initial train is put down at scores.

`GameRound` watches every train already in the group when it joins (authored trains, and initial
ones placed before it) and every `Train` that enters the tree after (`SceneTree.node_added`), the
spawner's or not, so it misses none. Nothing
was added to `Train`: the two signals were already the hooks.

## Modes

`GameRound.Mode`:

| mode | ends | readout |
| --- | --- | --- |
| Endless | never | time played, counting up; `N points` |
| Timed | when `time_limit` runs out | time left, counting down (rounded up, so `0:00` only at the end); `N points` |
| Target score | at `target_score` points | time played; `N / target points` |

The limit and the target are **per map**, exports on the level's `TrainSpawner` (group *Game
modes*), next to the rest of a map's settings; a map without a spawner gets
`GameRound.DEFAULT_TIME_LIMIT` / `DEFAULT_TARGET_SCORE` (the spawner's defaults written again,
since the spawner cannot name `GameRound` - it names the spawner).

The clock is **game time**: physics `delta`, so it stops while the tree is paused and runs fast
when the tests raise `Engine.time_scale`.

**The end of a round freezes the game** - `SceneTree.paused` - and `RoundUi` shows the result
(points, time) with *Play again* and *Main menu*. The spawner is not told anything: being paused
is how it stops. Points that would come in after the end are not counted.

## The session and the round

`GameSession` holds the chosen mode in a **static**, so it outlives scene changes: *Restart*,
*Play again* and Backspace (`CameraRig`, `reload_current_scene`) all come back in the same
mode. Its moves (`play`, `restart`, `main_menu`) are statics called by class name and unpause
the tree first.

It is also the `Session` autoload, for one job: whenever the current scene changes
(`SceneTree.scene_changed`, and once deferred at start for the first scene) to **anything but the
menu**, it adds a `GameRound` and a `RoundUi` to it. So no map carries them in its `.tscn` - a
new level needs nothing - and a map run on its own (F6 in the editor) gets them too, in
**Endless**, because nothing chose another mode.

**A scene that is only instanced gets neither.** The tests add levels under the root with
`TestCase.load_scene`, which does not make them the current scene, so no existing suite meets a
round, a pause or a readout; a test of the round builds one itself.

**Scripts call `GameSession`, never the autoload's name.** `--check-only`, which the verifier
and anyone parse-checking a script runs, cannot resolve autoload names (`Identifier not found`),
while a class name it can. Hence the class with statics, and the autoload registered under a
different name, `Session`.

## RoundUi

A `CanvasLayer` of its own, `layer = 2`, above the level's `DebugUi` (layer 1): the readout is
gameplay UI, up with the debug column hidden, and the panel has to cover everything including
the markers and the column. `process_mode` is *always*, so it works while the tree is paused.

- **The readout** - clock and points side by side, centred on the top edge. Lets the pointer
  through (`MOUSE_FILTER_IGNORE`) like the rest of the flat UI.
- **The panel** - one, for both stops. **Esc** pauses (*Paused*, the points so far, *Resume* /
  *Restart* / *Main menu*); Esc again resumes. At the end of a round it shows *Time's up!* or
  *Target reached!* with *Play again* / *Main menu*, and Esc does nothing. It sits on a full-screen
  shade that takes every click, so nothing in the frozen world can be thrown through it.

Every button in the menu and the panel is `FOCUS_NONE`: a focused button is pressed by Space,
which is the player's stop / go key.

## The menu

`MainMenu` lists `scenes/levels/` and `scenes/testing/` as two columns, read from the folders
when it opens (`ResourceLoader.list_directory`, so an exported build lists the same), named from
the file (`compound_turnouts.tscn` -> *Compound Turnouts*). A map button selects the map and
shows the three mode buttons; a mode button starts it.

Every map is listed, including the demos with no spawner. They play in any mode, but score
nothing: a Timed round there simply runs out, a Target round never ends.
