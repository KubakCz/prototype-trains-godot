class_name GameSession
extends Node
## The session: which mode the next level plays in, and the moves between the menu and
## the levels. The mode is a static, so it outlives every scene change - a restart
## included. The moves are statics too, called by class name; the scripts that call them
## need not know the autoload.
##
## Registered as the [code]Session[/code] autoload for one job: every scene but the menu
## is a level, and whenever one becomes the current scene this gives it a [GameRound] in
## [member mode] and the [RoundUi] that shows it. A level run on its own (F6 in the
## editor) therefore gets them too, in [constant GameRound.Mode.ENDLESS] since nothing
## chose another. A scene that is only instanced - the tests load levels that way - is
## not the current scene and gets neither.

const MAIN_MENU := "res://scenes/main_menu.tscn"

## The mode the next level starts in, and every restart of it.
static var mode := GameRound.Mode.ENDLESS


func _ready() -> void:
	get_tree().scene_changed.connect(_on_scene_changed)
	# The first scene was loaded before this could listen.
	_on_scene_changed.call_deferred()


## Opens the level at [param path] in [param play_mode].
static func play(tree: SceneTree, path: String, play_mode: GameRound.Mode) -> void:
	mode = play_mode
	_change(tree, tree.change_scene_to_file.bind(path))


## Starts the current level again, in the same mode.
static func restart(tree: SceneTree) -> void:
	_change(tree, tree.reload_current_scene)


static func main_menu(tree: SceneTree) -> void:
	_change(tree, tree.change_scene_to_file.bind(MAIN_MENU))


static func _change(tree: SceneTree, change: Callable) -> void:
	tree.paused = false
	change.call_deferred()


## The round of the current level, or null in the menu.
static func current_round(tree: SceneTree) -> GameRound:
	var scene := tree.current_scene
	return scene.get_node_or_null(^"GameRound") as GameRound if scene != null else null


func _on_scene_changed() -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	if scene == null or scene.scene_file_path == MAIN_MENU or current_round(tree) != null:
		return
	var game_round := GameRound.new()
	game_round.name = "GameRound"
	game_round.mode = mode
	game_round.use_settings_of(GameRound.find_spawner(tree))
	scene.add_child(game_round)
	var ui := RoundUi.new(game_round)
	ui.name = "RoundUi"
	scene.add_child(ui)
