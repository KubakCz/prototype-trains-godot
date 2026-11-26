class_name CameraRig
extends Node3D
## Orbit camera for looking at the prototype, and the player's keys that go with it.
##
## Right mouse drag orbits, middle drag or WASD pans - faster with [kbd]Shift[/kbd]
## held, like a sprint - and the wheel zooms. A double click on a train centres the
## camera on it and keeps it there as the train moves ([method focus_on]), until the
## camera is panned by hand. The real game will want a constrained top-down
## dispatcher view.
##
## [kbd]Space[/kbd] (stop / go / let go the selected train) and [kbd]Backspace[/kbd]
## (restart the level) live here too: they are the player's, like the camera, and work
## whether or not the debug column is showing. The rest of the train keys stay debug
## ([TrainDebugPanel]).

## The group [method Train.focus_camera] calls.
const GROUP := &"camera_rigs"
## How much faster the keys pan with [kbd]Shift[/kbd] held.
const SPRINT := 3.0
## How quickly a [method focus_on] closes on its train: the share of the remaining
## distance left after a second is [code]exp(-FOCUS_RATE)[/code], so at 9 the camera
## is all but there in a third of a second - smooth, but not a slow drift.
const FOCUS_RATE := 9.0

@export var camera: Camera3D

@export_group("Orbit")
@export var yaw_degrees := -35.0
@export var pitch_degrees := -38.0
@export var min_pitch_degrees := -89.0
@export var max_pitch_degrees := -5.0
@export var orbit_sensitivity := 0.4

@export_group("Zoom")
@export var zoom := 70.0
@export var min_zoom := 6.0
@export var max_zoom := 400.0
@export var zoom_step := 1.12

@export_group("Pan")
## Metres per second at the reference zoom. Panning scales with zoom so it feels
## the same whether you are looking at a whole level or a single turnout.
@export var pan_speed := 30.0
@export var drag_pan_sensitivity := 0.06

## The train [method focus_on] keeps the camera on, until the player pans.
var _focus: Train


func _ready() -> void:
	add_to_group(GROUP)
	_apply()


func _process(delta: float) -> void:
	var input := _pan_input()
	if input != Vector2.ZERO:
		_focus = null
		_pan(input * pan_speed * delta * _zoom_scale() * _sprint())
		_apply()
	_follow_focus(delta)


## Centres the view on [param train], easing there quickly rather than cutting, and
## keeps following it - moving or standing, as it stops and starts again - until the
## player pans by hand (the keys or a middle drag). Orbiting and zooming keep it.
func focus_on(train: Train) -> void:
	_focus = train


## Whether the camera is following a train ([method focus_on]).
func is_focusing() -> bool:
	return _focus != null


func _follow_focus(delta: float) -> void:
	if _focus == null:
		return
	if not is_instance_valid(_focus) or _focus.is_queued_for_deletion():
		_focus = null
		return
	position = position.lerp(_focus.focus_point(), 1.0 - exp(-FOCUS_RATE * delta))


func _sprint() -> float:
	return SPRINT if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0


## Physical keys rather than input actions, like every key of the prototype's; the
## InputMap holds only [code]interact[/code], the click that throws points and signals.
func _pan_input() -> Vector2:
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input.y += 1.0
	return input.normalized()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw_degrees -= motion.relative.x * orbit_sensitivity
			pitch_degrees -= motion.relative.y * orbit_sensitivity
			_apply()
		elif motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_focus = null
			_pan(Vector2(-motion.relative.x, -motion.relative.y)
					* drag_pan_sensitivity * _zoom_scale())
			_apply()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed:
			return
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom /= zoom_step
			_apply()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom *= zoom_step
			_apply()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_BACKSPACE:
			# Derailing is final, so a wreck would otherwise end the session. Deferred:
			# reloading pulls this rig out of the tree at once, and the caller still
			# needs its viewport to mark the key handled.
			get_tree().reload_current_scene.call_deferred()
		KEY_SPACE:
			var train := Train.selected_train()
			if train == null or train.derailed:
				return
			# "Let go" for a tripped train is the same key as go.
			if train.tripped:
				train.release()
			else:
				train.throttle = 0 if train.throttle != 0 else 1
		_:
			return
	get_viewport().set_input_as_handled()


## Moves the pivot in the camera's horizontal plane, so panning never changes
## height and the ground stays put under the cursor.
func _pan(amount: Vector2) -> void:
	var flat_forward := Vector3(-basis.z.x, 0.0, -basis.z.z)
	if flat_forward.length_squared() < 1e-6:
		flat_forward = Vector3.FORWARD
	flat_forward = flat_forward.normalized()
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	position += right * amount.x - flat_forward * amount.y


func _zoom_scale() -> float:
	const REFERENCE_ZOOM := 70.0
	return zoom / REFERENCE_ZOOM


func _apply() -> void:
	pitch_degrees = clampf(pitch_degrees, min_pitch_degrees, max_pitch_degrees)
	zoom = clampf(zoom, min_zoom, max_zoom)
	rotation = Vector3(deg_to_rad(pitch_degrees), deg_to_rad(yaw_degrees), 0.0)
	if camera != null:
		camera.position = Vector3(0.0, 0.0, zoom)
