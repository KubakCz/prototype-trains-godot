class_name BlocksDemoCase
extends TestCase
## Fixture for [code]scenes/testing/blocks.tscn[/code], the block-locking demo:
## two parallel mains 5 m apart from x -320 to 320 (a rail distance is x + 320),
## joined by the scissors at x -120..-84, a siding off the south main at x 120, a
## lone eastbound signal on the south main at x 40, a diagonal crossing both mains
## over two diamonds, and back-to-back pairs of signals everywhere else.
##
## A fresh copy for every test, with the [Interlocking]'s settings - statics, so
## they outlive a scene - put back to their defaults before and after it, and any
## ctrl press released. The four trains are stopped and turned to face the buffer
## stop nearest them, out of every signal's approach, so a test starts from track
## with nothing approaching anything and puts trains where it wants them.
##
## Lives under [code]tests/support[/code] because the runner only collects
## [code]*_test.gd[/code].

const DEMO_SCENE := "res://scenes/testing/blocks.tscn"
## A rail distance on either main from an x coordinate.
const MAIN_START_X := -320.0

var demo: Node
var north: Rail
var south: Rail
var siding: Rail
var diagonal: Rail
var scissors: CompoundTurnout
var siding_points: Turnout
var diamond_north: Crossing
var diamond_south: Crossing

## Passenger locomotive and a coach.
var north_train: Train
## Freight locomotive and a loaded wagon.
var south_train: Train
## A lone shunting locomotive, in the siding.
var siding_train: Train
## A lone shunting locomotive, on the diagonal.
var diagonal_train: Train


func before_each() -> void:
	restore_defaults()
	demo = await load_scene(DEMO_SCENE)
	north = demo.get_node("Rails/NorthMain")
	south = demo.get_node("Rails/SouthMain")
	siding = demo.get_node("Rails/Siding")
	diagonal = demo.get_node("Rails/Diagonal")
	scissors = demo.get_node("Compounds/Scissors")
	siding_points = demo.get_node("Turnouts/SidingPoints")
	diamond_north = demo.get_node("Crossings/DiamondNorth")
	diamond_south = demo.get_node("Crossings/DiamondSouth")
	north_train = demo.get_node("Trains/NorthTrain")
	south_train = demo.get_node("Trains/SouthTrain")
	siding_train = demo.get_node("Trains/SidingTrain")
	diagonal_train = demo.get_node("Trains/DiagonalTrain")
	park(north_train, north, 40.0, -1)
	park(south_train, south, 40.0, -1)
	park(siding_train, siding, 60.0, 1)
	park(diagonal_train, diagonal, 18.0, -1)
	for rail_signal in rail_signals():
		rail_signal.aspect = RailSignal.Aspect.DANGER
	await physics_frames(2)


func after_each() -> void:
	restore_defaults()
	# Selection is the class's, not the scene's, so it outlives the demo.
	Train.clear_selection()


## The interlocking's defaults, and ctrl let go.
static func restore_defaults() -> void:
	Interlocking.locking_enabled = true
	Interlocking.auto_stop_enabled = true
	Interlocking.put_back = Interlocking.PutBack.APPROACH_LOCKED
	Interlocking.ctrl_override = Interlocking.CtrlOverride.ALL_BUT_STEALING
	Input.action_release(&"override_lock")


func locking() -> Interlocking:
	return Interlocking.instance


## A signal by its node name, e.g. [code]North-170East[/code].
func sig(signal_name: String) -> RailSignal:
	return demo.get_node("Signals/%s" % signal_name)


func rail_signals() -> Array[RailSignal]:
	var found: Array[RailSignal] = []
	for node in demo.get_node("Signals").get_children():
		var rail_signal := node as RailSignal
		if rail_signal != null:
			found.append(rail_signal)
	return found


func trains() -> Array[Train]:
	return [north_train, south_train, siding_train, diagonal_train]


## A main's rail distance at [param x].
static func at_x(x: float) -> float:
	return x - MAIN_START_X


## Puts [param train] down standing, its middle at [param at], nose towards
## [param facing], throttle shut.
func park(train: Train, rail: Rail, at: float, facing: int) -> void:
	train.throttle = 0
	train.current_speed = 0.0
	train.rail = rail
	train.distance = at
	train.facing = facing


## Puts [param train] down with its nose [param short] metres short of
## [param target] on [param rail], going [param direction] nose first at
## [param speed] - a rolling start, or standing at 0 with the throttle still open.
func place_nose(train: Train, rail: Rail, target: float, direction: int, short: float,
		speed: float) -> void:
	train.rail = rail
	train.distance = target - direction * (short + train.half_length())
	train.facing = direction
	train.throttle = 1
	train.roll(speed)
	if speed <= 0.0:
		train.current_speed = 0.0


## Whether [param spans] cover [param at] on [param rail].
static func covers(spans: Array[TrackWalker.Span], rail: Rail, at: float) -> bool:
	for span in spans:
		if span.covers(rail, at):
			return true
	return false


## How far the nose is past [param target] going [param direction] along its rail:
## negative while still short of it.
static func nose_past(train: Train, target: float, direction: int) -> float:
	return (train.distance + train.facing * train.half_length() - target) * direction


## How far the tail is past [param target], the same way.
static func tail_past(train: Train, target: float, direction: int) -> float:
	return (train.distance - train.facing * train.half_length() - target) * direction


func drive(count: int) -> void:
	await physics_frames(count)


## Drives until [param done] says so, at most [param limit] frames. Whether it got
## there.
func drive_until(done: Callable, limit := 3600) -> bool:
	for _i in limit:
		if bool(done.call()):
			return true
		await physics_frames(1)
	return bool(done.call())


## A block in one line: its spans and where it ends.
static func describe(block: Interlocking.Block) -> String:
	var parts: PackedStringArray = []
	for span in block.spans:
		parts.append("%s %.1f..%.1f" % [span.rail.name, span.from, span.to])
	return "[%s]%s" % [", ".join(parts),
			" unconnected at %s" % block.unconnected.name if block.unconnected != null else ""]


func state(train: Train) -> String:
	return "%s on %s @ %.1f facing %+d throttle %+d %.1f m/s%s" % [train.name, train.rail.name,
			train.distance, train.facing, train.throttle, train.current_speed,
			" (wrecked)" if train.derailed else ""]
