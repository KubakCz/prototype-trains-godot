extends BlocksDemoCase
## Step 10's block locking on [code]scenes/testing/blocks.tscn[/code]: what a
## signal's block is, what locks a signal and a set of points against a plain
## click, ctrl getting past it, one green per block, approach locking and its
## three policies, the automatic replacement of a green behind a train, the
## spawner keeping out of a promised block, and the padlock, the hover look and
## the purple block drawn by the overlay.
##
## The player's click is [method RailSignal.operate] / [method Turnout.operate] /
## [method CompoundTurnout.operate] - what the widgets and the 3D models call - with
## ctrl read off the [code]override_lock[/code] action, so ctrl is pressed here with
## [method Input.action_press]. [method Interlocking.request_signal] and
## [method Interlocking.request_points] are the same rule with ctrl as a parameter.
## The clicks through the real input path are in block_click_test.gd.

const DANGER := RailSignal.Aspect.DANGER
const CLEAR := RailSignal.Aspect.CLEAR
const Lock := Interlocking.Lock

## Where the siding's curve has left the south main by more than a car's width.
const SIDING_TAIL_X := 160.0

#region Blocks
func test_a_block_runs_to_the_next_signal_governing_the_same_way() -> void:
	var block := locking().signal_block(sig("North-170East"))
	note(describe(block))
	assert_true(covers(block.spans, north, at_x(-150.0)), "the block starts at the signal at x -170")
	assert_true(covers(block.spans, north, at_x(-70.0)), "and runs east past the scissors")
	assert_false(covers(block.spans, north, at_x(-50.0)),
			"and ends at North-60East, the next eastbound signal")
	assert_false(covers(block.spans, north, at_x(-180.0)), "nothing behind the signal is in it")
	assert_null(block.unconnected, "a block ending at a signal ends at no points")
	var back := locking().signal_block(sig("North-60West"))
	note(describe(back))
	assert_true(covers(back.spans, north, at_x(-100.0)), "the westbound block runs back west")
	assert_false(covers(back.spans, north, at_x(-180.0)),
			"as far as North-170West, the next westbound signal")
	assert_false(covers(back.spans, north, at_x(-50.0)), "and not east of its own signal")


## The lone signal at x 40 governs eastbound trains only, so it splits the south
## main into two blocks going east and leaves it one going west.
func test_a_lone_signal_bounds_blocks_for_its_own_direction_only() -> void:
	var lone := sig("SouthLoneEast")
	var east_before := locking().signal_block(sig("South-60East"))
	var east_after := locking().signal_block(lone)
	var west := locking().signal_block(sig("South90West"))
	note("South-60East %s" % describe(east_before))
	note("SouthLoneEast %s" % describe(east_after))
	note("South90West %s" % describe(west))
	assert_true(covers(east_before.spans, south, at_x(30.0)),
			"the eastbound block from x -60 reaches up to the lone signal")
	assert_false(covers(east_before.spans, south, at_x(50.0)), "and ends there")
	assert_true(covers(east_after.spans, south, at_x(50.0)),
			"the lone signal's own block carries on east")
	assert_false(covers(east_after.spans, south, at_x(30.0)), "and holds nothing behind it")
	assert_false(covers(east_before.spans, south, at_x(80.0)),
			"the two eastbound blocks are separate")
	assert_true(covers(west.spans, south, at_x(80.0)) and covers(west.spans, south, at_x(0.0))
			and covers(west.spans, south, at_x(-50.0)),
			"the westbound block from x 90 runs straight past the lone signal to x -60")
	assert_false(covers(west.spans, south, at_x(-70.0)), "and stops at South-60West")


func test_a_block_ending_at_points_set_against_it_is_unconnected() -> void:
	var exit := sig("SidingExit")
	assert_eq(siding_points.turnout_position, Turnout.Position.NORMAL, "the siding points start normal")
	var block := locking().signal_block(exit)
	note(describe(block))
	assert_eq(block.unconnected, siding_points, "the siding exit's block ends at the points set against it")
	assert_eq(locking().signal_lock(exit), Lock.UNCONNECTED, "so the exit signal is locked")
	exit.operate()
	assert_eq(exit.aspect, DANGER, "and a plain click leaves it at danger")

	siding_points.turnout_position = Turnout.Position.REVERSE
	block = locking().signal_block(exit)
	note("points reverse: %s" % describe(block))
	assert_null(block.unconnected, "with the points thrown the block is connected")
	assert_true(covers(block.spans, south, at_x(100.0)),
			"and runs out onto the south main going west")
	assert_false(covers(block.spans, south, at_x(80.0)), "up to South90West")
	assert_eq(locking().signal_lock(exit), Lock.NONE, "the exit signal is free")
	exit.operate()
	assert_eq(exit.aspect, CLEAR, "and a click clears it")


func test_throwing_points_changes_the_block() -> void:
	var approach := sig("South90East")
	var normal := locking().signal_block(approach)
	note("normal: %s" % describe(normal))
	assert_true(covers(normal.spans, south, at_x(150.0)), "set normal, the block carries on along the main")
	assert_false(covers(normal.spans, siding, 6.0), "and leaves the siding out")
	siding_points.turnout_position = Turnout.Position.REVERSE
	var reverse := locking().signal_block(approach)
	note("reverse: %s" % describe(reverse))
	assert_true(covers(reverse.spans, siding, 6.0), "set reverse, it turns into the siding")
	assert_false(covers(reverse.spans, siding, sig("SidingEntry").signal_distance() + 8.0),
			"as far as SidingEntry")
	assert_false(covers(reverse.spans, south, at_x(150.0)), "and the main beyond the points is out of it")


## The diagonal crosses both mains on the level: a train standing on the main at
## the diamond is fouling the diagonal's block, and the blocks either side meet.
func test_a_block_over_a_crossing_takes_in_the_other_rail() -> void:
	var down := sig("Diagonal45South")
	var block := locking().signal_block(down)
	note(describe(block))
	var at_north := diamond_north.distances_on(north)[0]
	var at_south := diamond_south.distances_on(south)[0]
	assert_true(covers(block.spans, north, at_north), "the diagonal's block takes in the north main at the diamond")
	assert_true(covers(block.spans, south, at_south), "and the south main at the other")
	assert_false(covers(block.spans, north, at_north + 15.0), "for a fouling length only, not the whole main")
	assert_true(block.overlaps(locking().signal_block(sig("North180East")).spans),
			"so it overlaps the north main's block over the diamond")

	park(diagonal_train, north, at_north + 2.0, 1)
	await physics_frames(2)
	assert_eq(locking().signal_lock(down), Lock.OCCUPIED,
			"a train on the north main over the diamond occupies the diagonal's block")
	park(diagonal_train, north, at_x(300.0), 1)
	await physics_frames(2)
	assert_eq(locking().signal_lock(down), Lock.NONE, "one well away from the diamond does not")


## The scissors set straight is two parallel blocks; set across, its two crossing
## roads foul each other and it is one.
func test_the_scissors_is_two_blocks_straight_and_one_across() -> void:
	var north_in := sig("North-170East")
	var south_in := sig("South-170East")
	assert_eq(scissors.position_label(scissors.compound_position), "PARALLEL", "the scissors starts straight")
	assert_false(locking().signal_block(north_in).overlaps(locking().signal_block(south_in).spans),
			"set straight the two mains' blocks do not overlap")
	assert_true(locking().request_signal(north_in), "the north main clears")
	assert_true(locking().request_signal(south_in), "the south main clears")
	assert_true(north_in.is_clear() and south_in.is_clear(), "and both stay clear together")

	north_in.aspect = DANGER
	south_in.aspect = DANGER
	scissors.compound_position = 1
	var across := locking().signal_block(north_in)
	note("across: %s" % describe(across))
	assert_true(covers(across.spans, south, at_x(-70.0)), "set across, the north entry's block runs onto the south main")
	assert_true(across.overlaps(locking().signal_block(south_in).spans),
			"and overlaps the south entry's block")
	assert_true(locking().request_signal(north_in), "the north entry clears")
	assert_true(locking().request_signal(south_in), "the south entry clears into the same block")
	assert_true(south_in.is_clear(), "the south entry is clear")
	assert_eq(north_in.aspect, DANGER, "and the north entry has been put back")
#endregion


#region Signals
func test_a_signal_will_not_clear_into_an_occupied_block() -> void:
	var entry := sig("North-170East")
	park(diagonal_train, north, at_x(-100.0), 1)
	await physics_frames(2)
	assert_eq(locking().signal_lock(entry), Lock.OCCUPIED, "a train standing in the block locks the signal")
	entry.operate()
	assert_eq(entry.aspect, DANGER, "a plain click leaves it at danger")
	assert_false(locking().request_signal(entry), "the request is refused")

	park(diagonal_train, north, at_x(-60.0) + 2.0, 1)
	await physics_frames(2)
	assert_eq(locking().signal_lock(entry), Lock.OCCUPIED,
			"a train with its tail just inside the block's end still occupies it")


func test_a_wreck_occupies_a_block() -> void:
	var entry := sig("North-170East")
	park(diagonal_train, north, at_x(-100.0), 1)
	diagonal_train.derail("test")
	await physics_frames(2)
	assert_true(diagonal_train.derailed, "the train is a wreck")
	assert_eq(locking().signal_lock(entry), Lock.OCCUPIED, "a wreck in the block locks the signal")
	entry.operate()
	assert_eq(entry.aspect, DANGER, "and a plain click leaves it at danger")


func test_ctrl_clears_into_an_occupied_block_and_it_stays_clear() -> void:
	var entry := sig("North-170East")
	park(diagonal_train, north, at_x(-100.0), 1)
	diagonal_train.derail("test")
	await physics_frames(2)
	Input.action_press(&"override_lock")
	entry.operate()
	Input.action_release(&"override_lock")
	assert_eq(entry.aspect, CLEAR, "ctrl clears the signal past the occupied lock")
	assert_true(entry.lock_override, "and marks it as cleared past a lock")
	await physics_frames(30)
	assert_eq(entry.aspect, CLEAR, "the occupied block does not put it back")


func test_ctrl_clears_against_unconnected_points() -> void:
	var exit := sig("SidingExit")
	assert_true(locking().request_signal(exit, true), "ctrl clears the signal facing points set against it")
	assert_eq(exit.aspect, CLEAR, "it shows clear")
	assert_true(exit.lock_override, "marked as cleared past a lock")


func test_a_green_cleared_past_a_lock_still_drops_behind_a_passing_train() -> void:
	var entry := sig("North-60East")
	park(diagonal_train, north, at_x(-20.0), 1)
	diagonal_train.derail("test")
	await physics_frames(2)
	assert_true(locking().request_signal(entry, true), "ctrl clears the signal into the wreck's block")
	place_nose(siding_train, north, entry.signal_distance(), 1, 6.0, 6.0)
	var passed := await drive_until(func() -> bool: return nose_past(siding_train, entry.signal_distance(), 1) > 1.0, 600)
	assert_true(passed, "a train runs past it")
	await physics_frames(1)
	assert_eq(entry.aspect, DANGER, "auto stop puts it back all the same")


## Head on: the westbound block from x -60 is the eastbound one from x -170 the
## other way round.
func test_clearing_into_a_pre_locked_block_puts_the_other_green_back() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	assert_eq(east.aspect, CLEAR, "the eastbound entry clears")
	assert_eq(locking().rivals(west), [east] as Array[RailSignal],
			"it is the westbound entry's one rival")
	west.operate()
	assert_eq(west.aspect, CLEAR, "the westbound entry clears into the same block")
	assert_eq(east.aspect, DANGER, "and the eastbound one has been put back")


## One block ends where the next begins, at the signal between them. Touching at
## that one point is not overlapping: a line of signals is a line of greens.
func test_consecutive_blocks_are_not_rivals() -> void:
	var first := sig("North-170East")
	var second := sig("North-60East")
	first.operate()
	assert_eq(locking().rivals(second), [] as Array[RailSignal],
			"the green behind it is no rival of the next signal along")
	second.operate()
	assert_true(first.is_clear() and second.is_clear(), "two signals in a row on the north main both clear")
	var before := sig("South-60East")
	var lone := sig("SouthLoneEast")
	lone.operate()
	before.operate()
	assert_true(before.is_clear() and lone.is_clear(),
			"and so do the two either side of the lone signal's block boundary")


func test_ctrl_still_steals_by_default() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	Input.action_press(&"override_lock")
	west.operate()
	Input.action_release(&"override_lock")
	assert_eq(west.aspect, CLEAR, "ctrl clears the westbound entry")
	assert_eq(east.aspect, DANGER, "and under ALL_BUT_STEALING the eastbound one still goes back")


func test_ctrl_under_everything_leaves_two_greens() -> void:
	Interlocking.ctrl_override = Interlocking.CtrlOverride.EVERYTHING
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	west.operate()
	assert_eq(east.aspect, DANGER, "a plain click still steals under EVERYTHING")
	east.operate()
	Input.action_press(&"override_lock")
	west.operate()
	Input.action_release(&"override_lock")
	assert_true(east.is_clear() and west.is_clear(), "a ctrl click leaves both greens into the block")
#endregion


#region Approach locking
## The reach a train asks about: its stopping distance at service braking, the
## distance it stands off by and the margin.
func _approach_reach(train: Train, speed: float) -> float:
	return Train.stopping_distance(speed, train.service_brake_rate()) + Train.STOP_SHORT + 2.0


func test_a_green_with_a_train_inside_its_stopping_distance_will_not_go_back() -> void:
	var entry := sig("North-170East")
	entry.operate()
	var reach := _approach_reach(siding_train, 6.0)
	place_nose(siding_train, north, entry.signal_distance(), 1, reach * 0.5, 6.0)
	note("reach %.1f m, %s" % [reach, state(siding_train)])
	assert_true(locking().is_approach_locked(entry), "the green is approach-locked")
	assert_eq(locking().signal_lock(entry), Lock.APPROACHED, "and reads APPROACHED")
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "a plain click does not put it back")
	Input.action_press(&"override_lock")
	entry.operate()
	Input.action_release(&"override_lock")
	assert_eq(entry.aspect, DANGER, "a ctrl click does")


func test_a_green_with_the_train_still_far_off_goes_back() -> void:
	var entry := sig("North-170East")
	entry.operate()
	var reach := _approach_reach(siding_train, 6.0)
	place_nose(siding_train, north, entry.signal_distance(), 1, reach + 10.0, 6.0)
	assert_false(locking().is_approach_locked(entry), "a train beyond its stopping distance does not lock it")
	entry.operate()
	assert_eq(entry.aspect, DANGER, "and a click puts it back")


func test_a_steal_is_refused_while_the_green_is_approached() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	var reach := _approach_reach(siding_train, 6.0)
	place_nose(siding_train, north, east.signal_distance(), 1, reach * 0.5, 6.0)
	assert_eq(locking().signal_lock(west), Lock.APPROACHED,
			"the westbound entry is locked by the approached green it would put back")
	west.operate()
	assert_eq(west.aspect, DANGER, "a plain click leaves it at danger")
	assert_eq(east.aspect, CLEAR, "and the approached green stays clear")
	Input.action_press(&"override_lock")
	west.operate()
	Input.action_release(&"override_lock")
	assert_eq(west.aspect, CLEAR, "ctrl clears it")
	assert_eq(east.aspect, DANGER, "and still puts the other green back by default")


func test_put_back_always_ignores_an_approaching_train() -> void:
	Interlocking.put_back = Interlocking.PutBack.ALWAYS
	var entry := sig("North-170East")
	entry.operate()
	place_nose(siding_train, north, entry.signal_distance(), 1, 5.0, 6.0)
	assert_false(locking().is_approach_locked(entry), "nothing is approach-locked under ALWAYS")
	entry.operate()
	assert_eq(entry.aspect, DANGER, "the green goes back in front of the train")


func test_never_while_approached_refuses_with_a_train_far_off() -> void:
	Interlocking.put_back = Interlocking.PutBack.NEVER_WHILE_APPROACHED
	var entry := sig("North-60East")
	entry.operate()
	# 100 m short, at a walking pace: far outside its stopping distance.
	place_nose(siding_train, north, entry.signal_distance(), 1, 100.0, 2.0)
	assert_true(locking().is_approach_locked(entry),
			"a train running towards the green with no signal between locks it")
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "and a plain click does not put it back")
	Interlocking.put_back = Interlocking.PutBack.APPROACH_LOCKED
	assert_false(locking().is_approach_locked(entry), "the same train does not lock it under APPROACH_LOCKED")


func test_never_while_approached_ignores_a_train_behind_another_signal() -> void:
	Interlocking.put_back = Interlocking.PutBack.NEVER_WHILE_APPROACHED
	var entry := sig("North-60East")
	entry.operate()
	# Short of North-170East, which stands between it and the green.
	place_nose(siding_train, north, sig("North-170East").signal_distance(), 1, 20.0, 2.0)
	assert_false(locking().is_approach_locked(entry), "a train with a signal between it and the green does not lock it")
	entry.operate()
	assert_eq(entry.aspect, DANGER, "and a click puts it back")


func test_a_train_going_away_does_not_approach_a_green() -> void:
	var entry := sig("North-170East")
	entry.operate()
	# Close behind the signal but heading west, away from it.
	place_nose(siding_train, north, entry.signal_distance() - 30.0, -1, 0.0, 6.0)
	assert_false(locking().is_approach_locked(entry), "a train running away from the green does not lock it")
#endregion


#region Turnouts
func test_points_inside_a_green_block_are_locked() -> void:
	var approach := sig("South90East")
	approach.operate()
	assert_eq(approach.aspect, CLEAR, "the signal before the siding points clears")
	assert_eq(locking().turnout_lock(siding_points), Lock.PRE_LOCKED, "the points in its block are locked")
	siding_points.operate()
	assert_eq(siding_points.turnout_position, Turnout.Position.NORMAL, "a plain click does not throw them")
	Input.action_press(&"override_lock")
	siding_points.operate()
	Input.action_release(&"override_lock")
	assert_eq(siding_points.turnout_position, Turnout.Position.REVERSE, "a ctrl click does")


func test_points_under_a_train_are_locked() -> void:
	park(siding_train, south, siding_points.points_distance(), 1)
	await physics_frames(2)
	assert_eq(locking().turnout_lock(siding_points), Lock.OCCUPIED, "points with a train over them are locked")
	siding_points.operate()
	assert_eq(siding_points.turnout_position, Turnout.Position.NORMAL, "and a plain click does not throw them")


## Between the points at x 120 and the signals holding trains coming towards them
## - South90East to the west, South160West to the east - a train could reach them
## unchecked.
func test_points_a_train_could_reach_unchecked_are_locked() -> void:
	var reach := locking().turnout_reach(siding_points)
	note("reach: %d spans" % reach.size())
	assert_true(covers(reach, south, at_x(100.0)), "the reach runs out along the toe")
	assert_false(covers(reach, south, at_x(80.0)), "as far as South90East")
	assert_true(covers(reach, south, at_x(150.0)), "and along the through leg")
	assert_false(covers(reach, south, at_x(170.0)), "as far as South160West")
	assert_false(covers(reach, siding, 6.0), "not up the leg the points are not set to")

	park(siding_train, south, at_x(145.0), 1)
	await physics_frames(2)
	assert_eq(locking().turnout_lock(siding_points), Lock.OCCUPIED,
			"a train between the points and the next signal locks them")
	park(siding_train, south, at_x(105.0), -1)
	await physics_frames(2)
	assert_eq(locking().turnout_lock(siding_points), Lock.OCCUPIED, "and one on the toe side")
	park(siding_train, south, at_x(200.0), 1)
	await physics_frames(2)
	assert_eq(locking().turnout_lock(siding_points), Lock.NONE, "one beyond the signal does not")
	assert_true(locking().request_points(siding_points), "and the points throw")
	assert_eq(siding_points.turnout_position, Turnout.Position.REVERSE, "they are reverse")
	assert_true(covers(locking().turnout_reach(siding_points), siding, 6.0),
			"thrown, the reach runs up the siding")
	assert_false(covers(locking().turnout_reach(siding_points), siding, sig("SidingExit").signal_distance() + 8.0),
			"as far as SidingExit, which holds trains coming out")


func test_a_whole_assembly_is_locked_by_one_member() -> void:
	park(siding_train, north, at_x(-140.0), 1)
	await physics_frames(2)
	assert_ne(locking().compound_lock(scissors), Lock.NONE,
			"a train between North-170East and the scissors locks the assembly")
	scissors.operate()
	assert_eq(scissors.compound_position, 0, "a plain click on it does not cycle it")
	var south_east: Turnout = scissors.get_node("SouthEast")
	assert_ne(locking().lock_of(south_east), Lock.NONE, "a member the train cannot reach is locked with it")
	assert_false(locking().request_points(south_east), "and refuses the player too")
	Input.action_press(&"override_lock")
	scissors.operate()
	Input.action_release(&"override_lock")
	assert_eq(scissors.compound_position, 1, "a ctrl click cycles it")


func test_a_green_over_the_scissors_locks_it() -> void:
	sig("South-170East").operate()
	assert_eq(locking().compound_lock(scissors), Lock.PRE_LOCKED, "the scissors in a green's block is locked")
	assert_false(locking().request_points(scissors), "and refuses a throw")
#endregion


#region Automatic replacement
func _run_through(entry: RailSignal) -> Dictionary:
	place_nose(siding_train, north, entry.signal_distance(), 1, 8.0, 6.0)
	var at := entry.signal_distance()
	var seen := {"nose": NAN, "tail": NAN}
	var dropped := await drive_until(func() -> bool: return not entry.is_clear(), 300)
	if dropped:
		seen = {"nose": nose_past(siding_train, at, 1), "tail": tail_past(siding_train, at, 1)}
	note("%s: %s, nose %.2f m past, tail %.2f m past" % [entry.name,
			"put back" if dropped else "still clear", seen["nose"], seen["tail"]])
	return seen


func test_auto_stop_puts_a_green_back_as_the_nose_passes() -> void:
	var entry := sig("North-60East")
	entry.operate()
	var seen := await _run_through(entry)
	if not assert_false(is_nan(seen["nose"]), "the signal goes back once the train reaches it"):
		return
	assert_between(seen["nose"], 0.0, 1.0, "the moment the nose passes it")
	assert_less(seen["tail"], 0.0, "with the rest of the train still short of it")
	assert_greater(siding_train.current_speed, 0.0, "and the train carries on")


## The everyday case: a train held at a red, the red cleared, the train pulling
## away from a stand. The green goes back as its nose passes, and the train it
## let past must not take that red for one it has overrun.
func test_a_train_let_away_from_a_red_is_not_tripped_by_the_auto_stop() -> void:
	var entry := sig("North-60East")
	place_nose(north_train, north, entry.signal_distance(), 1, 30.0, 6.0)
	var held := await drive_until(func() -> bool: return north_train.blocking_signal == entry, 1200)
	if not assert_true(held, "the train comes to a stand at the red"):
		return
	note("held: %s, nose %.2f m short" % [state(north_train), -nose_past(north_train, entry.signal_distance(), 1)])
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "the signal clears in front of it")
	var tripped := false
	for _i in 900:
		await physics_frames(1)
		tripped = tripped or north_train.tripped
	note("after: %s, entry %s" % [state(north_train), "clear" if entry.is_clear() else "danger"])
	assert_false(tripped, "the train it let past is never tripped by it going back")
	assert_eq(entry.aspect, DANGER, "the signal is back at danger behind it")
	assert_greater(tail_past(north_train, entry.signal_distance(), 1), 0.0, "and the train is wholly past it")


## The same, whatever the frame phase: a frame whose move leaves the nose exactly
## on the green, a hair short of it, or a few millimetres past it. Exactly on it is
## what spawner_test's "allowed again once past" once hit - the express pulling away
## from its entry signal ended a frame with its nose at 0.0000 m, the green went back
## that frame, and the train tripped on the red it was standing on. Whatever the
## phase, the train the green let through must not be tripped by it going back.
func test_a_nose_ending_a_frame_on_the_signal_is_not_tripped() -> void:
	var entry := sig("North-60East")
	var speed := north_train.max_speed
	# One physics frame's travel at a steady top speed: the delta is 1/60 s however
	# fast the runner drives the clock.
	var step := speed * Engine.time_scale / Engine.physics_ticks_per_second
	for offset: float in [0.0005, 0.0, -0.0005, -0.0015, -0.003, -0.005]:
		entry.aspect = CLEAR
		north_train.tripped = false
		north_train._excused.clear()
		place_nose(north_train, north, entry.signal_distance(), 1, step + offset, speed)
		await physics_frames(1)
		var nose := nose_past(north_train, entry.signal_distance(), 1)
		var after_frame := entry.aspect
		var tripped := false
		for _i in 60:
			await physics_frames(1)
			tripped = tripped or north_train.tripped
		note("nose %+.4f m past after the frame, entry %s; then %s" % [nose,
				"clear" if after_frame == CLEAR else "danger", state(north_train)])
		if nose < 0.0:
			assert_eq(after_frame, CLEAR, "a green stays clear while the nose is %.4f m short of it" % -nose)
		assert_false(tripped, "the train the green let through is not tripped (nose %+.4f m past)" % nose)


func test_without_auto_stop_the_green_goes_back_once_the_train_is_past() -> void:
	Interlocking.auto_stop_enabled = false
	var entry := sig("North-60East")
	entry.operate()
	var seen := await _run_through(entry)
	if not assert_false(is_nan(seen["nose"]), "the signal goes back"):
		return
	assert_between(seen["tail"], 0.0, 1.0, "once the tail has passed it, not before")


func test_with_both_off_the_green_stays() -> void:
	Interlocking.auto_stop_enabled = false
	Interlocking.locking_enabled = false
	var entry := sig("North-60East")
	entry.operate()
	await _run_through(entry)
	assert_eq(entry.aspect, CLEAR, "the green stays clear behind the train")


func test_auto_stop_works_with_locking_off() -> void:
	Interlocking.locking_enabled = false
	var entry := sig("North-60East")
	entry.operate()
	var seen := await _run_through(entry)
	if not assert_false(is_nan(seen["nose"]), "the signal goes back"):
		return
	assert_between(seen["nose"], 0.0, 1.0, "as the nose passes it")


func test_a_train_entering_a_green_block_from_elsewhere_puts_it_back() -> void:
	var entry := sig("North-60East")
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "the signal clears into an empty block")
	# A wreck put into the block afterwards, not through the signal.
	park(diagonal_train, north, at_x(0.0), 1)
	await physics_frames(3)
	assert_eq(entry.aspect, DANGER, "a train in the block that did not come through it puts it back")


## The other way: a westbound train in the eastbound block is not passing it.
func test_a_train_going_the_other_way_puts_a_green_back() -> void:
	var entry := sig("North-170East")
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "the signal clears into an empty block")
	# Inside the block, 30 m beyond the signal, running west towards it.
	siding_train.rail = north
	siding_train.distance = entry.signal_distance() + 30.0
	siding_train.facing = -1
	siding_train.throttle = 1
	siding_train.roll(4.0)
	await physics_frames(3)
	note(state(siding_train))
	assert_eq(entry.aspect, DANGER, "a westbound train inside the eastbound block puts the green back")
#endregion


#region Locking off
func test_locking_off_is_plain_toggling() -> void:
	Interlocking.locking_enabled = false
	var entry := sig("North-170East")
	park(diagonal_train, north, at_x(-100.0), 1)
	await physics_frames(2)
	assert_eq(locking().lock_of(entry), Lock.NONE, "an occupied block is no lock")
	entry.operate()
	assert_eq(entry.aspect, CLEAR, "a click clears the signal")
	var west := sig("North-60West")
	west.operate()
	assert_true(entry.is_clear() and west.is_clear(), "and a second green into the block steals nothing")
	park(siding_train, south, siding_points.points_distance(), 1)
	await physics_frames(2)
	assert_eq(locking().lock_of(siding_points), Lock.NONE, "points under a train are not locked")
	siding_points.operate()
	assert_eq(siding_points.turnout_position, Turnout.Position.REVERSE, "and throw on a click")
	sig("SidingExit").operate()
	assert_eq(sig("SidingExit").aspect, CLEAR, "a signal at points set against it clears")
#endregion


#region The spawner
func _spawner() -> TrainSpawner:
	var spawner := TrainSpawner.new()
	spawner.initial_trains = 0
	spawner.process_mode = Node.PROCESS_MODE_DISABLED
	demo.add_child(spawner)
	return spawner


func test_the_spawner_keeps_out_of_a_green_block() -> void:
	var spawner := _spawner()
	var at := at_x(-110.0)
	assert_true(spawner.is_clear(north, at, 1, 20.0), "an empty sector with every signal at danger is clear")
	var west := sig("North-60West")
	west.operate()
	assert_eq(west.aspect, CLEAR, "the westbound entry clears")
	assert_false(spawner.is_clear(north, at, 1, 20.0), "a sector the green's block overlaps is refused")
	assert_true(spawner.is_clear(south, at, 1, 20.0), "the other main beside it is not")
	Interlocking.locking_enabled = false
	assert_true(spawner.is_clear(north, at, 1, 20.0), "with locking off the green keeps nobody out")
#endregion


#region Reverse
func test_a_backing_train_runs_at_half_speed() -> void:
	Interlocking.locking_enabled = false
	Interlocking.auto_stop_enabled = false
	for rail_signal in rail_signals():
		rail_signal.aspect = CLEAR
	park(north_train, north, at_x(280.0), 1)
	await physics_frames(2)
	assert_eq(north_train.top_speed(), north_train.max_speed, "nose first, the top speed is max_speed")
	north_train.reverse()
	assert_eq(north_train.throttle, -1, "reverse on a standing train backs it up")
	await physics_frames(2)
	assert_near(north_train.top_speed(), north_train.max_speed * Train.REVERSE_SPEED_FACTOR, 0.001,
			"backing, the top speed is half of it")
	var fastest := 0.0
	for _i in 1500:
		await physics_frames(1)
		fastest = maxf(fastest, north_train.current_speed)
	note("max_speed %.1f, fastest backing %.2f, %s" % [north_train.max_speed, fastest, state(north_train)])
	assert_less(fastest, north_train.max_speed * 0.5 + 0.01, "it never backs faster than half its top speed")
	assert_greater(fastest, north_train.max_speed * 0.45, "but gets up to it")


func test_r_reverses_the_selected_train_once() -> void:
	(demo.get_node("DebugUi/Panels") as DebugColumn).shown = true
	for panel in demo.get_node("DebugUi/Panels").get_children():
		if panel is DebugPanel:
			(panel as DebugPanel).expanded = true
	# Mid-line, so neither way runs it into a buffer stop (which would turn its
	# throttle round on its own) while the keys go in.
	Interlocking.locking_enabled = false
	park(south_train, south, at_x(0.0), 1)
	south_train.select()
	await _press(KEY_R)
	assert_eq(south_train.throttle, -1, "R backs the selected train up, once")
	await _press(KEY_R)
	assert_eq(south_train.throttle, 1, "and R again turns its throttle back round")
	south_train.throttle = 0
	Train.clear_selection()
	await _press(KEY_R)
	assert_eq(south_train.throttle, 0, "with nothing selected R does nothing")


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
#endregion


#region The overlay
func _overlay() -> MarkerOverlay:
	return demo.get_node("DebugUi/MarkerOverlay")


func _highlight() -> MeshInstance3D:
	var camera := _overlay().camera
	for child in camera.get_children(true):
		if child.name == "BlockHighlight":
			return child as MeshInstance3D
	return null


func test_a_locked_widget_shows_a_padlock() -> void:
	park(siding_train, south, siding_points.points_distance(), 1)
	park(diagonal_train, north, at_x(-140.0), 1)
	await frames(3)
	var overlay := _overlay()
	assert_true(overlay.widget_for(sig("SidingExit")).locked, "the signal facing points set against it shows a padlock")
	assert_false(overlay.widget_for(sig("North-60East")).locked, "a free signal shows none")
	assert_true(overlay.widget_for(siding_points).locked, "the points under a train show a padlock")
	assert_true(overlay.widget_for(scissors).locked, "and so does the scissors a train can reach")
	assert_true(overlay.widget_for(sig("North-170West")).locked, "and a signal into an occupied block")
	Interlocking.locking_enabled = false
	await frames(3)
	assert_false(overlay.widget_for(sig("SidingExit")).locked, "with locking off there are no padlocks")
	assert_false(overlay.widget_for(siding_points).locked, "on the points either")


func test_pointing_at_a_red_marks_the_green_it_would_put_back() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	var overlay := _overlay()
	await frames(2)
	var widget := overlay.widget_for(west)
	widget.mouse_entered.emit()
	await frames(3)
	assert_eq(overlay.pointed_subject(), west, "the overlay knows the pointer is on the westbound entry")
	assert_true(overlay.widget_for(east).marked, "the green it would put back gets the hover look")
	assert_false(overlay.widget_for(sig("South-170East")).marked, "another signal does not")
	var highlight := _highlight()
	if assert_not_null(highlight, "the block is drawn under the camera"):
		assert_true(highlight.visible, "and shown")
	widget.mouse_exited.emit()
	await frames(3)
	assert_false(overlay.widget_for(east).marked, "moving off takes the mark away")
	if highlight != null:
		assert_false(highlight.visible, "and the block drawing")


func test_pointing_at_points_draws_their_reach() -> void:
	var overlay := _overlay()
	await frames(2)
	var widget := overlay.widget_for(siding_points)
	widget.mouse_entered.emit()
	await frames(3)
	assert_eq(overlay.pointed_subject(), siding_points, "the overlay knows the pointer is on the points")
	var highlight := _highlight()
	if assert_not_null(highlight, "their reach is drawn"):
		assert_true(highlight.visible, "and shown")
		var mesh := highlight.mesh as ImmediateMesh
		assert_true(mesh != null and mesh.get_surface_count() > 0, "with something in it")
	widget.mouse_exited.emit()
	await frames(2)


## The 3D model counts as much as the widget. Its hover flag is held by hand: a
## synthetic 3D hover is a one-physics-frame pulse (see block_click_test.gd).
func test_pointing_at_a_mast_marks_and_draws_as_the_widget_does() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	var overlay := _overlay()
	await frames(2)
	west._mast.pointer_over = true
	await frames(3)
	assert_eq(overlay.pointed_subject(), west, "the overlay points at the signal whose mast the pointer is on")
	assert_true(overlay.widget_for(east).marked, "the green it would put back gets the hover look")
	var highlight := _highlight()
	assert_true(highlight != null and highlight.visible, "and its block is drawn")
	west._mast.pointer_over = false
	await frames(3)
	assert_false(overlay.widget_for(east).marked, "moving off takes the mark away")
	assert_false(highlight != null and highlight.visible, "and the drawing")
#endregion


#region What a click would put back
## [method Interlocking.would_put_back] is what the hover look shows: the greens a
## click on this signal would really put back, ctrl or not.
func test_would_put_back_names_the_rival_a_free_click_steals() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	assert_eq(locking().would_put_back(west), [east] as Array[RailSignal],
			"a plain click on the free red would put the head-on green back")
	assert_eq(locking().would_put_back(west, true), [east] as Array[RailSignal], "and so would a ctrl click")
	assert_eq(locking().would_put_back(east), [] as Array[RailSignal],
			"a click on the green itself puts no other signal back")
	Interlocking.ctrl_override = Interlocking.CtrlOverride.EVERYTHING
	assert_eq(locking().would_put_back(west, true), [] as Array[RailSignal],
			"under EVERYTHING a ctrl click puts nothing back")
	assert_eq(locking().would_put_back(west), [east] as Array[RailSignal],
			"but a plain click still does")


func test_would_put_back_names_nothing_for_a_refused_click() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	east.operate()
	var reach := _approach_reach(siding_train, 6.0)
	place_nose(siding_train, north, east.signal_distance(), 1, reach * 0.5, 6.0)
	assert_eq(locking().signal_lock(west), Lock.APPROACHED, "the westbound entry is locked by the approached green")
	assert_eq(locking().would_put_back(west), [] as Array[RailSignal],
			"a plain click that would be refused puts nothing back")
	assert_eq(locking().would_put_back(west, true), [east] as Array[RailSignal],
			"a ctrl click would put the approached green back")


## The overlay marks what a click would put back, reading ctrl as it is now. A
## wreck in the head-on block locks the red; the green, cleared with ctrl, stays.
func test_the_hover_look_follows_what_a_click_would_do() -> void:
	var east := sig("North-170East")
	var west := sig("North-60West")
	park(diagonal_train, north, at_x(-100.0), 1)
	diagonal_train.derail("test")
	await physics_frames(2)
	assert_true(locking().request_signal(east, true), "the eastbound entry is cleared with ctrl past the wreck")
	assert_eq(locking().signal_lock(west), Lock.OCCUPIED, "the westbound entry is locked by the wreck")
	var overlay := _overlay()
	await frames(2)
	var widget := overlay.widget_for(west)
	widget.mouse_entered.emit()
	await frames(3)
	assert_false(overlay.widget_for(east).marked, "pointing at the locked red marks nothing")
	Input.action_press(&"override_lock")
	await frames(3)
	assert_true(overlay.widget_for(east).marked, "with ctrl held the green it would put back is marked")
	Interlocking.ctrl_override = Interlocking.CtrlOverride.EVERYTHING
	await frames(3)
	assert_false(overlay.widget_for(east).marked, "under EVERYTHING, ctrl held, nothing is marked")
	Input.action_release(&"override_lock")
	Interlocking.ctrl_override = Interlocking.CtrlOverride.ALL_BUT_STEALING
	widget.mouse_exited.emit()
	widget = overlay.widget_for(east)
	widget.mouse_entered.emit()
	await frames(3)
	for other in overlay.widgets():
		assert_false(other.marked, "pointing at a green marks nothing (%s)" % other.name)
	widget.mouse_exited.emit()
	await frames(2)
#endregion


#region Points a held train stands at
## A train held at points set against it stands with its nose on them, not over
## them: a plain click throws them and lets it out. Points are not stopped for, so
## the train is put down standing with its nose on them, throttle open - a crawl
## holds there rather than derails (turnout_driving_test does the same).
func test_points_a_train_is_held_at_can_be_thrown() -> void:
	var exit := sig("SidingExit")
	assert_true(locking().request_signal(exit, true), "the siding exit is cleared with ctrl against the points")
	siding_train.rail = siding
	siding_train.distance = siding_train.half_length()
	siding_train.facing = -1
	siding_train.throttle = 1
	siding_train.roll(0.0)
	var held := await drive_until(func() -> bool:
		return siding_train.blocking_turnout == siding_points and siding_train.current_speed == 0.0, 120)
	note(state(siding_train) + "  " + siding_train.blocked_description())
	if not assert_true(held, "the train is held at the points set against it"):
		return
	assert_false(siding_train.derailed, "without coming off")
	assert_eq(locking().turnout_lock(siding_points), Lock.NONE,
			"a train with its nose resting on the points does not lock them")
	siding_points.operate()
	assert_eq(siding_points.turnout_position, Turnout.Position.REVERSE, "a plain click throws them")
	await drive(240)
	note(state(siding_train))
	assert_false(siding_train.derailed, "and the train goes out onto the main unharmed")
	assert_eq(siding_train.rail, south, "onto the south main")
#endregion


#region The siding clear of the main
## SidingExit stands far enough up the siding that a train held at it is clear of
## a train passing on the main.
func test_a_train_held_at_the_siding_exit_is_clear_of_the_main() -> void:
	Interlocking.locking_enabled = false
	Interlocking.auto_stop_enabled = false
	var exit := sig("SidingExit")
	siding_train.rail = siding
	siding_train.distance = exit.signal_distance() + 15.0
	siding_train.facing = -1
	siding_train.throttle = 1
	var held := await drive_until(func() -> bool:
		return siding_train.blocking_signal == exit and siding_train.current_speed == 0.0, 1800)
	if not assert_true(held, "the siding train is held at the siding exit"):
		return
	for rail_signal in rail_signals():
		if rail_signal.rail == south and rail_signal.governed_direction() == 1:
			rail_signal.aspect = CLEAR
	park(south_train, south, at_x(40.0), 1)
	south_train.throttle = 1
	south_train.roll(south_train.max_speed)
	var past := await drive_until(func() -> bool:
		return south_train.derailed or tail_past(south_train, at_x(SIDING_TAIL_X), 1) > 0.0, 2400)
	note(state(south_train))
	note(state(siding_train))
	assert_true(past, "the south train runs east past the siding points")
	assert_false(south_train.derailed, "the south train stays on the rails")
	assert_false(siding_train.derailed, "and so does the one held in the siding")
#endregion


#region Auto stop off
## With auto stop off, a green cleared with ctrl past a train already inside
## holds only until its own train has gone through it; then the occupancy puts it
## back.
func test_a_ctrl_cleared_green_drops_once_its_own_train_is_through() -> void:
	Interlocking.auto_stop_enabled = false
	var entry := sig("North-60East")
	park(diagonal_train, north, at_x(150.0), 1)
	diagonal_train.derail("test")
	await physics_frames(2)
	assert_true(locking().request_signal(entry, true), "the signal is cleared with ctrl past the wreck in its block")
	await physics_frames(10)
	assert_eq(entry.aspect, CLEAR, "the wreck alone does not put it back")
	place_nose(siding_train, north, entry.signal_distance(), 1, 10.0, 6.0)
	var reached := await drive_until(func() -> bool:
		return nose_past(siding_train, entry.signal_distance(), 1) > -0.5, 300)
	assert_true(reached, "a train runs up to it")
	assert_eq(entry.aspect, CLEAR, "still clear as the train reaches it")
	var dropped := await drive_until(func() -> bool: return not entry.is_clear(), 600)
	note("dropped with the tail %.2f m past" % tail_past(siding_train, entry.signal_distance(), 1))
	assert_true(dropped, "once the train has gone through, the green goes back")
	assert_false(entry.lock_override, "and is no longer marked as cleared past a lock")
#endregion
