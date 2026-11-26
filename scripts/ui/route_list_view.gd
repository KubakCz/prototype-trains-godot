class_name RouteListView
extends Control
## The route list's body: one line per train, in the order the trains came on to the
## level - a swatch in the train's livery, its name, and a circle or square in the colour
## of each stop still to come, the next one first. While a train stands at a station,
## that station leads its line and sweeps away clockwise from twelve as the stop runs,
## as it does over the train ([RouteIcons]). Drawn rather than written out, because
## a coloured shape is the point and the debug font has none.
##
## [RouteListHud] owns it and hands it the trains every frame.
##
## A click on a line selects that train, as a click on the train itself does; a double
## click also centres the camera on it ([method Train.focus_camera]). The list takes
## every click that lands on it, so one meant for a line never reaches the track behind
## and clears the selection there.

const ROW_HEIGHT := 22.0
const SWATCH_SIZE := Vector2(30.0, 14.0)
const ICON_SIZE := 14.0
const GAP := 8.0
const NAME_WIDTH := 108.0
const FONT_SIZE := 13
const _OUTLINE := Color(1.0, 1.0, 1.0, 0.55)
const _TEXT := Color(0.92, 0.92, 0.92)

## Write each stop's name beside its shape, for telling similar colours apart. A
## presentation switch ([RouteListPanel]), so one for the whole game, like
## [member RouteIcons.mode].
static var show_names := false

var _rows: Array[Train] = []


## Lists [param trains], sorted by arrival.
func show_trains(trains: Array[Train]) -> void:
	_rows = trains.duplicate()
	_rows.sort_custom(func(a: Train, b: Train) -> bool: return a.arrival_index < b.arrival_index)
	custom_minimum_size = Vector2(_width(), maxf(float(_rows.size()), 1.0) * ROW_HEIGHT)
	queue_redraw()


func row_count() -> int:
	return _rows.size()


## The trains as listed, top to bottom.
func rows() -> Array[Train]:
	return _rows


## The train on the line under [param at], in the view's own coordinates, or null.
func train_at(at: Vector2) -> Train:
	var row := floori(at.y / ROW_HEIGHT)
	if row < 0 or row >= _rows.size() or at.x < 0.0 or at.x > size.x:
		return null
	var train := _rows[row]
	return train if is_instance_valid(train) else null


func _gui_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact"):
		return
	accept_event()
	var train := train_at((event as InputEventMouseButton).position)
	if train == null:
		return
	if (event as InputEventMouseButton).double_click:
		train.focus_camera()
	else:
		train.select()
	queue_redraw()


func _width() -> float:
	var widest := 0.0
	for train in _rows:
		var width := SWATCH_SIZE.x + GAP + NAME_WIDTH
		for point in stops_of(train):
			width += GAP + ICON_SIZE
			if show_names:
				width += _text_width(point.label()) + 2.0
		widest = maxf(widest, width)
	return widest


## The stops a line shows: the station [param train] stands at, if it does, then
## those still to come.
func stops_of(train: Train) -> Array[InterestPoint]:
	var stops: Array[InterestPoint] = []
	if train.dwelling_at != null:
		stops.append(train.dwelling_at)
	stops.append_array(train.remaining_stops())
	return stops


func _text_width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			FONT_SIZE).x


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for i in _rows.size():
		var train := _rows[i]
		if not is_instance_valid(train):
			continue
		var middle := (float(i) + 0.5) * ROW_HEIGHT
		var x := 0.0
		_draw_swatch(train, Vector2(x, middle - SWATCH_SIZE.y * 0.5))
		x += SWATCH_SIZE.x + GAP
		var label := "%s%s" % [">" if train.is_selected() else "", train.name]
		draw_string(font, Vector2(x, middle + FONT_SIZE * 0.35), label,
				HORIZONTAL_ALIGNMENT_LEFT, NAME_WIDTH, FONT_SIZE, _TEXT)
		x += NAME_WIDTH
		var stops := stops_of(train)
		for j in stops.size():
			var point := stops[j]
			x += GAP
			var left := 1.0
			if j == 0 and train.dwelling_at != null:
				left = 1.0 - train.dwell_progress()
			_draw_stop(point, Vector2(x, middle - ICON_SIZE * 0.5), left)
			x += ICON_SIZE
			if show_names:
				draw_string(font, Vector2(x + 3.0, middle + FONT_SIZE * 0.35), point.label(),
						HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, _TEXT)
				x += _text_width(point.label()) + 2.0


## The engine's colour, with its stripe across the middle if it has one.
func _draw_swatch(train: Train, at: Vector2) -> void:
	var rect := Rect2(at, SWATCH_SIZE)
	var livery := train.livery
	draw_rect(rect, livery.body if livery != null else train.body_color())
	if livery != null and livery.striped:
		var band := SWATCH_SIZE.y * 0.34
		draw_rect(Rect2(at + Vector2(0.0, (SWATCH_SIZE.y - band) * 0.5),
				Vector2(SWATCH_SIZE.x, band)), livery.stripe)
	draw_rect(rect, _OUTLINE, false, 1.0)


## [param left] is how much of the shape is left, the rest swept away clockwise from
## twelve - the stop being worked, as [RouteIcons] draws it.
func _draw_stop(point: InterestPoint, at: Vector2, left := 1.0) -> void:
	if left >= 1.0:
		if point.is_square():
			var rect := Rect2(at, Vector2.ONE * ICON_SIZE)
			draw_rect(rect, point.color())
			draw_rect(rect, _OUTLINE, false, 1.0)
		else:
			var centre := at + Vector2.ONE * ICON_SIZE * 0.5
			draw_circle(centre, ICON_SIZE * 0.5, point.color())
			draw_arc(centre, ICON_SIZE * 0.5, 0.0, TAU, 20, _OUTLINE, 1.0)
		return
	for part in wiped_shape(point.is_square(), at, left):
		draw_colored_polygon(part, point.color())
		var rim := part.duplicate()
		rim.append(part[0])
		draw_polyline(rim, _OUTLINE, 1.0)


## The outline of a stop's shape at [param at] with only [param left] of it left, cut
## clockwise from twelve: the shape clipped to the wedge that has not been swept yet.
## Empty once nothing is left.
static func wiped_shape(square: bool, at: Vector2, left: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if left <= 0.0:
		return result
	var radius := ICON_SIZE * 0.5
	var centre := at + Vector2.ONE * radius
	var shape := PackedVector2Array()
	if square:
		shape = PackedVector2Array([at, at + Vector2(ICON_SIZE, 0.0),
				at + Vector2.ONE * ICON_SIZE, at + Vector2(0.0, ICON_SIZE)])
	else:
		for i in 24:
			shape.append(centre + Vector2.from_angle(TAU * float(i) / 24.0) * radius)
	# Clockwise from twelve with screen y down: angle a is (sin a, -cos a). Out past the
	# square's corners, so the wedge's arc never cuts the shape.
	var wedge := PackedVector2Array([centre])
	var reach := radius * 2.0
	var cut := TAU * (1.0 - clampf(left, 0.0, 1.0))
	var steps := 24
	for i in steps + 1:
		var angle := lerpf(cut, TAU, float(i) / float(steps))
		wedge.append(centre + Vector2(sin(angle), -cos(angle)) * reach)
	# A convex shape clipped by one wedge: pieces, never holes.
	for part: PackedVector2Array in Geometry2D.intersect_polygons(shape, wedge):
		result.append(part)
	return result
