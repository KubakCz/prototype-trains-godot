extends TestCase
## Step 8's interface: the debug column hidden until [kbd]`[/kbd] / [kbd]~[/kbd]
## brings it up, the flat UI drawn over the markers floating on the track, the
## route list split off the debug panel into the bottom left corner, and the new
## collapse defaults - signals always an arrowhead, turnouts a dot until hovered.
## Also its quality of life: a train selected from its line in the list, a double
## click centring the camera on it, and the camera panning faster with Shift.

const _SCENES: Array[String] = [
	"res://scenes/testing/playground.tscn",
	"res://scenes/testing/turnouts.tscn",
	"res://scenes/testing/compound_turnouts.tscn",
	"res://scenes/testing/signals.tscn",
	"res://scenes/testing/trains.tscn",
	"res://scenes/testing/structures.tscn",
	"res://scenes/testing/stations.tscn",
	"res://scenes/testing/blocks.tscn",
	"res://scenes/levels/desert.tscn",
]

var _scene: Node
var _overlay: MarkerOverlay
var _column: DebugColumn


func before_each() -> void:
	_scene = await load_scene("res://scenes/testing/playground.tscn")
	_overlay = _scene.get_node("DebugUi/MarkerOverlay")
	_column = _scene.get_node("DebugUi/Panels")


func after_each() -> void:
	RouteIcons.mode = RouteIcons.Mode.BOTH
	Train.clear_selection()


func test_the_debug_column_starts_hidden() -> void:
	assert_false(_column.visible, "the debug panels are not on screen at load")


func test_the_key_left_of_one_shows_and_hides_the_column() -> void:
	await _press(KEY_QUOTELEFT)
	assert_true(_column.visible, "the first press shows the column")
	await _press(KEY_QUOTELEFT)
	assert_false(_column.visible, "the second hides it again")


## A hidden HUD that still answered its keys would be debug the player can trip
## over without knowing it is there.
func test_a_hidden_column_owns_no_keys() -> void:
	var trains := _column.get_child(0) as DebugPanel
	await _press(KEY_1)
	assert_false(trains.expanded, "[1] does nothing while the column is hidden")
	await _press(KEY_QUOTELEFT)
	await _press(KEY_1)
	assert_true(trains.expanded, "and opens the train section once it is shown")


## Child order is draw order and input order: the overlay first, so every flat
## panel is drawn over the markers and takes a click before them.
func test_the_flat_ui_is_drawn_over_the_floating_markers() -> void:
	for path in _SCENES:
		var scene := await load_scene(path)
		var ui := scene.get_node("DebugUi")
		var column := ui.get_node("Panels")
		assert_true(column is DebugColumn, "%s: the panels stand in a DebugColumn" % path)
		assert_eq(column.get_index(), ui.get_child_count() - 1,
				"%s: the debug column is drawn last" % path)
		var overlay := ui.get_node_or_null("MarkerOverlay")
		if overlay != null:
			assert_eq(overlay.get_index(), 0, "%s: the overlay is drawn first" % path)


func test_the_new_presentation_defaults() -> void:
	assert_eq(_overlay.signal_collapse, MarkerOverlay.Collapse.ALWAYS,
			"signals are always collapsed")
	assert_eq(_overlay.turnout_collapse, MarkerOverlay.Collapse.UNTIL_HOVER,
			"turnouts open on hover")
	assert_eq(_overlay.turnout_caption, SchematicMarkerWidget.Caption.NO_TEXT,
			"and their miniature has no caption")
	await frames(4)
	var shown := 0
	for widget in _overlay.widgets():
		if not widget.visible or not widget.collapsible():
			continue
		shown += 1
		assert_true(widget.collapsed, "%s is collapsed while nothing is hovered" % widget.name)
	assert_greater(float(shown), 0.0, "some markers are on screen")


## The two new rules differ only under the pointer: a signal stays an arrowhead
## and its rim says it is the one, a turnout opens.
func test_hover_opens_a_turnout_but_not_a_signal() -> void:
	if not has_display():
		skip(NO_WINDOW)
		return
	var rig: CameraRig = _scene.get_node("CameraRig")
	var turnout: Turnout = _single_turnout()
	var rail_signal: RailSignal = tree.get_nodes_in_group("signals")[0]
	for subject: Node3D in [rail_signal, turnout]:
		rig.position = subject.global_position
		rig.zoom = 30.0
		rig._apply()
		await frames(4)
		var widget := _overlay.widget_for(subject)
		if not assert_true(widget != null and widget.visible, "%s's marker is on screen" % subject.name):
			continue
		await hover_at(widget.get_global_rect().get_center())
		await frames(3)
		assert_true(widget.is_pointer_over(), "the pointer is on %s's marker" % subject.name)
		if subject is RailSignal:
			assert_true(widget.collapsed, "the hovered signal stays an arrowhead")
			assert_eq(widget._rim_color(), TrackMarkerWidget._COLOR_RIM_HOVER,
					"its rim says it is the one under the pointer")
			assert_eq(_overlay.hovered_subject(), subject, "and is what the pointer is on")
		else:
			assert_false(widget.collapsed, "the hovered turnout opens")
		await hover_at(tree.root.get_visible_rect().size - Vector2(8.0, 8.0))
		await frames(3)
		assert_true(widget.collapsed, "%s's marker folds again once the pointer leaves" % subject.name)
		assert_eq(widget._rim_color(), TrackMarkerWidget._COLOR_RIM, "and its rim goes back to dark")


## The list is the player's: it stays up with the debug column hidden, in the
## bottom left corner, whenever the routes are shown as a list.
func test_the_route_list_lives_in_the_bottom_left_corner() -> void:
	var scene := await load_scene("res://scenes/testing/stations.tscn")
	var hud := scene.get_node("DebugUi/RouteList") as RouteListHud
	var column := scene.get_node("DebugUi/Panels") as DebugColumn
	await frames(3)
	assert_false(column.visible, "with the debug column hidden...")
	assert_true(hud.visible, "...the list is showing at load")
	assert_greater(float(hud.view().row_count()), 0.0, "and lists the trains on the level")
	var screen := hud.get_viewport_rect().size
	var rect := hud.get_rect()
	assert_less(rect.position.x, 30.0, "it hugs the left edge")
	assert_near(rect.end.y, screen.y - RouteListHud.MARGIN, 1.0, "and sits on the bottom one")
	assert_true(hud.get_parent() == column.get_parent() and hud.get_index() < column.get_index(),
			"drawn under the debug column")

	RouteIcons.mode = RouteIcons.Mode.ICONS
	await frames(2)
	assert_false(hud.visible, "and goes while the routes are only drawn over the trains")


## A click on a line selects that train; a double click on it, or on the train itself,
## also centres the camera on it.
func test_a_train_is_selected_and_centred_from_the_list() -> void:
	var scene := await load_scene("res://scenes/testing/stations.tscn")
	var hud := scene.get_node("DebugUi/RouteList") as RouteListHud
	var rig := scene.get_node("CameraRig") as CameraRig
	await frames(3)
	var view := hud.view()
	if not assert_greater(float(view.row_count()), 1.0, "the list has trains on it"):
		return
	var second := view.rows()[1]
	var line := Vector2(40.0, RouteListView.ROW_HEIGHT * 1.5)
	assert_eq(view.train_at(line), second, "the second line is the second train")

	view._gui_input(_button_at(line, false))
	assert_true(second.is_selected(), "a click on its line selects it")
	assert_false(rig.is_focusing(), "without moving the camera")

	second.throttle = 0
	second.current_speed = 0.0
	view._gui_input(_button_at(line, true))
	assert_true(rig.is_focusing(), "a double click sends the camera to it")
	await frames(30)
	assert_near(rig.position.distance_to(second.focus_point()), 0.0, 0.1,
			"centred on the train")
	assert_true(rig.is_focusing(), "and it stays on it")

	var first := view.rows()[0]
	first.throttle = 0
	first.current_speed = 0.0
	first.cars()[0]._on_picker_input(null, _button_at(Vector2.ZERO, true), Vector3.ZERO,
			Vector3.UP, 0)
	assert_true(first.is_selected(), "a double click on a car selects its train")
	assert_true(rig.is_focusing(), "and sends the camera to it as well")
	await frames(30)
	assert_near(rig.position.distance_to(first.focus_point()), 0.0, 0.1, "centred on it")


## The camera stays on a train it was sent to - as it moves off, and through orbiting and
## zooming - until it is panned by hand.
func test_the_camera_keeps_following_a_train_until_panned() -> void:
	var rig := _scene.get_node("CameraRig") as CameraRig
	var train := await _a_moving_train()
	if not assert_not_null(train, "a train gets going on the level"):
		return
	train.focus_camera()
	rig._unhandled_input(_motion(MOUSE_BUTTON_MASK_RIGHT))
	rig._unhandled_input(_wheel())
	assert_true(rig.is_focusing(), "orbiting and zooming keep the camera on the train")
	# Physics steps, not idle frames: the clock runs fast, and the train soon meets a red.
	var start := train.focus_point()
	for i in 300:
		if train.focus_point().distance_to(start) > 3.0:
			break
		await physics_frames(1)
	await frames(2)
	note("the train moved %.1f m" % train.focus_point().distance_to(start))
	assert_greater(train.focus_point().distance_to(start), 3.0, "the train moved on")
	assert_true(rig.is_focusing(), "still following")
	assert_less(rig.position.distance_to(train.focus_point()), 5.0, "close behind the train")
	rig._unhandled_input(_motion(MOUSE_BUTTON_MASK_MIDDLE))
	assert_false(rig.is_focusing(), "a middle drag takes the camera back")


func test_panning_by_hand_cancels_a_centring() -> void:
	var rig := _scene.get_node("CameraRig") as CameraRig
	var train := tree.get_nodes_in_group(Train.GROUP)[0] as Train
	rig.focus_on(train)
	assert_true(rig.is_focusing(), "on its way")
	_key(KEY_D, true)
	await frames(3)
	assert_false(rig.is_focusing(), "the keys take the camera back")
	_key(KEY_D, false)
	await frames(2)


## Like a sprint: the same key, held with Shift, covers more ground.
func test_shift_speeds_the_camera_up() -> void:
	var rig := _scene.get_node("CameraRig") as CameraRig
	# A parsed key reaches Input's pressed state a frame or two later, so wait.
	_key(KEY_D, true)
	await frames(3)
	var walk := _pan_step(rig)
	_key(KEY_SHIFT, true)
	await frames(3)
	var sprint := _pan_step(rig)
	_key(KEY_SHIFT, false)
	_key(KEY_D, false)
	await frames(2)
	note("one 0.1 s step: %.2f m walking, %.2f m with Shift" % [walk, sprint])
	assert_greater(walk, 0.0, "D pans the camera")
	assert_near(sprint / walk, CameraRig.SPRINT, 0.01, "and Shift makes it that much faster")


## How far one rig step of 0.1 s moves it with the keys as they are now.
func _pan_step(rig: CameraRig) -> float:
	var before := rig.position
	rig._process(0.1)
	return rig.position.distance_to(before)



## The first train found under way, with every throttle opened, waiting a while for one
## to start.
func _a_moving_train() -> Train:
	for node in tree.get_nodes_in_group(Train.GROUP):
		(node as Train).throttle = 1
	for i in 600:
		for node in tree.get_nodes_in_group(Train.GROUP):
			var train := node as Train
			if train != null and train.current_speed > 5.0 and not train.derailed:
				return train
		await physics_frames(1)
	return null


func _motion(mask: MouseButtonMask) -> InputEventMouseMotion:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = mask
	motion.relative = Vector2(5.0, 0.0)
	return motion


func _wheel() -> InputEventMouseButton:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	return wheel

func _key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _button_at(at: Vector2, double: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.double_click = double
	event.position = at
	return event


func _single_turnout() -> Turnout:
	for node in tree.get_nodes_in_group("turnouts"):
		var turnout := node as Turnout
		if turnout != null and turnout.assembly == null:
			return turnout
	return null


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
	await frames(1)
