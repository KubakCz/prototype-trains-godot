class_name GameRound
extends Node
## One play of a level: the points, the clock, and - in a mode that has one - the end.
##
## A point is one train reaching one interest point of its route: +1 for every station
## it stops at ([signal Train.reached]), and +1 for leaving by its destination, but only
## when it missed no station on the way ([signal Train.route_finished]). The point a
## train was put down at gives nothing; a route's entries are not among its stops.
##
## The clock is game time - the physics [code]delta[/code], so it stops while the tree
## is paused and runs fast when the tests speed the engine up. [enum Mode] decides what
## ends the round; the level's [TrainSpawner] says how long a Timed round lasts and what
## a Target Score round plays for. Nothing here draws: [RoundUi] shows it, and pauses the
## game when the round is over.

enum Mode {
	## Nothing stops the round.
	ENDLESS,
	## As many points as possible before [member time_limit] runs out.
	TIMED,
	## [member target_score] points as fast as possible.
	TARGET_SCORE,
}

## What a Timed round lasts, and a Target Score round plays for, on a level with no
## spawner. The same as [TrainSpawner]'s own defaults, which cannot name these: this names it.
const DEFAULT_TIME_LIMIT := 300.0
const DEFAULT_TARGET_SCORE := 20

signal points_changed(points: int)
## The round is over: the time ran out, or the target was reached.
signal ended

@export var mode := Mode.ENDLESS
## Seconds a Timed round lasts.
@export var time_limit := DEFAULT_TIME_LIMIT
## Points a Target Score round plays for.
@export var target_score := DEFAULT_TARGET_SCORE

var points := 0
## Game seconds since the round began.
var elapsed := 0.0
var over := false


## Takes the limit and the target from [param spawner], if there is one.
func use_settings_of(spawner: TrainSpawner) -> void:
	if spawner == null:
		return
	time_limit = spawner.time_limit
	target_score = spawner.target_score


func _ready() -> void:
	# Every train that comes on from now on, the spawner's or not...
	get_tree().node_added.connect(_on_node_added)
	# ... and those already on the level: authored into it, or put down before this joined.
	for node in get_tree().get_nodes_in_group(Train.GROUP):
		var train := node as Train
		if train != null:
			watch(train)


## The level's spawner, or null.
static func find_spawner(tree: SceneTree) -> TrainSpawner:
	return tree.get_first_node_in_group(TrainSpawner.GROUP) as TrainSpawner


## Counts [param train]'s points from now on.
func watch(train: Train) -> void:
	if not train.reached.is_connected(_on_reached):
		train.reached.connect(_on_reached)
		train.route_finished.connect(_on_route_finished)


func _physics_process(delta: float) -> void:
	if over:
		return
	elapsed += delta
	if mode == Mode.TIMED and elapsed >= time_limit:
		elapsed = time_limit
		_end()


## The time the readout shows: what is left of a Timed round, else the time played.
func clock() -> float:
	return maxf(time_limit - elapsed, 0.0) if mode == Mode.TIMED else elapsed


## [param seconds] as minutes and seconds, [code]4:05[/code]. A countdown rounds up, so
## it reads 0:00 only once the time is really up.
static func format_time(seconds: float, round_up := false) -> String:
	var whole := int(ceilf(seconds)) if round_up else int(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


func _on_node_added(node: Node) -> void:
	var train := node as Train
	if train != null:
		watch(train)


func _on_reached(_point: InterestPoint) -> void:
	_add_point()


func _on_route_finished(completed: bool) -> void:
	if completed:
		_add_point()


func _add_point() -> void:
	if over:
		return
	points += 1
	points_changed.emit(points)
	if mode == Mode.TARGET_SCORE and points >= target_score:
		_end()


func _end() -> void:
	over = true
	ended.emit()
