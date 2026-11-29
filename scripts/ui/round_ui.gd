class_name RoundUi
extends CanvasLayer
## What the player sees of a [GameRound]: the clock and the points side by side in the
## middle of the top edge, and a panel in the middle of the screen for the two times the
## game stops - [kbd]Esc[/kbd], which pauses (Resume / Restart / Main menu), and the end
## of a Timed or Target Score round, which freezes everything and shows the result
## (Play again / Main menu).
##
## A layer of its own above the level's [code]DebugUi[/code] (layer 1), so the readout
## stays up with the debug column hidden and the panel covers everything, the markers
## and the column included. It keeps processing while the tree is paused; the level, the
## clock and the camera do not. The readout lets the pointer through to the world; the
## panel sits on a shade that takes every click while it is open.

const LAYER := 2
const READOUT_FONT_SIZE := 22
const TITLE_FONT_SIZE := 30
## Pixels between the readout and the top edge.
const MARGIN := 12.0

var game_round: GameRound

var _time: Label
var _points: Label
var _shade: ColorRect
var _title: Label
var _detail: Label
var _resume: Button
var _restart: Button


func _init(of_round: GameRound = null) -> void:
	game_round = of_round


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_readout()
	_build_panel()
	if game_round != null:
		game_round.ended.connect(_on_round_ended)
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if game_round != null and game_round.over:
		return
	if menu_open():
		resume()
	else:
		pause()


## Whether the pause or result panel is up.
func menu_open() -> bool:
	return _shade.visible


## Stops the level and opens the pause panel.
func pause() -> void:
	_title.text = "Paused"
	_detail.text = _summary()
	_resume.visible = true
	_restart.text = "Restart"
	_open()


func resume() -> void:
	_shade.visible = false
	get_tree().paused = false


## The readout's two texts, for tests.
func readout() -> PackedStringArray:
	return PackedStringArray([_time.text, _points.text])


func _on_round_ended() -> void:
	_title.text = "Time's up!" if game_round.mode == GameRound.Mode.TIMED else "Target reached!"
	_detail.text = _summary()
	_resume.visible = false
	_restart.text = "Play again"
	_open()


func _open() -> void:
	_refresh()
	_shade.visible = true
	get_tree().paused = true


func _summary() -> String:
	if game_round == null:
		return ""
	var noun := "point" if game_round.points == 1 else "points"
	return "%d %s in %s" % [game_round.points, noun, GameRound.format_time(game_round.elapsed)]


func _refresh() -> void:
	if game_round == null:
		return
	_time.text = GameRound.format_time(game_round.clock(), game_round.mode == GameRound.Mode.TIMED)
	if game_round.mode == GameRound.Mode.TARGET_SCORE:
		_points.text = "%d / %d points" % [game_round.points, game_round.target_score]
	else:
		_points.text = "%d %s" % [game_round.points, "point" if game_round.points == 1 else "points"]


#region Building
func _build_readout() -> void:
	var anchor := Control.new()
	anchor.name = "Readout"
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	anchor.offset_top = MARGIN
	add_child(anchor)
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override(&"panel", _plate_style(8.0))
	# Centred on the anchor whatever width the texts give it.
	plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	anchor.add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 24)
	plate.add_child(row)
	_time = _label(READOUT_FONT_SIZE)
	_points = _label(READOUT_FONT_SIZE)
	row.add_child(_time)
	row.add_child(_points)


func _build_panel() -> void:
	_shade = ColorRect.new()
	_shade.name = "Menu"
	_shade.color = Color(0.0, 0.0, 0.0, 0.45)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(centre)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override(&"panel", _plate_style(24.0))
	centre.add_child(plate)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	column.custom_minimum_size.x = 260.0
	plate.add_child(column)
	_title = _label(TITLE_FONT_SIZE)
	_detail = _label(READOUT_FONT_SIZE - 4)
	column.add_child(_title)
	column.add_child(_detail)
	_resume = _button("Resume", resume)
	_restart = _button("Restart", func() -> void: GameSession.restart(get_tree()))
	column.add_child(_resume)
	column.add_child(_restart)
	column.add_child(_button("Main menu", func() -> void: GameSession.main_menu(get_tree())))


static func _plate_style(margin: float) -> StyleBoxFlat:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	plate.set_corner_radius_all(6)
	plate.set_content_margin_all(margin)
	return plate


static func _label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


## No focus: a focused button is pressed by Space, which is the player's stop / go key.
static func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button
#endregion
