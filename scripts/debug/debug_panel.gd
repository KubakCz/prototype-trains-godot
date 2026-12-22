class_name DebugPanel
extends PanelContainer
## A collapsible section of the debug HUD: a header you can click and a body of
## text the subclass writes.
##
## Expanded, a handful of readouts cover a good part of the screen, so every
## panel folds down to its header. They start folded: a scene opens showing the track, and you open the
## section you are working on.
##
## A subclass supplies a title, the lines of its readout and any cycle rows it
## wants; everything else - the chrome, the fold, the numbering, the refresh -
## lives here. The chrome is built in code rather than authored per scene, which
## is what keeps a panel a single node in the .tscn.

## Folded state. Exported so a level can open a section it is about, but the
## default is folded for every panel in every scene.
@export var expanded: bool = false:
	set(value):
		expanded = value
		_apply_expanded()

## Font size of both the header and the readout, matching the other panels.
const FONT_SIZE: int = 13

## The cycle rows are drawn as buttons - a fill, a rim, rounded corners and a
## hover and a pressed state - because as flat text they read as more readout.
## The header only lights up under the mouse: it is a section heading first.
const ROW_FILL := Color(1.0, 1.0, 1.0, 0.07)
const ROW_RIM := Color(1.0, 1.0, 1.0, 0.22)
const ROW_HOVER_FILL := Color(1.0, 1.0, 1.0, 0.15)
const ROW_HOVER_RIM := Color(1.0, 1.0, 1.0, 0.5)
const ROW_PRESSED_FILL := Color(0.36, 0.56, 0.86, 0.45)
const ROW_PRESSED_RIM := Color(0.55, 0.72, 1.0, 0.8)
const HEADER_HOVER_FILL := Color(1.0, 1.0, 1.0, 0.08)

var _header: Button
var _controls: VBoxContainer
var _control_buttons: Array[Button] = []
var _readout: Label


func _ready() -> void:
	_build_chrome()
	_apply_expanded()
	_refresh()
	var warning := _missing_warning()
	if not warning.is_empty():
		push_warning(warning)


func _process(_delta: float) -> void:
	_refresh()


# --- what a subclass fills in -------------------------------------------------


## The name of the section, shown in the header in both states.
func _panel_title() -> String:
	return str(name)


## The body of the readout, one string per line. Only called while expanded.
func _panel_lines() -> Array[String]:
	return []


## A key press that is not this panel's fold key. Return true if it was used,
## which marks the event handled and refreshes the readout.
func _panel_key(_keycode: Key) -> bool:
	return false


## Clickable rows between the header and the readout, one label each, shown only
## while the section is open. A press calls [method _panel_control_pressed] with
## the row's index. Labels rather than callables: the subclass already has a
## method per row, and a plain array keeps the whole thing typed.
func _panel_controls() -> Array[String]:
	return []


## What a press on the row at [param index] of [method _panel_controls] does.
func _panel_control_pressed(_index: int) -> void:
	pass


## Checked once, when the panel is ready: a warning when the level has nothing for
## this panel to show, or empty.
func _missing_warning() -> String:
	return ""


# --- readout helpers ----------------------------------------------------------


## The column that marks the line for what the pointer is on, or the selected train.
static func _mark(marked: bool) -> String:
	return ">" if marked else " "


static func _on_off(value: bool) -> String:
	return "on" if value else "off"


## "  locked OCCUPIED" when the interlocking refuses a plain click on
## [param subject], plus "(ctrl)" on a signal cleared past a lock; else nothing.
static func _lock_text(subject: Node) -> String:
	var text := ""
	if Interlocking.instance != null:
		var lock := Interlocking.instance.lock_of(subject)
		if lock != Interlocking.Lock.NONE:
			text = "  locked %s" % Interlocking.lock_name(lock)
	var rail_signal := subject as RailSignal
	if rail_signal != null and rail_signal.lock_override:
		text += "  (ctrl)"
	return text


## A row that steps through a presentation question's answers.
static func _cycle_row(label: String, value: String) -> String:
	return "%s: %s   ▸" % [label, value]


## The whole line for something whose wiring is incomplete.
static func _unconfigured(subject: Node, marked: bool) -> String:
	return "%s %s  <not configured>" % [_mark(marked), subject.name]


## The name of the first train in [param group] that [param holds] says is held, or empty.
func _train_held_by(group: StringName, holds: Callable) -> String:
	for node in get_tree().get_nodes_in_group(group):
		var train := node as Train
		if train != null and holds.call(train):
			return str(train.name)
	return ""


## [param line], with who it is holding after it if anyone.
static func _with_held(line: String, held: String) -> String:
	return line if held.is_empty() else "%s  <- holding %s" % [line, held]


# --- chrome -------------------------------------------------------------------


func _build_chrome() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 6)
	margin.add_child(rows)

	_header = _new_button()
	_style_header(_header)
	_header.pressed.connect(_on_header_pressed)
	rows.add_child(_header)

	_controls = VBoxContainer.new()
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.add_theme_constant_override("separation", 4)
	rows.add_child(_controls)

	_readout = Label.new()
	_readout.add_theme_font_size_override("font_size", FONT_SIZE)
	rows.add_child(_readout)


func _on_header_pressed() -> void:
	expanded = not expanded
	_refresh()


func _apply_expanded() -> void:
	if _readout != null:
		_readout.visible = expanded
	if _controls != null:
		_controls.visible = expanded
	_update_header()


# --- cycle rows ---------------------------------------------------------------


## The buttons as they currently stand, for tests that want to click one.
func control_buttons() -> Array[Button]:
	return _control_buttons


func _refresh_controls() -> void:
	if _controls == null:
		return
	var labels := _panel_controls()
	if labels.size() != _control_buttons.size():
		_rebuild_controls(labels.size())
	for i in labels.size():
		_control_buttons[i].text = labels[i]


func _rebuild_controls(count: int) -> void:
	for button in _control_buttons:
		# Removed as well as freed: `queue_free` alone leaves the old rows in the
		# container until the end of the frame, next to the new ones.
		_controls.remove_child(button)
		button.queue_free()
	_control_buttons.clear()
	for i in count:
		var button := _new_button()
		_style_row(button)
		# A `Button` consumes its click, which is what keeps a press on a cycle
		# row from also reaching the 3D picking behind the panel.
		button.pressed.connect(_on_control_pressed.bind(i))
		_controls.add_child(button)
		_control_buttons.append(button)


## A left-aligned button in the panel's font, for the header and the cycle rows.
static func _new_button() -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Out of the GUI focus chain, or Tab - the train panel's select key - would
	# move focus between the buttons instead.
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	return button


## Not `flat`: a flat `Button` draws no stylebox in any state, hover included,
## so the looks below are overrides on an ordinary button instead.
static func _style_row(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _row_box(ROW_FILL, ROW_RIM))
	button.add_theme_stylebox_override("hover", _row_box(ROW_HOVER_FILL, ROW_HOVER_RIM))
	button.add_theme_stylebox_override("pressed", _row_box(ROW_PRESSED_FILL, ROW_PRESSED_RIM))
	button.add_theme_stylebox_override("hover_pressed", _row_box(ROW_PRESSED_FILL, ROW_PRESSED_RIM))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


static func _style_header(button: Button) -> void:
	var still := _row_box(Color.TRANSPARENT, Color.TRANSPARENT)
	var lit := _row_box(HEADER_HOVER_FILL, Color.TRANSPARENT)
	button.add_theme_stylebox_override("normal", still)
	button.add_theme_stylebox_override("hover", lit)
	button.add_theme_stylebox_override("pressed", lit)
	button.add_theme_stylebox_override("hover_pressed", lit)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func _row_box(fill: Color, rim: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = rim
	box.set_border_width_all(1 if rim.a > 0.0 else 0)
	box.set_corner_radius_all(4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box


func _on_control_pressed(index: int) -> void:
	_panel_control_pressed(index)
	_refresh()


func _update_header() -> void:
	if _header == null:
		return
	var key := fold_key()
	var hint: String = "" if key == KEY_NONE else "   [ %s ]" % OS.get_keycode_string(key)
	_header.text = "%s %s%s" % ["▼" if expanded else "▶", _panel_title(), hint]


## The number key that folds this panel: [kbd]1[/kbd] for the first debug panel
## among its siblings, [kbd]2[/kbd] for the next, and so on. Derived from the
## scene tree rather than authored, so the numbers always read down the column
## and reordering the panels renumbers them.
func fold_key() -> Key:
	var index := _panel_index()
	return KEY_NONE if index < 0 or index > 8 else (KEY_1 + index) as Key


func _panel_index() -> int:
	var parent := get_parent()
	if parent == null:
		return -1
	var index := 0
	for sibling in parent.get_children():
		if sibling == self:
			return index
		if sibling is DebugPanel:
			index += 1
	return -1


# --- input and refresh --------------------------------------------------------


## [method Node._input] rather than [method Node._unhandled_key_input]: the GUI
## layer swallows Tab for focus navigation before an unhandled-key handler sees it.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	# A panel in a hidden column owns no keys: see DebugColumn.
	if not is_visible_in_tree():
		return
	var keycode := (event as InputEventKey).physical_keycode as Key
	if keycode == fold_key():
		expanded = not expanded
	elif not _panel_key(keycode):
		return
	get_viewport().set_input_as_handled()
	_refresh()


## The body as the panel is currently showing it - empty while folded, which is
## the whole of what folding does to the readout.
func readout_text() -> String:
	return _readout.text if _readout != null and _readout.visible else ""


func _refresh() -> void:
	if _readout == null:
		return
	_update_header()
	if not expanded:
		return
	_refresh_controls()
	_readout.text = "\n".join(_panel_lines())
