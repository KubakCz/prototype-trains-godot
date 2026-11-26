class_name RouteListHud
extends PanelContainer
## The player's list of trains and where they are going, in the bottom left corner:
## a [RouteListView] on a plate, there whenever the routes are shown as a list
## ([member RouteIcons.mode]). Gameplay rather than debug, so it stays up when the
## debug column is hidden; the switches that choose it are in [RouteListPanel].
##
## The plate lets the pointer through, like the debug panels; the list on it takes
## clicks, to select a train from its line ([RouteListView]).

## Pixels between the plate and the corner of the screen.
const MARGIN := 12.0

var _view: RouteListView


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	plate.set_corner_radius_all(4)
	plate.set_content_margin_all(8.0)
	add_theme_stylebox_override(&"panel", plate)
	_view = RouteListView.new()
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(_view)
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


## The list as it is drawing, for tests.
func view() -> RouteListView:
	return _view


func _refresh() -> void:
	visible = RouteIcons.list_shown()
	if not visible:
		return
	var trains: Array[Train] = []
	for node in get_tree().get_nodes_in_group(Train.GROUP):
		var train := node as Train
		if train != null and not train.is_queued_for_deletion():
			trains.append(train)
	_view.show_trains(trains)
	# Shrink back as trains leave - a container only ever grows to its minimum size -
	# and sit on the corner, growing upwards as trains come on.
	reset_size()
	position = Vector2(MARGIN, get_viewport_rect().size.y - size.y - MARGIN)
