class_name RouteListPanel
extends DebugPanel
## The switches for how a train's route is shown. The two ways are the row of shapes
## floating over each train ([RouteIcons]) and the list of trains with their stops in
## the bottom left corner ([RouteListHud]); the first row cycles one, the other or both,
## the second whether the list names its stops or leaves them as coloured shapes.
##
## The list itself is not in here: it is the player's, and stays up when the debug
## column is hidden.

## [member RouteIcons.mode]'s values as the row writes them, in the enum's order.
const _MODE_NAMES: Array[String] = ["over the trains", "in the list", "list and over the trains"]


func _panel_title() -> String:
	return "Routes"


func _panel_controls() -> Array[String]:
	return [
		"routes shown: %s" % _MODE_NAMES[RouteIcons.mode],
		"list: %s" % ("icons and names" if RouteListView.show_names else "icons only"),
	]


func _panel_control_pressed(index: int) -> void:
	match index:
		0:
			RouteIcons.mode = ((RouteIcons.mode + 1) % RouteIcons.Mode.size()) as RouteIcons.Mode
		1:
			RouteListView.show_names = not RouteListView.show_names


func _panel_lines() -> Array[String]:
	var lines: Array[String] = []
	if RouteIcons.icons_shown():
		lines.append_array(["a circle is a station, a square a way off the level;",
				"the next stop is the front one"])
	if RouteIcons.list_shown():
		lines.append("the list is in the bottom left corner")
	return lines
