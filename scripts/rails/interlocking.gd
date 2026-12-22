class_name Interlocking
extends Node
## Keeps two trains out of one block: the blocks themselves, what locks them, and
## the rules a player's click on a signal or a set of points has to pass.
##
## Registered as the [code]Locking[/code] autoload and reached through
## [member instance], so it watches whatever level is running - a test's
## instanced one included - without being authored into any scene. The settings
## are statics: the debug menu's toggles survive a restart.
##
## [b]A block belongs to a signal.[/b] It is the track a train let past that signal
## can reach going its way before the next signal governing the same way, the end
## of the line, or points set against it (an "unconnected turnout"), following the
## points as they are set now. A lone signal therefore bounds blocks for its own
## direction only, and throwing points changes the blocks. Where a block crosses a
## [Crossing], the other rail is in it too, for a fouling length either side.
##
## [b]Locks.[/b] A signal at danger may not be cleared while its block is occupied
## (any part of any train, wrecks included), while it ends at points set against
## it, or while clearing it would put back a green that is approach-locked. Two
## signals whose blocks overlap anywhere - head-on included - are never clear
## together: clearing one puts the other back ("pre-locking"). A green is
## approach-locked, under [constant PutBack.APPROACH_LOCKED], while a train is
## inside its stopping distance of it. A turnout is locked while it lies in a green
## signal's block, while a train stands over its points, or while a train could
## reach it - out along the toe or the leg it is set to - without passing a signal
## that holds trains coming towards it.
##
## [b]Automatic replacement.[/b] Each physics frame, a green signal is put back the
## moment a train's leading end passes it ([member auto_stop_enabled]), and a green
## whose block has a train in it that did not come through it is put back too
## ([member locking_enabled]) - unless the player held ctrl to clear it.
##
## Holding ctrl ([code]override_lock[/code]) gets a click past every lock. Whether it
## also clears a second green into a block, rather than putting the first back, is
## [member ctrl_override].

## Who may put a clear signal back to danger in front of a train.
enum PutBack {
	## Not once a train is inside its stopping distance of it, plus the
	## [constant Train.STOP_SHORT] it stands off by. Before that, it goes back.
	APPROACH_LOCKED,
	## Always: the train brakes harder, or overruns it.
	ALWAYS,
	## Not while any train is running towards it with no other signal between.
	NEVER_WHILE_APPROACHED,
}

## What holding ctrl gets past.
enum CtrlOverride {
	## Every lock, but clearing a signal into a pre-locked block still puts the
	## other green back: one green per block is kept.
	ALL_BUT_STEALING,
	## Every lock, and the other green stays clear too - two greens into a block.
	EVERYTHING,
}

## Why something is locked. What the readouts print.
enum Lock {
	NONE,
	## A train is in the block (a signal), or on or able to reach the points.
	OCCUPIED,
	## The signal's block ends at points set against it.
	UNCONNECTED,
	## A green a train is approaching - the signal itself, or the green clearing
	## this one would have to put back.
	APPROACHED,
	## Points inside a green signal's block.
	PRE_LOCKED,
}

const SIGNAL_GROUP := &"signals"
const TURNOUT_GROUP := &"turnouts"
const COMPOUND_GROUP := &"compound_turnouts"
## How far a block walk may run. Longer than any level; a signal-less loop is
## stopped by [member TrackWalker.Step.looped] long before this.
const BLOCK_REACH := 50000.0
## Two trains on the two rails of a crossing touch until they are this far apart
## square to the track - two half-widths of a car and a little air.
const FOULING_WIDTH := 3.4
## Below this angle the fouling length stops growing: a crossing that shallow is
## not a crossing any level would build.
const _MIN_CROSSING_ANGLE := 10.0
## How far inside a train's end the points have to be before it stands over them.
const UNDER_MARGIN := 0.05
## Added to a train's stopping distance when asking whether it is approaching.
const _APPROACH_MARGIN := 2.0

## Locks, pre-locking and putting back signals into occupied blocks. Off, a signal
## toggles on any click and points throw under anything.
static var locking_enabled := true
## Putting a green back to danger as a train's leading end passes it.
static var auto_stop_enabled := true
static var put_back := PutBack.APPROACH_LOCKED
static var ctrl_override := CtrlOverride.ALL_BUT_STEALING

## The autoload, once it is in the tree.
static var instance: Interlocking

## One signal's block.
class Block:
	var spans: Array[TrackWalker.Span] = []
	## The points set against the block's end, if that is where it ends.
	var unconnected: Turnout

	func overlaps(others: Array[TrackWalker.Span]) -> bool:
		return Interlocking.spans_overlap(spans, others)


## RailSignal -> Block, and Turnout -> Array[Span]: cleared every physics frame and
## whenever points move, a signal changes aspect or a piece of track goes.
var _blocks: Dictionary = {}
var _reaches: Dictionary = {}


func _enter_tree() -> void:
	instance = self
	RailSignal.player_hook = _operate
	Turnout.player_hook = _operate
	# After the trains, so a signal goes back on the frame the nose passes it.
	process_physics_priority = 100
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)


func _exit_tree() -> void:
	if instance == self:
		instance = null
		RailSignal.player_hook = Callable()
		Turnout.player_hook = Callable()
	get_tree().node_added.disconnect(_on_node_added)
	get_tree().node_removed.disconnect(_on_node_removed)


func _physics_process(_delta: float) -> void:
	invalidate()
	_enforce()


## Forgets every block worked out so far.
func invalidate() -> void:
	_blocks.clear()
	_reaches.clear()


#region Blocks
## The block beyond [param rail_signal] in the direction it governs.
func signal_block(rail_signal: RailSignal) -> Block:
	var block: Block = _blocks.get(rail_signal)
	if block != null:
		return block
	block = Block.new()
	if rail_signal.is_usable():
		var walk := TrackWalker.walk(rail_signal.rail, rail_signal.signal_distance(),
				rail_signal.governed_direction(), BLOCK_REACH,
				TrackWalker.OBEY_ALL_SIGNALS, [], true)
		block.spans.append_array(walk.spans)
		block.spans.append_array(_fouling(walk.spans))
		block.unconnected = walk.blocking_turnout
	_blocks[rail_signal] = block
	return block


## Where a train could come onto [param turnout] from without passing a signal:
## out along the toe and along the leg the points are set to, each as far as the
## first signal holding trains coming back towards the points.
func turnout_reach(turnout: Turnout) -> Array[TrackWalker.Span]:
	if _reaches.has(turnout):
		return _reaches[turnout]
	var spans: Array[TrackWalker.Span] = []
	if turnout.is_usable():
		for leg: Turnout.Leg in [Turnout.Leg.TOE, turnout.set_leg()]:
			var exit := turnout.leg_exit(leg)
			spans.append_array(TrackWalker.walk(exit.rail, exit.distance, exit.direction,
					BLOCK_REACH, TrackWalker.OBEY_ALL_SIGNALS, [], true, true).spans)
	_reaches[turnout] = spans
	return spans


## The track the hover highlight draws for [param subject]: a signal's block, or
## the reach of a turnout or of every member of an assembly.
func highlight_spans(subject: Node) -> Array[TrackWalker.Span]:
	var spans: Array[TrackWalker.Span] = []
	var rail_signal := subject as RailSignal
	var compound := subject as CompoundTurnout
	var turnout := subject as Turnout
	if rail_signal != null:
		spans.append_array(signal_block(rail_signal).spans)
	elif compound != null:
		for member in compound.members:
			if member != null:
				spans.append_array(turnout_reach(member))
	elif turnout != null:
		spans.append_array(turnout_reach(turnout))
	return spans


## For every crossing a block passes over, the other rail for a fouling length
## either side of it: a train standing there is touching the block.
static func _fouling(spans: Array[TrackWalker.Span]) -> Array[TrackWalker.Span]:
	var found: Array[TrackWalker.Span] = []
	for span in spans:
		for node in span.rail.attachments():
			var crossing := node as Crossing
			if crossing == null or not crossing.is_usable():
				continue
			var other := crossing.other_rail(span.rail)
			if other == null or other == span.rail:
				continue
			for at in crossing.distances_on(span.rail):
				if not span.covers(span.rail, at):
					continue
				var angle := maxf(crossing.crossing_angle_degrees(), _MIN_CROSSING_ANGLE)
				var reach := FOULING_WIDTH / sin(deg_to_rad(angle))
				for at_other in crossing.distances_on(other):
					found.append(TrackWalker.Span.new(other, other.clamp_distance(at_other - reach),
							other.clamp_distance(at_other + reach)))
	return found


## Whether the two sets of track share more than a point. Strictly: a block ends
## exactly where the next one along begins, at the signal between them, and two
## blocks touching there are consecutive, not overlapping - nor is a train whose
## nose rests exactly on a block's far end inside the next one.
static func spans_overlap(ours: Array[TrackWalker.Span], theirs: Array[TrackWalker.Span]) -> bool:
	for a in ours:
		for b in theirs:
			if (a.rail == b.rail and minf(maxf(a.from, a.to), maxf(b.from, b.to))
					- maxf(minf(a.from, a.to), minf(b.from, b.to)) > TrackWalker.EPSILON):
				return true
	return false
#endregion


#region Trains
func _trains() -> Array[Train]:
	var found: Array[Train] = []
	for node in get_tree().get_nodes_in_group(Train.GROUP):
		var train := node as Train
		if (train != null and not train.is_queued_for_deletion() and train.rail != null
				and train.rail.rail_length() > 0.0):
			found.append(train)
	return found


## The trains with any part of them in [param spans].
func trains_in(spans: Array[TrackWalker.Span]) -> Array[Train]:
	var found: Array[Train] = []
	for train in _trains():
		if spans_overlap(spans, train.occupied_spans()):
			found.append(train)
	return found


## Whether [param train]'s leading end is past [param rail_signal] and the train
## is going the way the signal governs - the train it let in, still on its way
## through. The leading end is half the train the way it is going.
static func is_passing(train: Train, rail_signal: RailSignal) -> bool:
	var at := rail_signal.signal_distance()
	var half := train.half_length()
	var travel := train.travel_direction()
	for end in [1, -1]:
		var walk := TrackWalker.walk(train.rail, train.distance, travel * end, half)
		for span in walk.spans:
			if not span.covers(rail_signal.rail, at) or is_equal_approx(span.to, span.from):
				continue
			if int(signf(span.to - span.from)) * end == rail_signal.governed_direction():
				return true
	return false


## The first signal governing [param train]'s way of travel ahead of its leading
## end, whatever it shows, if it is within [param reach] of it; else null.
static func signal_ahead(train: Train, reach: float) -> RailSignal:
	var half := train.half_length()
	var walk := TrackWalker.walk(train.rail, train.distance, train.travel_direction(),
			half + reach, half, [], true)
	return walk.blocking_signal


## Whether a train is approaching [param rail_signal] closely enough, by
## [member put_back], that it may not be put back.
func is_approach_locked(rail_signal: RailSignal) -> bool:
	if not rail_signal.is_clear() or put_back == PutBack.ALWAYS:
		return false
	for train in _trains():
		if train.derailed:
			continue
		var reach := BLOCK_REACH
		if put_back == PutBack.APPROACH_LOCKED:
			reach = (Train.stopping_distance(train.current_speed, train.service_brake_rate())
					+ Train.STOP_SHORT + _APPROACH_MARGIN)
		if signal_ahead(train, reach) == rail_signal:
			return true
	return false
#endregion


#region Locks
## Why [param rail_signal] may not be changed by a plain click, or
## [constant Lock.NONE].
func signal_lock(rail_signal: RailSignal) -> Lock:
	if not locking_enabled:
		return Lock.NONE
	if rail_signal.is_clear():
		return Lock.APPROACHED if is_approach_locked(rail_signal) else Lock.NONE
	var block := signal_block(rail_signal)
	if not trains_in(block.spans).is_empty():
		return Lock.OCCUPIED
	if block.unconnected != null:
		return Lock.UNCONNECTED
	for rival in rivals(rail_signal):
		if is_approach_locked(rival):
			return Lock.APPROACHED
	return Lock.NONE


## The other signals at clear whose blocks overlap [param rail_signal]'s - the
## ones clearing it puts back.
func rivals(rail_signal: RailSignal) -> Array[RailSignal]:
	var found: Array[RailSignal] = []
	if not locking_enabled:
		return found
	var block := signal_block(rail_signal)
	for other in _signals():
		if other != rail_signal and other.is_clear() and block.overlaps(signal_block(other).spans):
			found.append(other)
	return found


## The greens a click on [param rail_signal] now would put back - none when the
## click would be refused, or would leave them clear. What the overlay marks.
func would_put_back(rail_signal: RailSignal, override := false) -> Array[RailSignal]:
	var none: Array[RailSignal] = []
	if rail_signal.is_clear() or (signal_lock(rail_signal) != Lock.NONE and not override):
		return none
	if override and ctrl_override == CtrlOverride.EVERYTHING:
		return none
	return rivals(rail_signal)


func turnout_lock(turnout: Turnout) -> Lock:
	if not locking_enabled or not turnout.is_usable():
		return Lock.NONE
	var trains := _trains()
	for train in trains:
		if _stands_over(train, turnout):
			return Lock.OCCUPIED
	var reach := turnout_reach(turnout)
	for train in trains:
		if spans_overlap(reach, train.occupied_spans()):
			return Lock.OCCUPIED
	for rail_signal in _signals():
		if rail_signal.is_clear() and _block_covers(signal_block(rail_signal), turnout):
			return Lock.PRE_LOCKED
	return Lock.NONE


## An assembly is as locked as its most locked member.
func compound_lock(compound: CompoundTurnout) -> Lock:
	for member in compound.members:
		if member != null:
			var lock := turnout_lock(member)
			if lock != Lock.NONE:
				return lock
	return Lock.NONE


## The lock on whatever [param subject] is - a signal, a turnout or an assembly.
func lock_of(subject: Node) -> Lock:
	var rail_signal := subject as RailSignal
	if rail_signal != null:
		return signal_lock(rail_signal)
	var compound := subject as CompoundTurnout
	if compound != null:
		return compound_lock(compound)
	var turnout := subject as Turnout
	if turnout != null:
		return compound_lock(turnout.assembly as CompoundTurnout) \
				if turnout.assembly is CompoundTurnout else turnout_lock(turnout)
	return Lock.NONE


## Whether [param train] stands over [param turnout]'s points - not merely with an
## end on them. A train held at points set against it rests with its nose exactly
## there, and throwing them is how the player lets it through; the derailment rule
## draws the same line, 5 cm inside both ends ([constant UNDER_MARGIN]).
static func _stands_over(train: Train, turnout: Turnout) -> bool:
	var half := train.half_length()
	var ends: Array[TrackWalker.Step] = [
		TrackWalker.walk(train.rail, train.distance, train.facing, half),
		TrackWalker.walk(train.rail, train.distance, -train.facing, half),
	]
	for rail: Rail in [turnout.main_rail, turnout.branch_rail]:
		for at in turnout.distances_on(rail):
			if not train.occupies(rail, at):
				continue
			var at_an_end := false
			for end in ends:
				if end.rail == rail and absf(end.distance - at) <= UNDER_MARGIN:
					at_an_end = true
			if not at_an_end:
				return true
	return false


static func _block_covers(block: Block, turnout: Turnout) -> bool:
	var at := turnout.points_distance()
	for span in block.spans:
		if span.covers(turnout.main_rail, at):
			return true
	return false


static func lock_name(lock: Lock) -> String:
	return Lock.keys()[lock]
#endregion


#region The player
## A click on a signal, a turnout or an assembly, from [method RailSignal.operate]
## or [method Turnout.operate].
func _operate(subject: Node) -> void:
	var override := Input.is_action_pressed(&"override_lock")
	var rail_signal := subject as RailSignal
	if rail_signal != null:
		request_signal(rail_signal, override)
		return
	var compound := subject as CompoundTurnout
	if compound != null:
		if override or compound_lock(compound) == Lock.NONE:
			compound.cycle()
		return
	var turnout := subject as Turnout
	if turnout != null and (override or turnout_lock(turnout) == Lock.NONE):
		turnout.throw_points()


## The player asking to change [param rail_signal], with ctrl held when
## [param override]. Returns whether it changed.
func request_signal(rail_signal: RailSignal, override := false) -> bool:
	if not locking_enabled:
		rail_signal.toggle_aspect()
		return true
	if rail_signal.is_clear():
		if is_approach_locked(rail_signal) and not override:
			return false
		rail_signal.aspect = RailSignal.Aspect.DANGER
		return true
	var lock := signal_lock(rail_signal)
	if lock != Lock.NONE and not override:
		return false
	var forced := lock == Lock.OCCUPIED or lock == Lock.UNCONNECTED
	var others := rivals(rail_signal)
	if override and ctrl_override == CtrlOverride.EVERYTHING:
		forced = forced or not others.is_empty()
	else:
		for other in others:
			other.aspect = RailSignal.Aspect.DANGER
	rail_signal.aspect = RailSignal.Aspect.CLEAR
	rail_signal.lock_override = forced
	return true


## The player asking to throw [param turnout] or cycle the assembly it belongs to.
## Returns whether anything moved.
func request_points(subject: Node, override := false) -> bool:
	if lock_of(subject) != Lock.NONE and not override:
		return false
	var compound := subject as CompoundTurnout
	var turnout := subject as Turnout
	if turnout != null and turnout.assembly is CompoundTurnout:
		compound = turnout.assembly as CompoundTurnout
	if compound != null:
		compound.cycle()
	elif turnout != null:
		turnout.throw_points()
	return compound != null or turnout != null
#endregion


#region Every frame
## Puts back the greens nothing should be let past any more.
func _enforce() -> void:
	if not (auto_stop_enabled or locking_enabled):
		return
	for rail_signal in _signals():
		if not rail_signal.is_clear() or not rail_signal.is_usable():
			continue
		var inside := trains_in(signal_block(rail_signal).spans)
		if inside.is_empty():
			continue
		var through := false
		var other_train := false
		for train in inside:
			if is_passing(train, rail_signal):
				through = true
			else:
				other_train = true
		if auto_stop_enabled and through:
			rail_signal.aspect = RailSignal.Aspect.DANGER
			continue
		if through:
			# Its own train is through it: a ctrl-cleared green shields it from
			# trains already inside, not from being put back behind this one.
			rail_signal.lock_override = false
		if locking_enabled and other_train and not rail_signal.lock_override:
			rail_signal.aspect = RailSignal.Aspect.DANGER


func _signals() -> Array[RailSignal]:
	var found: Array[RailSignal] = []
	for node in get_tree().get_nodes_in_group(SIGNAL_GROUP):
		var rail_signal := node as RailSignal
		if rail_signal != null:
			found.append(rail_signal)
	return found


func _on_node_added(node: Node) -> void:
	var turnout := node as Turnout
	if turnout != null and not turnout.position_changed.is_connected(invalidate):
		turnout.position_changed.connect(invalidate)


func _on_node_removed(node: Node) -> void:
	if node is Turnout or node is RailSignal or node is Rail or node is Crossing:
		invalidate()
#endregion
