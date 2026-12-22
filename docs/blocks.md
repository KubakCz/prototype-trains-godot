# Blocks and the interlocking

Step 10: keeping two trains out of one block. Everything here is `Interlocking`
(`scripts/rails/interlocking.gd`), registered as the `Locking` autoload and reached through
`Interlocking.instance`. It watches whatever level is running, so no scene authors it and a test
that only instances a level gets it too. Its settings are statics and survive a restart.

## A block belongs to a signal

**A signal's block is the track a train let past it can reach going its way**, up to the first of:
- the next signal governing the **same** way, whatever it shows;
- the end of the line;
- points set against the move. This is the plan's "unconnected turnout", and
  `Block.unconnected` names those points.

It follows the points as they are set now, so throwing them changes the blocks. Set straight, a
scissors gives each track its own block. Set across, one block takes in both tracks and the
middle diamond.

**This is direction-aware, as decided** (the plan's "if two trains have a way of colliding and
no signal can stop them, they are in one block").
- A lone one-way signal bounds blocks for its own direction only. On the blocks demo's south
  track, `SouthLoneEast` splits the eastbound blocks in two. The westbound block runs straight
  past it.
- Back-to-back pairs, which is how every junction in the playground is signalled, give the same
  blocks either way round.

Each block is one `TrackWalker.walk(..., any_aspect)` from the signal. A layout with no signals
would walk round a loop for ever, so a long walk stops quietly when it comes back onto track it
has already covered the same way (`Step.looped`). Without that it would hit `MAX_HOPS` and warn,
and the level tests forbid warnings.

**Crossings join blocks.** Where a block passes a `Crossing`, the other rail is in it too, for a
fouling length either side: `FOULING_WIDTH / sin(angle)`, about 3.4 m across, longer on a
shallow diamond. A train standing just past the diamond on the other line therefore occupies the
block, and two greens whose blocks meet only at a diamond are rivals.

## What locks what

| thing | locked (a plain click is refused, padlock on its widget) while |
| --- | --- |
| a signal at danger | any part of any train is in its block (`OCCUPIED`, wrecks included), its block ends at unconnected points (`UNCONNECTED`), or clearing it would put back a green that is approach-locked (`APPROACHED`) |
| a signal at clear | it is approach-locked (`APPROACHED`) |
| a turnout | a train stands over its points, or a train could reach it without passing a signal (both `OCCUPIED`), or it lies in a green signal's block (`PRE_LOCKED`) |
| an assembly | any member is locked; its widget and every member marker refuse together |

**"Could reach it" is the turnout's reach** (`turnout_reach`). It walks out along the toe and
along the leg that is set, each as far as the first signal that holds trains coming back towards
the points; that is the walker's `oncoming` mode.
- The unset leg is not in the reach. A train approaching on it is coming to a derailment, and
  throwing the points for it is exactly what the player must be able to do.
- A train held at a red 3 m short of the signal is outside the reach, so the points beyond that
  signal stay free.

**Pre-locking.** A green claims its block. Two signals whose blocks overlap anywhere are never
both green, and that includes two facing each other across one stretch. Clearing a red whose
block overlaps a green *steals* it: the green goes back first ("one green per block"). While the
pointer is over such a red, the green it would put back is drawn as if hovered
(`TrackMarkerWidget.marked`), and a widget that opens on hover opens. The overlay asks
`Interlocking.rivals()`.

**Approach locking.** `PutBack` decides when a green may no longer be put back, by a click on it
or by a steal. It is a cycle row of the signal panel:
- `APPROACH_LOCKED` (default): not once a train is inside its stopping distance at the service
  rate, plus `STOP_SHORT` and 2 m. Before that the train simply brakes for the red.
- `ALWAYS`: never refused. The train brakes harder or overruns, as in step 5.
- `NEVER_WHILE_APPROACHED`: refused while any train is running at it with no other signal in
  between.

A train approaching a signal is a train whose first signal ahead governing its way, whatever it
shows, is that one (`signal_ahead`).

## Automatic replacement

Every physics frame, after the trains have moved (`process_physics_priority = 100`), each green
with a train in its block is checked:
- **Auto stop** (`auto_stop_enabled`): a train whose leading end is past the signal, going the
  signal's way (`is_passing`), puts it back at once. By the nose rule that train is already past
  it and drives on; the next one is held. The block is then occupied rather than pre-locked.
- **Locking** (`locking_enabled`): any other train in the block puts it back too, unless the
  player cleared it with ctrl (`RailSignal.lock_override`).

That is what keeps the two toggles independent. With auto stop off and locking on, the signal
stays green under the passing train and goes back once the train is wholly past, because the
train is then in the block but no longer coming through the signal. With locking off, clicks
toggle freely: no locks, no stealing, nothing forced back. Auto stop still runs if it is on.

## Ctrl

Holding **Ctrl** (the `override_lock` action) gets one click past every lock: clearing into an
occupied block or onto unconnected points, putting back an approach-locked green, and throwing
locked points (under a train, which derails it). `CtrlOverride`, a signal-panel row, decides the
one thing left:
- `ALL_BUT_STEALING` (default): a ctrl-clear into a pre-locked block still puts the other green
  back.
- `EVERYTHING`: the other green stays clear too, and two trains are let into one block.

A green cleared past a lock, or into a second green, keeps `lock_override` until it goes back to
danger, and the signal readout marks it `(ctrl)`. The automatic return to danger behind its train
still applies.

## How a click gets here

`RailSignal`, `Turnout` and `CompoundTurnout` cannot name `Interlocking`: it names them, and
naming back makes the class-name cycle CLAUDE.md warns about. So each has an `operate()` that
both the 3D model and the floating widget call. `operate()` passes the click to a static
`player_hook`, a Callable the autoload fills in when it enters the tree (assemblies use
`Turnout.player_hook`). With no hook it falls back to the old plain toggle. `player_operable`
still comes first, and ctrl does not get past it.

Code that sets `aspect`, `turnout_position` or `compound_position` directly is not checked. That
is how tests and level scripts arrange a situation. The per-frame replacement still applies to
what they set: a green set over an occupied block goes back on the next physics frame.

`TrainSpawner.is_clear` also refuses a sector that a green signal's block overlaps: that block
has been promised to a train already on its way.

## What the player sees

- **A padlock** on any signal, turnout or assembly widget that a plain click would be refused
  on, expanded or collapsed (`TrackMarkerWidget.locked`). Nothing is drawn on the 3D models, as
  decided, so the turnouts' `LEGS_3D` mode shows no lock. All lock reasons look the same; the
  debug readouts print the reason (`locked OCCUPIED`, ...).
- **The block under the pointer**: hovering a signal's or turnout's widget *or* its 3D model
  draws a solid purple ribbon along the rails (`MarkerOverlay.pointed_subject()`, drawn into
  the internal `BlockHighlight` mesh under the camera). They are drawn through the ground and
  lifted clear of the turnouts' own green and red legs. For a signal it is the signal's block;
  for a turnout or an assembly, its reach.

## Reversing

**`R` (`reverse_train`) is a player key since this step**, on the selected train
(`Train.reverse()`). It reverses the throttle, braking first if the train is moving. A train
backing up is capped at `REVERSE_SPEED_FACTOR` (half) of `max_speed`, whoever reversed it: the
player, or a dead end's `EndBehavior.REVERSE`. Turning round (`F`) stays a debug key.

## Things that look like bugs and are not

- **In the unsignalled demos** (`turnouts.tscn`, `compound_turnouts.tscn`, `structures.tscn`)
  every connected piece of track is one block, so while a train runs there every turnout is
  locked. As decided: hold ctrl, or turn locking off in the signal panel. Tests in those scenes
  turn it off.
- **A red signal next to a green across a diamond shows a padlock** when a train is close to the
  green. Clearing the red would steal that green, and the green is approach-locked.
- **A train held at the next signal keeps its whole block locked**, including points behind it
  that it has already passed. It could still be backed onto them.
- **A tripped train overruns into whatever is beyond the signal**, occupied or not. The
  interlocking keeps trains out of blocks only through signals; a red that came too late is the
  one way past it besides ctrl.
