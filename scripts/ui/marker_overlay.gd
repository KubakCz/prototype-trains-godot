class_name MarkerOverlay
extends Control
## The floating layer: one [TrackMarkerWidget] for every [RailSignal], every
## [Turnout], every [CompoundTurnout] and every [InterestPoint] in the level, kept
## from covering each other and collapsed when there are too many of them to read.
##
## A turnout that is a member of a compound assembly gets no widget of its own:
## the assembly's is the single control the player sees for all of its points.
##
## Signals and turnouts share one overlay rather than having one each, because
## de-cluttering only works if it knows about every widget on screen - two
## separate overlays would each lay its own markers out neatly and then draw them
## on top of the other's.
##
## Two things are still unsettled and so are switchable at runtime rather than
## decided here:
##
## - [member mode] - the candidate ways of presenting a turnout, inherited from
##   step 2, and [member turnout_caption] - what its miniature is labelled with.
## - [member signal_style] - how a signal's widget is drawn - and
##   [member signal_collapse] / [member turnout_collapse] - what makes a signal's or a
##   turnout's widget collapse to a point. Every rule is implemented for both; the
##   defaults are step 8's, which one a dispatcher actually wants is a question for
##   a camera and a human.

## The candidate ways of presenting a turnout. Step 2's, less the name/position
## badge, which never worked.
enum Mode {
	## The 3D legs alone, and no floating widget.
	LEGS_3D,
	## 3D legs plus a miniature of the real layout.
	LEGS_AND_SCHEMATIC,
	## The miniature carrying the whole job, with nothing drawn on the track.
	SCHEMATIC_ONLY,
}

## What makes a widget collapse to a point. Hovering a collapsed widget opens it
## again under every rule but [constant ALWAYS].
enum Collapse {
	## Full size up to [member collapse_distance] metres, a dot past it.
	WHEN_FAR,
	## The widget shrinks as the camera pulls back, and collapses once it would
	## be smaller than [member min_scale].
	WITH_DISTANCE,
	## Everything stays expanded whatever the distance; only widgets that cannot
	## be given a clear place on screen collapse.
	WHEN_CROWDED,
	## Always a point, even under the pointer: hovering only brightens its outline,
	## so it is clear which one a click will change. The signals' default - an
	## arrowhead already says everything the player clicks a signal for.
	ALWAYS,
	## A point until the pointer is on it, then the whole widget. The turnouts'
	## default.
	UNTIL_HOVER,
}

## How many times a widget may be pushed clear of its neighbours before the
## layout gives up on it. A cluster deeper than this is a crowd, not a layout
## problem.
const _MAX_PUSHES := 24

## How many rounds [constant Collapse.WHEN_CROWDED] gets to work out how much of
## the crowd it can afford to expand. Bounded because a hovered widget refuses to
## collapse, so a round can legitimately make no progress.
const _MAX_COLLAPSE_ROUNDS := 6

## The block highlight: a purple ribbon a little wider than the track, lifted clear
## of the turnouts' own route bands.
const BLOCK_COLOR := Color(0.62, 0.3, 0.95)
const BLOCK_LIFT := 0.8
const BLOCK_HALF_WIDTH := 1.1

@export var camera: Camera3D
## Turnouts in this group get a widget.
@export var turnout_group: StringName = &"turnouts"
## Signals in this group get a widget.
@export var signal_group: StringName = &"signals"
## Compound turnouts in this group get a widget, and their members do not.
@export var compound_group: StringName = &"compound_turnouts"
## Stations and outside connections in this group get a badge.
@export var interest_group: StringName = InterestPoint.GROUP
@export var mode := Mode.LEGS_AND_SCHEMATIC: set = _set_mode
## The text under a turnout's or an assembly's miniature, in every mode that
## shows one.
@export var turnout_caption := SchematicMarkerWidget.Caption.NO_TEXT
@export var signal_style := SignalWidget.Style.ARROW: set = _set_signal_style

@export_group("Collapsing")
## The rule for signals' widgets.
@export var signal_collapse := Collapse.ALWAYS
## The rule for turnouts' and compound assemblies' widgets. Stations' and
## connections' badges never collapse.
@export var turnout_collapse := Collapse.UNTIL_HOVER
## Metres past which [constant Collapse.WHEN_FAR] collapses a widget.
@export var collapse_distance := 120.0
## The camera distance at which [constant Collapse.WITH_DISTANCE] draws a widget
## at full size. Past it the widget shrinks in proportion.
@export var reference_distance := 55.0
## How small [constant Collapse.WITH_DISTANCE] lets a widget get before it
## collapses instead.
@export var min_scale := 0.6

@export_group("Layout")
## Pixels left between two widgets that had to be separated.
@export var widget_gap := 6.0

## Widget per subject - a [Turnout], a [CompoundTurnout], a [RailSignal] or an
## [InterestPoint]. Subjects are re-read every frame, since a level may add or remove
## them, but their widgets are kept.
var _widgets: Dictionary[Node, TrackMarkerWidget] = {}
## The block under the pointer, drawn along the rails ([Interlocking]).
var _highlight: MeshInstance3D


func _ready() -> void:
	# The overlay itself spans the screen but must not swallow clicks; only the
	# widgets are interactive.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	_sync_widgets()
	_apply_styles()
	_apply_interlocking()
	_layout()


#region Presentation switches
## Steps to the next turnout presentation. Bound to a key by the debug panel.
func cycle_mode() -> void:
	mode = ((mode + 1) % Mode.size()) as Mode


func cycle_turnout_caption() -> void:
	turnout_caption = ((turnout_caption + 1)
			% SchematicMarkerWidget.Caption.size()) as SchematicMarkerWidget.Caption


func cycle_signal_style() -> void:
	signal_style = ((signal_style + 1) % SignalWidget.Style.size()) as SignalWidget.Style


func cycle_signal_collapse() -> void:
	signal_collapse = ((signal_collapse + 1) % Collapse.size()) as Collapse


func cycle_turnout_collapse() -> void:
	turnout_collapse = ((turnout_collapse + 1) % Collapse.size()) as Collapse


func mode_label() -> String:
	return Mode.keys()[mode]


func turnout_caption_label() -> String:
	return SchematicMarkerWidget.Caption.keys()[turnout_caption]


func signal_style_label() -> String:
	return SignalWidget.Style.keys()[signal_style]


func signal_collapse_label() -> String:
	return _collapse_label(signal_collapse)


func turnout_collapse_label() -> String:
	return _collapse_label(turnout_collapse)


func _collapse_label(rule: Collapse) -> String:
	match rule:
		Collapse.WHEN_FAR:
			return "WHEN_FAR (past %.0f m)" % collapse_distance
		Collapse.WITH_DISTANCE:
			return "WITH_DISTANCE (full size at %.0f m)" % reference_distance
		_:
			return Collapse.keys()[rule]


## The rule [param widget] collapses by: the signals' or the turnouts'.
func collapse_rule_for(widget: TrackMarkerWidget) -> Collapse:
	return signal_collapse if widget is SignalWidget else turnout_collapse
#endregion


#region Widgets
## The widget for one [Turnout], [CompoundTurnout], [RailSignal] or [InterestPoint], or
## null before the overlay has caught up with a subject that was just added to the level.
func widget_for(subject: Node) -> TrackMarkerWidget:
	return _widgets.get(subject)


## The subject whose floating widget the pointer is over, or null. Only the widget
## layer is asked - the 3D marker under it answers for itself, because a mode that
## hides the widget still has a clickable model. Never an [InterestPoint]: its badge
## lets the pointer through.
func hovered_subject() -> Node:
	for subject in _widgets:
		var widget := _widgets[subject]
		if widget.visible and widget.is_pointer_over():
			return subject
	return null


## The subject the pointer is over, on its widget or on its 3D model, or null.
## A member's marker answers for its assembly, which is what a click on it cycles.
func pointed_subject() -> Node:
	var subject := hovered_subject()
	if subject != null:
		return subject
	for candidate in _widgets:
		if candidate is InterestPoint or not candidate.has_method(&"is_pointer_over"):
			continue
		var over: bool = candidate.call(&"is_pointer_over")
		if over:
			return candidate
	return null


## Every widget the overlay currently owns, laid out or not.
func widgets() -> Array[TrackMarkerWidget]:
	var found: Array[TrackMarkerWidget] = []
	found.assign(_widgets.values())
	return found


func _sync_widgets() -> void:
	var subjects := _collect_subjects()
	for subject in subjects:
		if not _widgets.has(subject):
			_widgets[subject] = _make_widget(subject)
	for subject in _widgets.keys():
		if subject not in subjects:
			_widgets[subject].queue_free()
			_widgets.erase(subject)


func _collect_subjects() -> Array[Node]:
	var found: Array[Node] = []
	for node in get_tree().get_nodes_in_group(turnout_group):
		var turnout := node as Turnout
		if turnout != null and turnout.assembly == null:
			found.append(turnout)
	found.append_array(get_tree().get_nodes_in_group(compound_group))
	found.append_array(get_tree().get_nodes_in_group(signal_group))
	found.append_array(get_tree().get_nodes_in_group(interest_group))
	return found


func _make_widget(subject: Node) -> TrackMarkerWidget:
	var turnout := subject as Turnout
	var compound := subject as CompoundTurnout
	var point := subject as InterestPoint
	var widget: TrackMarkerWidget
	if turnout != null:
		var turnout_widget := TurnoutWidget.new()
		turnout_widget.turnout = turnout
		widget = turnout_widget
	elif compound != null:
		var compound_widget := CompoundTurnoutWidget.new()
		compound_widget.compound = compound
		widget = compound_widget
	elif point != null:
		var point_widget := InterestPointWidget.new()
		point_widget.point = point
		widget = point_widget
	else:
		var signal_widget := SignalWidget.new()
		signal_widget.rail_signal = subject as RailSignal
		widget = signal_widget
	widget.name = "Widget_%s" % subject.name
	widget.camera = camera
	add_child(widget)
	return widget


## Pushes the interlocking's state onto the widgets - the padlock on whatever a click
## would be refused on, and the hover look on the green that clearing the signal
## under the pointer would put back - and draws the pointed-at block.
func _apply_interlocking() -> void:
	var locking := Interlocking.instance
	var pointed := pointed_subject()
	var marked: Array[RailSignal] = []
	var pointed_signal := pointed as RailSignal
	if locking != null and pointed_signal != null:
		marked = locking.would_put_back(pointed_signal, Input.is_action_pressed(&"override_lock"))
	for subject in _widgets:
		var widget := _widgets[subject]
		widget.locked = (locking != null and not subject is InterestPoint
				and locking.lock_of(subject) != Interlocking.Lock.NONE)
		widget.marked = subject is RailSignal and (subject as RailSignal) in marked
	_draw_block(locking, pointed)


## The purple lines along the block of [param subject]; nothing when it is null.
func _draw_block(locking: Interlocking, subject: Node) -> void:
	if camera == null:
		return
	if subject == null or locking == null or subject is InterestPoint:
		if _highlight != null:
			_highlight.visible = false
		return
	_highlight = DebugLines.ensure_instance(camera, _highlight, "BlockHighlight", true)
	_highlight.visible = true
	_highlight.global_transform = Transform3D.IDENTITY
	var mesh := _highlight.mesh as ImmediateMesh
	if mesh == null:
		mesh = ImmediateMesh.new()
		_highlight.mesh = mesh
	mesh.clear_surfaces()
	var spans := locking.highlight_spans(subject)
	if spans.is_empty():
		return
	# A solid ribbon rather than lines: a one-pixel band vanishes at any useful zoom.
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, DebugLines.material(true))
	for span in spans:
		var count := TrackOverlay.sample_count(absf(span.to - span.from))
		var previous_left := Vector3.ZERO
		var previous_right := Vector3.ZERO
		for i in count + 1:
			var at := lerpf(span.from, span.to, float(i) / count)
			var centre := span.rail.sample_position(at) + Vector3.UP * BLOCK_LIFT
			var side := span.rail.sample_transform(at).basis.x * BLOCK_HALF_WIDTH
			var left := centre - side
			var right := centre + side
			if i > 0:
				# Both windings: the line material culls back faces.
				for corner: Vector3 in [previous_left, previous_right, right,
						previous_left, right, left, previous_left, right, previous_right,
						previous_left, left, right]:
					mesh.surface_set_color(BLOCK_COLOR)
					mesh.surface_add_vertex(corner)
			previous_left = left
			previous_right = right
	mesh.surface_end()


## Pushes the current presentation onto every widget, and onto the turnouts
## themselves - the 3D legs are the turnout's own draw, not the overlay's.
func _apply_styles() -> void:
	var wants_legs := mode != Mode.SCHEMATIC_ONLY
	var wants_turnout_widget := mode != Mode.LEGS_3D
	for subject in _widgets:
		var widget := _widgets[subject]
		var schematic := widget as SchematicMarkerWidget
		if schematic != null:
			_set_legs(subject, wants_legs)
			schematic.suppressed = not wants_turnout_widget
			schematic.caption = turnout_caption
		elif widget is SignalWidget:
			(widget as SignalWidget).style = signal_style
#endregion


#region Layout
func _layout() -> void:
	var viewport := get_viewport_rect().size
	var shown: Array[TrackMarkerWidget] = []
	for subject in _widgets:
		var widget := _widgets[subject]
		if widget.suppressed or not widget.track_camera():
			widget.visible = false
			continue
		widget.visible = true
		shown.append(widget)

	for widget in shown:
		_apply_collapse(widget)
	_arrange(shown, viewport)
	_restack(shown)
	queue_redraw()


func _arrange(shown: Array[TrackMarkerWidget], viewport: Vector2) -> void:
	for _round in _MAX_COLLAPSE_ROUNDS:
		var stuck := _separate(shown, viewport)
		# The rule's whole definition: expand everything that fits, and collapse
		# what could not be given a clear place even after being shifted. One
		# round is not enough - collapsing frees room, and how much it frees
		# decides how many of the rest can stay open.
		var collapsing := false
		for widget in stuck:
			if (collapse_rule_for(widget) == Collapse.WHEN_CROWDED
					and not widget.is_pointer_over() and widget.collapsible()):
				widget.collapsed = true
				collapsing = true
		# Only badges this rule may not collapse are left without room: nothing more
		# to free.
		if not collapsing:
			return


## Draw order, which for a [Control] is child order: dots, then open badges, then
## whatever the pointer is on.
##
## Collapsed widgets take no part in [method _separate], so a dot may well land
## on top of a badge - and it was doing, hiding the very thing the layout had
## worked to keep readable. The reverse costs nothing: a badge over a dot hides
## only a point the badge is already standing next to. The hovered widget goes
## last because it is the one the player is asking about.
func _restack(shown: Array[TrackMarkerWidget]) -> void:
	var order: Array[TrackMarkerWidget] = []
	for tier in 3:
		for widget in shown:
			if _stack_tier(widget) == tier:
				order.append(widget)
	# Back to front, so each widget lands in a slot the ones after it have already
	# taken. Hidden widgets are left with the low indices; they draw nothing.
	var slot := get_child_count() - 1
	for i in range(order.size() - 1, -1, -1):
		if order[i].get_index() != slot:
			move_child(order[i], slot)
		slot -= 1


func _stack_tier(widget: TrackMarkerWidget) -> int:
	if widget.is_pointer_over():
		return 2
	return 0 if widget.collapsed else 1


## Every rule but [constant Collapse.WHEN_CROWDED], which collapses in [method _arrange].
func _apply_collapse(widget: TrackMarkerWidget) -> void:
	var widget_scale := 1.0
	var collapse := false
	var rule := collapse_rule_for(widget)
	# What the mouse is on is readable - except under the one rule that says a
	# widget is never more than its point.
	var hover_opens := rule != Collapse.ALWAYS
	if widget.collapsible() and not (hover_opens and (widget.is_pointer_over() or widget.marked)):
		match rule:
			Collapse.WHEN_FAR:
				collapse = widget.camera_distance > collapse_distance
			Collapse.WITH_DISTANCE:
				var wanted := clampf(reference_distance / maxf(widget.camera_distance, 1.0),
						0.0, 1.0)
				widget_scale = maxf(wanted, min_scale)
				collapse = wanted < min_scale
			Collapse.ALWAYS, Collapse.UNTIL_HOVER:
				collapse = true
	widget.set_widget_scale(widget_scale)
	widget.collapsed = collapse


## Stacks overlapping widgets upwards, and reports the ones that ran out of
## screen doing it.
##
## Lowest anchor first (after whatever the pointer is on), because on a dispatcher's camera the lowest marker on
## screen is usually the nearest one: it keeps the place it asked for and the
## ones behind it climb above it. The leader lines are what stop that reading as
## a scramble - a widget shifted 60 px up the screen still visibly belongs to its
## own signal.
##
## Collapsed widgets take no part in this. A dot is already the answer to "there
## is no room to show this properly", and moving it off its own marker to make
## space for a badge would be losing the one thing it still says: where the
## signal is. So the layout's promise is about the widgets that are readable -
## no two open badges cover each other.
func _separate(widgets: Array[TrackMarkerWidget], viewport: Vector2) -> Array[TrackMarkerWidget]:
	var order: Array[TrackMarkerWidget] = widgets.duplicate()
	# The hovered widget first, so it keeps the place it asked for: pushed off the
	# pointer, a widget that opened on hover would fold again under it and open again
	# next frame - which a badge that never collapses, lower on screen, used to do.
	order.sort_custom(func(a: TrackMarkerWidget, b: TrackMarkerWidget) -> bool:
			if a.is_pointer_over() != b.is_pointer_over():
				return a.is_pointer_over()
			return a.anchor_screen.y > b.anchor_screen.y)
	var placed: Array[Rect2] = []
	var stuck: Array[TrackMarkerWidget] = []
	for widget in order:
		var rect := widget.desired_rect(viewport)
		if widget.collapsed:
			widget.place_at(rect.position)
			continue
		for _push in _MAX_PUSHES:
			var hit := _first_overlap(placed, rect)
			if hit < 0:
				break
			rect.position.y = placed[hit].position.y - rect.size.y - widget_gap
		if rect.position.y < 0.0:
			rect.position.y = 0.0
			stuck.append(widget)
		placed.append(rect)
		widget.place_at(rect.position)
	return stuck


## Index of the first already-placed rect [param rect] would sit too close to,
## or -1. Grown by the gap on both sides, so widgets end up separated rather than
## merely not intersecting.
func _first_overlap(placed: Array[Rect2], rect: Rect2) -> int:
	for i in placed.size():
		if placed[i].grow(widget_gap).intersects(rect):
			return i
	return -1


## Every leader line, drawn by the overlay rather than by the widgets themselves.
## A parent draws before its children, so a line drawn here is behind every badge
## on screen instead of only behind the one it belongs to.
func _draw() -> void:
	for subject in _widgets:
		var widget := _widgets[subject]
		if not widget.visible or not widget.is_alive():
			continue
		draw_line(widget.leader_start(), widget.leader_end(), widget.leader_color(), 1.0)
#endregion


func _set_mode(value: Mode) -> void:
	mode = value
	if is_inside_tree():
		# Legs are the turnout's own draw, so a mode that hides them has to say
		# so immediately rather than waiting for the next frame.
		for subject in _widgets:
			_set_legs(subject, mode != Mode.SCHEMATIC_ONLY)


## The 3D legs are the turnout's own draw - or, for an assembly, the assembly's,
## which draws the routes through all of its members at once.
func _set_legs(subject: Node, shown: bool) -> void:
	var turnout := subject as Turnout
	if turnout != null:
		turnout.debug_draw = shown
	var compound := subject as CompoundTurnout
	if compound != null:
		compound.debug_draw = shown


func _set_signal_style(value: SignalWidget.Style) -> void:
	signal_style = value
	if not is_inside_tree():
		return
	for subject in _widgets:
		var widget := _widgets[subject] as SignalWidget
		if widget != null:
			widget.style = value
