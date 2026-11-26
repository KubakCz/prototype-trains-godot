class_name DebugColumn
extends VBoxContainer
## The column the debug panels stack in, and the switch that shows and hides it.
##
## The debug HUD is for whoever is building the game, not for the player, so it
## starts hidden and the key left of [kbd]1[/kbd] - [kbd]`[/kbd] / [kbd]~[/kbd] on
## an English keyboard - brings it up. Read by physical position, like every
## debug key, so it is the same key whatever the keyboard layout prints on it.
##
## While the column is hidden its panels' keys do nothing either
## ([method DebugPanel._input]): a hidden HUD that still stopped the selected train
## on [kbd]Space[/kbd] would be a debug control the player can trip over without
## knowing it exists.

const TOGGLE_KEY := KEY_QUOTELEFT

## Whether the column is showing. Exported so a scene can start with it open, but
## the default is hidden in every scene.
@export var shown := false:
	set(value):
		shown = value
		visible = value


func _ready() -> void:
	visible = shown


## [method Node._input] for the same reason as [method DebugPanel._input]: it has to
## see the key before the GUI does anything with it.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != TOGGLE_KEY:
		return
	shown = not shown
	get_viewport().set_input_as_handled()
