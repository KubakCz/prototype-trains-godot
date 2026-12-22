extends BlocksDemoCase
## Step 10's locks through the real input path on the blocks demo: a click on a
## locked signal's mast or widget, or on locked points, refused; the same click
## with ctrl held going through; and hovering a 3D model drawing its block.
##
## Needs a window - skipped under --headless. Run it with `tests/run.sh --windowed`.
## Ctrl is the [code]override_lock[/code] action, held with
## [method Input.action_press] for the length of the click.

var _overlay: MarkerOverlay
var _camera: Camera3D


func before_all() -> void:
	if not has_display():
		skip(NO_WINDOW)


func before_each() -> void:
	await super.before_each()
	_overlay = demo.get_node("DebugUi/MarkerOverlay")
	_camera = demo.get_node("CameraRig/Camera3D")
	_look_at(siding_points.global_position)


func _look_at(where: Vector3) -> void:
	var rig: CameraRig = demo.get_node("CameraRig")
	rig.position = where
	rig.yaw_degrees = -18.0
	rig.pitch_degrees = -26.0
	rig.zoom = 34.0
	rig._apply()


## North-60East stands on the straight north main with nothing else near it; a
## wreck in its block locks it.
func test_a_click_on_a_locked_mast_is_refused_and_ctrl_gets_it_through() -> void:
	var entry := sig("North-60East")
	park(diagonal_train, north, at_x(0.0), 1)
	diagonal_train.derail("test")
	_look_at(entry.signal_position())
	await frames(4)
	assert_eq(locking().signal_lock(entry), Interlocking.Lock.OCCUPIED, "a wreck in its block locks the signal")
	var at := _camera.unproject_position(entry.click_target_position())
	await click_at(at)
	assert_eq(entry.aspect, RailSignal.Aspect.DANGER, "a click on its mast leaves it at danger")
	Input.action_press(&"override_lock")
	await click_at(at)
	Input.action_release(&"override_lock")
	assert_eq(entry.aspect, RailSignal.Aspect.CLEAR, "a ctrl click on the mast clears it")


func test_a_click_on_a_locked_widget_is_refused_and_ctrl_gets_it_through() -> void:
	var exit := sig("SidingExit")
	_look_at(exit.signal_position())
	_overlay.signal_collapse = MarkerOverlay.Collapse.WHEN_CROWDED
	await frames(4)
	var widget := _overlay.widget_for(exit)
	if not assert_not_null(widget, "the siding exit has a widget"):
		return
	if not assert_true(widget.visible and not widget.collapsed, "open on screen"):
		return
	assert_true(widget.locked, "showing a padlock")
	await click_at(widget.get_global_rect().get_center())
	assert_eq(exit.aspect, RailSignal.Aspect.DANGER, "a click on the widget leaves it at danger")
	Input.action_press(&"override_lock")
	await click_at(widget.get_global_rect().get_center())
	Input.action_release(&"override_lock")
	assert_eq(exit.aspect, RailSignal.Aspect.CLEAR, "a ctrl click on the widget clears it")


func test_a_click_on_locked_points_is_refused_and_ctrl_throws_them() -> void:
	park(siding_train, south, siding_points.points_distance() + 25.0, 1)
	await frames(4)
	assert_ne(locking().turnout_lock(siding_points), Interlocking.Lock.NONE,
			"a train between the points and the next signal locks them")
	var at := _camera.unproject_position(siding_points.click_target_position())
	await click_at(at)
	assert_eq(siding_points.turnout_position, Turnout.Position.NORMAL, "a click on the marker leaves them")
	Input.action_press(&"override_lock")
	await click_at(at)
	Input.action_release(&"override_lock")
	assert_eq(siding_points.turnout_position, Turnout.Position.REVERSE, "a ctrl click throws them")


## The drawing itself is checked in block_locking_test.gd with the mast's hover
## flag held: a synthetic 3D hover lasts one physics frame, and the overlay draws on
## the idle frame, which under the sped-up clock comes many physics frames later.
func test_hovering_a_mast_points_the_overlay_at_it() -> void:
	var entry := sig("North-60East")
	_look_at(entry.signal_position())
	_overlay.mode = MarkerOverlay.Mode.LEGS_3D
	await frames(4)
	var at := _camera.unproject_position(entry.click_target_position())
	var seen := {"over": false, "pointed": false}
	await hover_probe(at, func() -> bool:
		seen["over"] = seen["over"] or entry.is_pointer_over()
		seen["pointed"] = seen["pointed"] or _overlay.pointed_subject() == entry
		return seen["pointed"], 16)
	assert_true(seen["over"], "the pointer is on the mast")
	assert_true(seen["pointed"], "and the overlay points at the signal")
