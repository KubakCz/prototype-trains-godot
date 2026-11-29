extends TestCase
## Step 9's menu and the moves between it and the levels. The main scene is a menu
## listing every level - scenes/levels and scenes/testing - where a click on a map offers
## the three modes and a mode starts the map in it. Every level that becomes the current
## scene gets a [GameRound] in the session's mode, its limit and target from the level's
## spawner, and the [RoundUi] showing it; one run on its own starts in Endless. Restart
## (the panel's button, Play again, Backspace) keeps the mode; Main menu goes back.
##
## Unlike every other suite this one changes the current scene, since that is what the
## [code]Session[/code] autoload watches; each test unloads it again afterwards. One scene
## at a time: a level here is never loaded beside a load_scene'd one.

const STATIONS := "res://scenes/testing/stations.tscn"
const DESERT := "res://scenes/levels/desert.tscn"

## The session's mode when the suite began: what a level run on its own gets.
var _initial_mode: GameRound.Mode


func before_all() -> void:
	_initial_mode = GameSession.mode


func after_each() -> void:
	tree.paused = false
	GameSession.mode = GameRound.Mode.ENDLESS
	if tree.current_scene != null:
		tree.unload_current_scene()
	await frames(2)


## Waits until the current scene is [param path], a different instance from
## [param before_id], and - for a level - has its round. Whether it got there.
func _await_scene(path: String, before_id := 0, limit := 60) -> bool:
	for i in limit:
		var scene := tree.current_scene
		if scene != null and scene.scene_file_path == path and scene.get_instance_id() != before_id \
				and (path == GameSession.MAIN_MENU or GameSession.current_round(tree) != null):
			await physics_frames(2)
			return true
		await frames(1)
	return false


func _scene_id() -> int:
	return tree.current_scene.get_instance_id() if tree.current_scene != null else 0


func _play(path: String, mode: GameRound.Mode) -> bool:
	var before := _scene_id()
	GameSession.play(tree, path, mode)
	return await _await_scene(path, before)


func _ui() -> RoundUi:
	return tree.current_scene.get_node_or_null(^"RoundUi") as RoundUi


func _menu_button(menu: Node, text: String) -> Button:
	for node in menu.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text:
			return button
	return null


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
	await frames(1)


#region The menu
func test_the_menu_is_the_main_scene() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), GameSession.MAIN_MENU,
			"the game opens on the menu")
	assert_not_null(tree.root.get_node_or_null(^"Session"), "the session is an autoload")


func test_the_menu_lists_the_levels_and_the_testing_maps() -> void:
	var levels := MainMenu.maps_in(MainMenu.LEVELS_DIR)
	var testing := MainMenu.maps_in(MainMenu.TESTING_DIR)
	note("levels: %s; testing: %s" % [", ".join(levels), ", ".join(testing)])
	assert_true(DESERT in levels, "the desert is among the levels")
	for name: String in ["playground", "stations", "structures", "signals", "trains",
			"turnouts", "compound_turnouts"]:
		assert_true("res://scenes/testing/%s.tscn" % name in testing, "%s is among the testing maps" % name)
	for path in levels + testing:
		assert_eq(path.get_extension(), "tscn", "%s is a scene" % path)
		assert_ne(path, GameSession.MAIN_MENU, "the menu does not list itself")
	assert_eq(MainMenu.map_name(DESERT), "Desert", "a map is called by its file name")
	assert_eq(MainMenu.map_name("res://scenes/testing/compound_turnouts.tscn"), "Compound Turnouts",
			"words apart and capitalised")


func test_the_menu_has_a_button_for_every_map() -> void:
	var menu: Node = await load_scene(GameSession.MAIN_MENU)
	for path in MainMenu.maps_in(MainMenu.LEVELS_DIR) + MainMenu.maps_in(MainMenu.TESTING_DIR):
		assert_not_null(_menu_button(menu, MainMenu.map_name(path)), "%s has a button" % path)
	assert_null(_menu_button(menu, MainMenu.map_name(GameSession.MAIN_MENU)), "the menu has none for itself")


func test_a_click_on_a_map_offers_the_three_modes() -> void:
	var loaded: Node = await load_scene(GameSession.MAIN_MENU)
	var menu := loaded as MainMenu
	for mode: String in ["Endless", "Timed", "Target score"]:
		var button := _menu_button(menu, mode)
		if assert_not_null(button, "there is a %s button" % mode):
			assert_false(button.is_visible_in_tree(), "%s is hidden until a map is chosen" % mode)
	_menu_button(menu, "Stations").pressed.emit()
	await frames(1)
	assert_eq(menu.chosen, STATIONS, "the stations map is chosen")
	for mode: String in ["Endless", "Timed", "Target score"]:
		var button := _menu_button(menu, mode)
		if button != null:
			assert_true(button.is_visible_in_tree(), "%s is offered once it is" % mode)


func test_a_mode_with_no_map_chosen_starts_nothing() -> void:
	tree.change_scene_to_file(GameSession.MAIN_MENU)
	if not assert_true(await _await_scene(GameSession.MAIN_MENU), "the menu opens"):
		return
	var menu := tree.current_scene as MainMenu
	menu.play(GameRound.Mode.TIMED)
	await frames(5)
	assert_eq(tree.current_scene, menu, "the menu stays up")
#endregion


#region Into a level and out
func test_the_menu_has_no_round() -> void:
	tree.change_scene_to_file(GameSession.MAIN_MENU)
	if not assert_true(await _await_scene(GameSession.MAIN_MENU), "the menu opens"):
		return
	assert_null(GameSession.current_round(tree), "the menu has no round")
	assert_null(tree.current_scene.get_node_or_null(^"RoundUi"), "and no readout")


func test_a_mode_button_opens_the_map_in_that_mode() -> void:
	tree.change_scene_to_file(GameSession.MAIN_MENU)
	if not assert_true(await _await_scene(GameSession.MAIN_MENU), "the menu opens"):
		return
	var menu := tree.current_scene as MainMenu
	menu.choose(STATIONS)
	await frames(1)
	_menu_button(menu, "Timed").pressed.emit()
	if not assert_true(await _await_scene(STATIONS), "the stations map opens"):
		return
	var game_round := GameSession.current_round(tree)
	assert_eq(game_round.mode, GameRound.Mode.TIMED, "in a timed round")
	assert_eq(game_round.name, &"GameRound", "the round is the level's GameRound")
	var ui := _ui()
	if assert_not_null(ui, "the level has its RoundUi"):
		assert_eq(ui.game_round, game_round, "showing that round")


func test_a_level_run_on_its_own_starts_in_endless() -> void:
	# As F6 in the editor does: the level becomes the current scene with no menu before it.
	assert_eq(_initial_mode, GameRound.Mode.ENDLESS, "nothing chose a mode before a level was played")
	tree.change_scene_to_file(DESERT)
	if not assert_true(await _await_scene(DESERT), "the desert opens with a round"):
		return
	assert_eq(GameSession.current_round(tree).mode, GameRound.Mode.ENDLESS, "an endless one")
	assert_not_null(_ui(), "and its readout")


func test_the_round_takes_the_maps_time_limit_and_target() -> void:
	GameSession.mode = GameRound.Mode.TARGET_SCORE
	var level := (load(STATIONS) as PackedScene).instantiate()
	var spawner := level.get_node("Spawner") as TrainSpawner
	spawner.time_limit = 90.0
	spawner.target_score = 7
	tree.change_scene_to_node(level)
	if not assert_true(await _await_scene(STATIONS), "the stations map opens with a round"):
		return
	var game_round := GameSession.current_round(tree)
	assert_eq(game_round.mode, GameRound.Mode.TARGET_SCORE, "in the session's mode")
	assert_eq(game_round.time_limit, 90.0, "the time limit is the map's")
	assert_eq(game_round.target_score, 7, "and so is the target")


func test_restart_keeps_the_mode() -> void:
	if not assert_true(await _play(STATIONS, GameRound.Mode.TIMED), "the stations map opens"):
		return
	var first := GameSession.current_round(tree)
	await physics_frames(120)
	var first_elapsed := first.elapsed
	_ui().pause()
	var before := _scene_id()
	GameSession.restart(tree)
	if not assert_true(await _await_scene(STATIONS, before), "the map starts again"):
		return
	var again := GameSession.current_round(tree)
	assert_ne(again, first, "with a new round")
	assert_eq(again.mode, GameRound.Mode.TIMED, "still timed")
	assert_less(again.elapsed, first_elapsed, "its clock started again")
	assert_false(tree.paused, "and the game runs")


func test_the_restart_button_keeps_the_mode() -> void:
	if not assert_true(await _play(STATIONS, GameRound.Mode.TARGET_SCORE), "the stations map opens"):
		return
	await _press(KEY_ESCAPE)
	var button := _menu_button(_ui(), "Restart")
	if not assert_not_null(button, "the pause panel has a Restart button"):
		return
	var before := _scene_id()
	button.pressed.emit()
	if not assert_true(await _await_scene(STATIONS, before), "the map starts again"):
		return
	assert_eq(GameSession.current_round(tree).mode, GameRound.Mode.TARGET_SCORE, "still a target score round")
	assert_false(tree.paused, "and the game runs")


func test_play_again_keeps_the_mode() -> void:
	if not assert_true(await _play(STATIONS, GameRound.Mode.TIMED), "the stations map opens"):
		return
	var game_round := GameSession.current_round(tree)
	game_round.time_limit = 0.5
	for i in 120:
		if game_round.over:
			break
		await physics_frames(1)
	await frames(2)
	if not assert_true(_ui().menu_open(), "the round is over and its result is up"):
		return
	var button := _menu_button(_ui(), "Play again")
	if not assert_not_null(button, "the result panel has a Play again button"):
		return
	var before := _scene_id()
	button.pressed.emit()
	if not assert_true(await _await_scene(STATIONS, before), "the map starts again"):
		return
	var again := GameSession.current_round(tree)
	assert_eq(again.mode, GameRound.Mode.TIMED, "still timed")
	assert_false(again.over, "a fresh round")
	assert_false(tree.paused, "and the game runs")


func test_backspace_restarts_in_the_same_mode() -> void:
	if not assert_true(await _play(STATIONS, GameRound.Mode.TARGET_SCORE), "the stations map opens"):
		return
	var before := _scene_id()
	await _press(KEY_BACKSPACE)
	if not assert_true(await _await_scene(STATIONS, before), "Backspace starts the map again"):
		return
	assert_eq(GameSession.current_round(tree).mode, GameRound.Mode.TARGET_SCORE, "still a target score round")


func test_main_menu_leaves_the_level() -> void:
	if not assert_true(await _play(STATIONS, GameRound.Mode.TIMED), "the stations map opens"):
		return
	await _press(KEY_ESCAPE)
	var button := _menu_button(_ui(), "Main menu")
	if not assert_not_null(button, "the pause panel has a Main menu button"):
		return
	button.pressed.emit()
	if not assert_true(await _await_scene(GameSession.MAIN_MENU), "the menu opens"):
		return
	assert_false(tree.paused, "running")
	assert_null(GameSession.current_round(tree), "with no round")
#endregion
