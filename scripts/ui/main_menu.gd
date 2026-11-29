class_name MainMenu
extends Control
## The game's first screen: every level, in two lists - the real ones under
## [constant LEVELS_DIR] and the playground and demos under [constant TESTING_DIR] - and,
## once one is clicked, the three modes to play it in. A mode button starts it
## ([method GameSession.play]).
##
## The lists are read from the folders when the menu opens, so a new [code].tscn[/code]
## in either is on the menu with nothing else to do.

const LEVELS_DIR := "res://scenes/levels"
const TESTING_DIR := "res://scenes/testing"

const MODE_NAMES: Dictionary[GameRound.Mode, String] = {
	GameRound.Mode.ENDLESS: "Endless",
	GameRound.Mode.TIMED: "Timed",
	GameRound.Mode.TARGET_SCORE: "Target score",
}

const TITLE_FONT_SIZE := 36
const HEADING_FONT_SIZE := 22

## The level clicked last, or empty.
var chosen := ""

var _maps := ButtonGroup.new()
var _prompt: Label
var _modes: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0.13, 0.15, 0.17)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 18)
	centre.add_child(column)
	column.add_child(_label("Train game prototype", TITLE_FONT_SIZE))
	var lists := HBoxContainer.new()
	lists.add_theme_constant_override(&"separation", 48)
	lists.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(lists)
	lists.add_child(_list("Levels", maps_in(LEVELS_DIR)))
	lists.add_child(_list("Testing", maps_in(TESTING_DIR)))
	_prompt = _label("Choose a map", HEADING_FONT_SIZE)
	column.add_child(_prompt)
	_modes = HBoxContainer.new()
	_modes.alignment = BoxContainer.ALIGNMENT_CENTER
	_modes.add_theme_constant_override(&"separation", 12)
	_modes.visible = false
	column.add_child(_modes)
	for mode: GameRound.Mode in MODE_NAMES:
		_modes.add_child(_button(MODE_NAMES[mode], play.bind(mode)))


## The scenes in [param dir], by path, sorted. Read through the resource loader, so an
## exported build - where the files are remapped - lists the same.
static func maps_in(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in ResourceLoader.list_directory(dir):
		if file.get_extension() == "tscn":
			found.append(dir.path_join(file))
	found.sort()
	return found


## What the menu calls the level at [param path].
static func map_name(path: String) -> String:
	return path.get_file().get_basename().capitalize()


## Picks the level at [param path] and offers the modes for it.
func choose(path: String) -> void:
	chosen = path
	_prompt.text = "%s - choose a mode" % map_name(path)
	_modes.visible = true


func play(mode: GameRound.Mode) -> void:
	if not chosen.is_empty():
		GameSession.play(get_tree(), chosen, mode)


func _list(heading: String, paths: PackedStringArray) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 6)
	list.add_child(_label(heading, HEADING_FONT_SIZE))
	for path in paths:
		var button := _button(map_name(path), choose.bind(path))
		button.toggle_mode = true
		button.button_group = _maps
		list.add_child(button)
	return list


static func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


## No focus, like every button in the game: Space is the player's stop / go key.
static func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(180.0, 36.0)
	button.pressed.connect(action)
	return button
