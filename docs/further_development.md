# Notes for further development

What the finished steps left for the ones not built yet: seams deliberately left in place,
limits the next implementer will hit, and decisions already taken that a later step should not
re-open.

This is the implementers' side of the plan. **The plan itself is
[prototype_goals.md](../prototype_goals.md), which belongs to the project owner — read it, never
edit it.** When a step is finished, its notes for the future go here instead, under the heading
of the step they are aimed at.

## Later — route locking and route-based control

Step 10 is built ([blocks.md](blocks.md)); what it leaves:

- **Route locking (README, mid game) is pre-locking chained.** Clearing a route through several
  signals is `Interlocking.request_signal` on each, in order, with each green's block already
  locking the points inside it. What does not exist is a route as a thing: nothing remembers that
  three greens belong together, so nothing releases them together.
- **Points lock through a green's block and a train's reach, nothing else.** There is no
  separate per-turnout approach timer: points ahead of a train held at a red, beyond that red,
  stay free.
- **Fouling at turnouts is not modelled**, only at crossings (`FOULING_WIDTH`). A train standing
  on a diverging leg just past the frog fouls the through route; levels avoid it by putting the
  leg's signal clear of the frog, as the playground and the blocks demo do. A real clearance point would add a span
  to the turnout's legs the way `_fouling` adds one for a diamond.
- **The interlocking recomputes every block every physics frame** (and on every points move).
  Cheap at today's sizes - a walk per signal - and the first thing to cache properly if a level
  ever has hundreds of signals.
- **A wreck locks its block until the restart.** A "clear the wreck" action would only have to
  free the train.
- **`Train.derailment`** is still the hook for a collision fail condition; with locking on, the
  only ways to a collision are ctrl, a late red, and the unsignalled demos.

## Not tied to a step

- **A spawned train just appears.** A connection puts a train down with its nose on its mark
  and the rest outside; where the exit tunnel is shorter than that (the desert's south-east gate)
  part of the train appears in view on its first frame, and there is no animation. A level whose
  exits want that to be invisible needs a tunnel reaching the mark from the rail's end.
- **Liveries are on the locomotive only**, as chosen: the wagons are all the same blue. Painting
  every car is a matter of `Train._rebuild_cars`, which already passes materials per car.
- **A train longer than its platform overhangs its near end** and nothing says so; nothing checks
  `platform_length` against the trains a route sends.
- **The route display is undecided**, like the turnout and signal ones: icons floating over each
  locomotive or a list ([ui.md](ui.md)). Whoever settles it deletes the loser.
- **Most of the player's keys are physical keycodes, not `InputMap` actions**: Space and
  Backspace (`CameraRig`) and Esc (`RoundUi`), against the rule that gameplay input goes through
  the `InputMap`. Step 10's two (`reverse_train`, `override_lock`) are actions; rebindable keys
  want `stop_go`, `restart` and `pause` actions for the other three.
- **The route display's switch is debug-only.** Which of the list and the icons show
  (`RouteIcons.mode`) and the list's names (`RouteListView.show_names`) are rows of the *Routes*
  debug panel, so with the column hidden a player cannot change them. Step 9's menu has no
  settings page; one that does should own both - they are statics, so it only has to write them.
- **Points and the round are in place for the level goals** the README leaves open
  ([game_modes.md](game_modes.md)): a new mode is a `GameRound.Mode`, a row in the readout and a
  line in `MainMenu.MODE_NAMES`; a goal or fail condition that ends a round calls the same end
  (`over`, `ended`), and `RoundUi` shows it. A collision fail condition would listen to
  `Train.derailment`. Delays are not counted anywhere yet.

- **Train models are still boxes**, now on bogies at standard gauge ([trains.md](trains.md)).
  Real models replace the body; they should keep the click collider and the collision box
  (`TrainCar.half_extents()`, which is what touching means), leave the bogies to the train, and
  keep the body clear of the wheels (`TrainCar.FLOOR_HEIGHT`). A wreck is drawn by turning each
  car a few degrees off its rail pose (`Train._wreck_pose`); models want the same, or better.
  Turnout markers and signal masts are boxes too.
- **The track's junctions are correct, not detailed** ([track.md](track.md)): the gaps are
  where a flange needs them and frogs have a nose and wing rails, but the nose is two rails
  meeting rather than a cast crossing, obtuse crossings have no point rails reaching in, and the
  blades are the rail profile planed thin. Each track lays its own ballast, so at a junction two beds overlap;
  it does not show, but a level with very different ground colours either side might.
- **Everything is rebuilt at once**, about 200 ms for 3.5 km of track. If levels grow several
  times bigger, the editor's rebuild wants to be per rail: the layout is already per rail except
  for the crossing and sleeper passes, which only need neighbours.
- **A structure covers one rail.** A turnout on a bridge would have its branch hanging in the
  air, and a tunnel under a junction would cut the ground over one track only. No level has
  either yet.
- **Inside a tunnel there is only the 14 m bore at each mouth**; beyond it the train is under
  the terrain. A camera that goes underground (none does) would see it hanging in the void.
- **The track's cut in the ground is as wide as the grid is coarse.** It keeps the ground under
  the bed for 1.8 m plus a cell diagonal either side, so a 3 m grid (the desert) gets a 6 m
  flat. Finer terrain, or terrain refined near the track, would let it be narrower.

- **`Train.end_behavior` is a placeholder.** It now fires only at a genuine dead end, once the
  train has braked to a stand there, but real levels will want buffer stops and off-level
  connections instead. The desert level's four exits are rails running into tunnels in the
  mountains and stopping there, which is where an off-level connection would go: a train sent
  into one turns round in the dark and comes back. With wagons, `TURN_AROUND` puts the
  locomotive at the other end in one frame.
- **No gradients and no speed limits.** A train starts and stops the same uphill as down, and
  takes a turnout at line speed. Either would go in `Train._drive`, where the rates are chosen.
- **Two presentation questions are still open** — the turnout modes and the schematic's caption,
  the signal widget styles and the collapse rules are all switchable rather than decided. A
  compound assembly's widget follows the turnout mode and caption, so settling those settles both. Whoever settles them should delete the
  losers; see the end of [ui.md](ui.md).
- **Surface snapping moves only curve points and handles**, so point spacing has to be finer than
  the terrain's features. If real levels get hillier, per-segment subdivision may be worth
  adding — see [level_authoring.md](level_authoring.md).

## Step 11 — Simple editor

Placement is numeric on purpose: step 2 left gizmo-drag placement here, along with running
**Align Branch To Turnout** as part of editing rather than as a manual button press. What the
button does, and how to weld a branch without an editor at all, is in
[level_authoring.md](level_authoring.md).

Step 4 added more hand work in the same spirit: a compound assembly's members and connecting
rails are all placed one by one, and a `Crossing` has its own **Locate Crossing** button. An
editor that places a crossover as one thing — two turnouts, the link and both welds — would save
most of it. The assembly's configuration warnings already say what a correct one looks like; see
[compound_turnouts.md](compound_turnouts.md). `TrackWalker` needs two turnouts on one rail to be
more than `EPSILON` apart, so a three-way is staggered by a few metres, and an editor placing one
should keep it that way.

Step 7 added more: an interest point is a node with a child per track, and each track a rail and
a distance by number; routes are lists of node paths. An editor that places a station by clicking
a rail, or a gate at a rail's end, would remove most of it. The colours are picked for the level
as a whole (`InterestPoint.assign_colors`), so placing one more point re-spreads the rest.

Step 6 left two more things placed by hand: a `Bridge` or `Tunnel` is a rail and two distances,
and **Find Bridges & Tunnels** on the level's `TrackMesher` proposes them from the terrain. The
mesher already rebuilds the track by itself when anything it depends on changes
(`TrackMesher.signature()`), so whatever an editor moves - a point dragged, a turnout slid along
its rail - the track follows half a second later without being asked. A bridge or tunnel moving
with the rail under it does not happen yet: they are distances, so a rail that is lengthened at
its start leaves them where they were along it.
