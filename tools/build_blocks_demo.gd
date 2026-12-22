extends SceneTree
## Builds the block-locking demo, [code]scenes/testing/blocks.tscn[/code].
##
## [codeblock]
## godot --headless --path . --script res://tools/build_blocks_demo.gd
## [/codeblock]
##
## Every case [Interlocking] has, on flat ground. Two parallel tracks with buffer stops
## at both ends, joined by a scissors crossover - two parallel blocks set straight,
## one block over the whole assembly set across. A siding off the south track whose
## exit signal looks at points set against it: locked until the points are thrown.
## A lone signal on the south track governing eastbound trains only: two blocks going
## east, one going west. A diagonal line crossing both tracks over two diamonds, so
## its blocks join theirs. Every other signal is a back-to-back pair. Four trains
## start held at reds; the two on the main tracks shuttle off the buffers, backing up
## at half speed. Like the other demos, the script is the source - a re-run
## overwrites the scene.

const Kit := preload("res://tools/scene_kit.gd")
const Track := Kit.Track

const SCENE_PATH := "res://scenes/testing/blocks.tscn"

const RAILHEAD := 0.25
const BED_DEPTH := 0.25
const GROUND_SIZE := Vector2(800.0, 260.0)
const WEST_X := -320.0
const EAST_X := 320.0
const HALF_SPACING := 2.5
const SCISSORS_X := -120.0
const LINK_LENGTH := 36.0
const SIDING_X := 120.0
const SIDING_OFFSET := 7.0
const SIDING_BEND := 40.0
const SIDING_END_X := 200.0
## The diagonal: where it starts, and the far end, south-east across both tracks.
const DIAGONAL_FROM := Vector2(180.0, -60.0)
const DIAGONAL_TO := Vector2(260.0, 60.0)
## Back-to-back pairs on both mains, west to east: outside the scissors on either
## side, then either side of the diamonds.
const MAIN_PAIRS := [-170.0, -60.0, 180.0, 260.0]
## The south main's extra pairs, either side of the siding points.
const SOUTH_PAIRS := [90.0, 160.0]
## The lone signal on the south main, governing eastbound trains only.
const LONE_X := 40.0
## Well up the siding: a train held at its exit stands clear of the south main, which
## the S-bend only leaves 3.4 m behind at about 25 m. Nearer, a train held at the red
## fouls the main, and blocks do not model fouling at turnouts.
const SIDING_SIGNAL := 30.0
const DIAGONAL_PAIRS := [45.0, 100.0]

const TOWARDS_END := RailSignal.Governs.TOWARDS_RAIL_END
const TOWARDS_START := RailSignal.Governs.TOWARDS_RAIL_START
const DIVERGE_START := Turnout.DivergeTowards.RAIL_START
const DIVERGE_END := Turnout.DivergeTowards.RAIL_END
const BRANCH_START := Turnout.RailEnd.START
const BRANCH_END := Turnout.RailEnd.END

const _STOCK := {
	"passenger": ["res://rolling_stock/passenger_locomotive.tres", "loco_passenger"],
	"freight": ["res://rolling_stock/freight_locomotive.tres", "loco_freight"],
	"shunting": ["res://rolling_stock/shunting_locomotive.tres", "loco_shunting"],
	"coach": ["res://rolling_stock/coach.tres", "wagon_coach"],
	"freight_wagon": ["res://rolling_stock/freight_wagon.tres", "wagon_freight"],
}

var _curves: Dictionary[String, Curve3D] = {}
var _rail_order: Array[String] = []
var _turnouts: Array[Dictionary] = []
var _compounds: Array[Dictionary] = []
var _crossings: Array[Dictionary] = []
var _signals: Array[Dictionary] = []


func _initialize() -> void:
	_place_rails()
	_place_junctions()
	_place_signals()
	if not Kit.write_scene(SCENE_PATH, _scene_text()):
		quit(1)
		return
	print("Wrote %s: %d rails, %d signals" % [SCENE_PATH, _rail_order.size(), _signals.size()])
	quit(0)


func _add(rail: String, track: Track) -> void:
	_curves[rail] = Kit.curve(track, RAILHEAD)
	_rail_order.append(rail)


func _distance(rail: String, point: Vector2) -> float:
	return _curves[rail].get_closest_offset(Kit.world(point, RAILHEAD))


func _place_rails() -> void:
	var north := -HALF_SPACING
	var south := HALF_SPACING
	_add("NorthMain", Track.new(Vector2(WEST_X, north), 0.0).line_to_x(EAST_X))
	_add("SouthMain", Track.new(Vector2(WEST_X, south), 0.0).line_to_x(EAST_X))
	_add("ScissorsDown", Track.new(Vector2(SCISSORS_X, north), 0.0)
			.to(Vector2(SCISSORS_X + LINK_LENGTH, south), 0.0))
	_add("ScissorsUp", Track.new(Vector2(SCISSORS_X, south), 0.0)
			.to(Vector2(SCISSORS_X + LINK_LENGTH, north), 0.0))
	_add("Siding", Track.new(Vector2(SIDING_X, south), 0.0)
			.to(Vector2(SIDING_X + SIDING_BEND, south + SIDING_OFFSET), 0.0)
			.line_to_x(SIDING_END_X))
	var heading := rad_to_deg((DIAGONAL_TO - DIAGONAL_FROM).angle())
	_add("Diagonal", Track.new(DIAGONAL_FROM, heading)
			.line(DIAGONAL_FROM.distance_to(DIAGONAL_TO)))


func _place_junctions() -> void:
	var north := -HALF_SPACING
	var south := HALF_SPACING
	var parent := "Compounds/Scissors"
	_compounds.append({"name": "Scissors", "kind": CompoundTurnout.Kind.DOUBLE_CROSSOVER,
			"members": [
		_turnout("NorthWest", parent, "NorthMain", _distance("NorthMain",
				Vector2(SCISSORS_X, north)), DIVERGE_END, "ScissorsDown", BRANCH_START),
		_turnout("SouthEast", parent, "SouthMain", _distance("SouthMain",
				Vector2(SCISSORS_X + LINK_LENGTH, south)), DIVERGE_START, "ScissorsDown",
				BRANCH_END),
		_turnout("SouthWest", parent, "SouthMain", _distance("SouthMain",
				Vector2(SCISSORS_X, south)), DIVERGE_END, "ScissorsUp", BRANCH_START),
		_turnout("NorthEast", parent, "NorthMain", _distance("NorthMain",
				Vector2(SCISSORS_X + LINK_LENGTH, north)), DIVERGE_START, "ScissorsUp",
				BRANCH_END),
	]})
	var middle := Vector2(SCISSORS_X + LINK_LENGTH * 0.5, 0.0)
	_crossings.append({"name": "ScissorsMiddle", "a": "ScissorsDown",
			"distance_a": _distance("ScissorsDown", middle), "b": "ScissorsUp",
			"distance_b": _distance("ScissorsUp", middle)})
	_turnouts.append(_turnout("SidingPoints", "Turnouts", "SouthMain",
			_distance("SouthMain", Vector2(SIDING_X, south)), DIVERGE_END, "Siding",
			BRANCH_START))
	# The diagonal crosses each main where its own z is the main's.
	for main: String in ["NorthMain", "SouthMain"]:
		var z := -HALF_SPACING if main == "NorthMain" else HALF_SPACING
		var along := (z - DIAGONAL_FROM.y) / (DIAGONAL_TO.y - DIAGONAL_FROM.y)
		var point := DIAGONAL_FROM.lerp(DIAGONAL_TO, along)
		_crossings.append({"name": "Diamond%s" % main.trim_suffix("Main"), "a": main,
				"distance_a": _distance(main, point), "b": "Diagonal",
				"distance_b": _distance("Diagonal", point)})


func _turnout(name: String, parent: String, main: String, distance: float, diverge: int,
		branch: String, end: int) -> Dictionary:
	return {"name": name, "parent": parent, "main": main, "distance": distance,
			"diverge": diverge, "branch": branch, "end": end}


func _place_signals() -> void:
	for main: String in ["NorthMain", "SouthMain"]:
		var z := -HALF_SPACING if main == "NorthMain" else HALF_SPACING
		var xs: Array[float] = []
		xs.assign(MAIN_PAIRS)
		if main == "SouthMain":
			xs.append_array(SOUTH_PAIRS)
		for x in xs:
			_pair("%s%d" % [main.trim_suffix("Main"), roundi(x)], main,
					_distance(main, Vector2(x, z)))
	_signals.append({"name": "SouthLoneEast", "rail": "SouthMain",
			"distance": _distance("SouthMain", Vector2(LONE_X, HALF_SPACING)),
			"governs": TOWARDS_END})
	_signals.append({"name": "SidingExit", "rail": "Siding", "distance": SIDING_SIGNAL,
			"governs": TOWARDS_START})
	_signals.append({"name": "SidingEntry", "rail": "Siding", "distance": SIDING_SIGNAL,
			"governs": TOWARDS_END})
	for at: float in DIAGONAL_PAIRS:
		_pair("Diagonal%d" % roundi(at), "Diagonal", at)


## Two signals back to back: one for each direction of travel.
func _pair(stem: String, rail: String, distance: float) -> void:
	var is_diagonal := rail == "Diagonal"
	_signals.append({"name": stem + ("South" if is_diagonal else "East"), "rail": rail,
			"distance": distance, "governs": TOWARDS_END})
	_signals.append({"name": stem + ("North" if is_diagonal else "West"), "rail": rail,
			"distance": distance, "governs": TOWARDS_START})


func _scene_text() -> String:
	var lines := PackedStringArray()
	lines.append("[gd_scene format=3]")
	lines.append("")
	for entry: Array in [
		["Script", "res://scripts/world/ground.gd", "ground"],
		["Script", "res://scripts/rails/rail.gd", "rail"],
		["Script", "res://scripts/trains/train.gd", "train"],
		["Script", "res://scripts/trains/wagon_type.gd", "wagon_type"],
		["Script", "res://scripts/rails/turnout.gd", "turnout"],
		["Script", "res://scripts/rails/compound_turnout.gd", "compound"],
		["Script", "res://scripts/rails/crossing.gd", "crossing"],
		["Script", "res://scripts/rails/rail_signal.gd", "signal"],
		["Script", "res://scripts/track/track_mesher.gd", "mesher"],
		["Script", "res://scripts/debug/camera_rig.gd", "camera"],
		["Script", "res://scripts/debug/train_debug_panel.gd", "train_panel"],
		["Script", "res://scripts/debug/turnout_debug_panel.gd", "turnout_panel"],
		["Script", "res://scripts/debug/signal_debug_panel.gd", "signal_panel"],
		["Script", "res://scripts/ui/marker_overlay.gd", "overlay"],
		["Script", "res://scripts/debug/debug_column.gd", "debug_column"],
	]:
		lines.append('[ext_resource type="%s" path="%s" id="%s"]' % entry)
	for stock: String in _STOCK:
		lines.append('[ext_resource type="Resource" path="%s" id="%s"]' % _STOCK[stock])
	lines.append("")
	lines.append_array(Kit.environment_text())
	for rail in _rail_order:
		lines.append_array(Kit.curve_text(rail, _curves[rail]))

	lines.append('[node name="BlocksDemo" type="Node3D"]')
	lines.append("")
	lines.append_array(Kit.world_environment_and_sun_text(500.0))
	lines.append('[node name="Ground" type="MeshInstance3D" parent="." groups=["snap_surface"]]')
	lines.append('script = ExtResource("ground")')
	lines.append("size = Vector2(%s, %s)" % [Kit.num(GROUND_SIZE.x), Kit.num(GROUND_SIZE.y)])
	lines.append("subdivisions = 100")
	lines.append("hill_height = 0.0")
	lines.append("")

	lines.append_array(Kit.rails_text(_rail_order, "rail", BED_DEPTH))
	lines.append_array(Kit.turnouts_text(_turnouts, _compounds, "turnout", "compound"))
	lines.append_array(Kit.crossings_text(_crossings, "crossing"))
	lines.append_array(Kit.signals_text(_signals, "signal"))
	lines.append_array(Kit.trains_text([
		{"name": "NorthTrain", "rail": "NorthMain", "distance": 40, "facing": 1, "speed": 12,
				"end": Train.EndBehavior.REVERSE, "locomotive": "passenger",
				"wagons": ["coach"], "load": 0.0},
		{"name": "SouthTrain", "rail": "SouthMain", "distance": 40, "facing": 1, "speed": 10,
				"end": Train.EndBehavior.REVERSE, "locomotive": "freight",
				"wagons": ["freight_wagon"], "load": 1.0},
		{"name": "SidingTrain", "rail": "Siding", "distance": 60, "facing": -1, "speed": 8,
				"end": Train.EndBehavior.STOP, "locomotive": "shunting", "wagons": [],
				"load": 0.0},
		{"name": "DiagonalTrain", "rail": "Diagonal", "distance": 18, "facing": 1,
				"speed": 8, "end": Train.EndBehavior.REVERSE, "locomotive": "shunting",
				"wagons": [], "load": 0.0},
	], "train", "wagon_type", _STOCK))

	lines.append('[node name="Track" type="Node3D" parent="."]')
	lines.append('script = ExtResource("mesher")')
	lines.append("")
	lines.append_array(Kit.camera_and_ui_text({"script": "camera", "origin": Vector3i(0, 0, 0),
			"yaw": 0.0, "pitch": -55.0, "zoom": 420.0, "max_zoom": 900.0}, "debug_column", [
		["TrainDebugPanel", "train_panel", false],
		["TurnoutDebugPanel", "turnout_panel", true],
		["SignalDebugPanel", "signal_panel", true],
	], "overlay"))
	return "\n".join(lines)
