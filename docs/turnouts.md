# Turnouts

How the points work: the three legs, the passage rule, what is authored and what is derived,
and how a turnout is presented. Level-authoring steps are in
[level_authoring.md](level_authoring.md); the floating widget that sits over a turnout is in
[ui.md](ui.md). Engine traps that bite while working on this are in
[track-network.md](../.claude/rules/track-network.md) — the turnout ones are that a rail distance exactly at the points is
ambiguous, and that a correctly aligned branch leaves *tangent* so the tangents cannot tell the
legs apart.


A `Turnout` lives at `main_distance` along `main_rail`, which runs straight through it, and
welds one end of `branch_rail` to that point. Three legs:

- **toe** — the main rail on the side the points face,
- **through** — the main rail carrying on past the points,
- **diverging** — the branch rail leaving the points.

`diverge_towards` (`RAIL_START` / `RAIL_END`) says which way along the main rail the diverging
move leads, and so which main-rail leg is the toe. Passage:

| arriving on | normal | reverse |
| --- | --- | --- |
| toe (facing move) | on down the main rail | switched onto the branch |
| through (trailing) | on to the toe | **refused** |
| diverging (trailing) | **refused** | on to the toe |

A refused train **is not braked for the points: it runs into them and derails there**
([trains.md](trains.md)). Only signals stop trains; protecting points set against a train is what a
red in front of them is for. The one exception is a train that starts standing with its nose on the
points: it can only creep up to them, so it holds with its throttle open
(`Train.blocking_turnout`) and goes the instant they are thrown.

**`TrackWalker` replaces arithmetic on `Train.distance`.** Everything the train does is "move
this far from here", and plain addition stops at a rail's own ends — exactly what turnouts exist
to get past. So both driving and placing every car go through `TrackWalker.walk()`, which
crosses every turnout on the way that admits the move. Two consequences fall out for free: a
train straddling the points has cars on both rails, the one across them drawn as the chord
between its two ends, and a train is refused the moment its **leading end** touches the points
rather than when its middle does (it looks ahead from its leading end to find the obstruction,
then moves the centre no further than that allows).

The interlocking's blocks are the same walk with the length turned up ([blocks.md](blocks.md)).

**Explicit vs. derived level data.** `diverge_towards` and `branch_end` are authored by hand.
Which *side* the branch leaves on is not: `branch_side()` reads it off the curves, which is what
lets one script be a left-hand turnout, a right-hand one, a turnout on a curve or a symmetric Y.

**Points thrown under a train derail it** (step 5). "Under" means more than 5 cm inside both of
its ends: a train held at the points stands with its leading end on them, and throwing them is how
the player lets it through. The interlocking locks points a train stands over or can reach, so
only a ctrl-click can ([blocks.md](blocks.md)).

`Turnout.throw_points()` is the single entry point for throwing, whoever throws it, and
`position_changed` fires whenever the points move. A compound assembly — three-way, crossover,
double crossover — is a group of these driven through that entry point; see
[compound_turnouts.md](compound_turnouts.md). A member of one draws no legs of its own and gets no
widget: its `assembly` does both for all of its members at once.

**How a turnout is presented is not settled**, so the candidates are in and the turnout panel's
**overlay row** cycles them (`MarkerOverlay.Mode`):

| mode | on the track | floating |
| --- | --- | --- |
| `LEGS_3D` | coloured legs | — |
| `LEGS_AND_SCHEMATIC` | coloured legs | miniature of the real layout |
| `SCHEMATIC_ONLY` | — | miniature only |

A fourth, `LEGS_AND_BADGE` — the legs plus a name and `N`/`R` pill instead of the miniature — was
tried and dropped: it did not work.

What is written under the miniature is a second open question, cycled by the panel's
**schematic text row** (`MarkerOverlay.turnout_caption`, a `SchematicMarkerWidget.Caption`): `NO_TEXT`,
`TURNOUT_NAME`, `TURNOUT_POSITION` (`NORMAL`/`REVERSE`) or `ALL`. `NO_TEXT` is the default
since step 8. The position is
drawn in the widget's accent colour — white for normal, orange for reverse — and the widget is
sized for `REVERSE` whatever the points are set to, so throwing them does not make it jump.
With `NO_TEXT` the widget drops the caption's strip and is just the miniature.

The 3D legs are stubs sampled along the real rails, so they curve with the track: the toe and
the set route in green, the dead leg in red with a cross on its end. The minimal box marker (a
post and a banner that swings onto the set route) is the turnout's *model*, not overlay, and
stays in every mode — it also carries the click collider. **Left click is the only way to throw
a turnout**: the marker, or the floating widget over it. There is no keyboard path and there
should not be one — see [the debug HUD](ui.md#the-debug-hud).

