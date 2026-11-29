extends StationsDemoCase
## Step 9's readout and its panel: [RoundUi] over a [GameRound] on the stations demo.
## The time and the points side by side in the middle of the top edge - Endless counting
## the time played up, Timed the time left down (rounded up, 0:00 only once it is up),
## Target Score the time played and "N / target points" - and the panel in the middle of
## the screen: Esc pauses (Resume / Restart / Main menu) and Esc again resumes; the end
## of a Timed or Target Score round freezes the game and shows the points and the time
## (Play again / Main menu), and Esc does nothing then.
##
## The level is load_scene'd, so the test builds the round and its UI itself. To read the
## readout at a chosen time the tree is paused first - the round's clock stops, the UI
## (processing always) keeps refreshing - and [member GameRound.elapsed] is set by hand.

var game_round: GameRound
var ui: RoundUi


func after_each() -> void:
	tree.paused = false


func _start(mode: GameRound.Mode, time_limit := 300.0, target := 20) -> void:
	game_round = GameRound.new()
	game_round.name = "GameRound"
	game_round.mode = mode
	game_round.time_limit = time_limit
	game_round.target_score = target
	demo.add_child(game_round)
	ui = RoundUi.new(game_round)
	ui.name = "RoundUi"
	demo.add_child(ui)
	# Physics frames: an idle frame of the sped-up clock is seconds of game time.
	await physics_frames(2)


## Freezes the round at [param elapsed] seconds with [param points], and lets the UI
## draw it.
func _freeze_at(elapsed: float, points := 0) -> void:
	tree.paused = true
	game_round.elapsed = elapsed
	game_round.points = points
	await frames(2)


func _press(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
	await frames(1)


## The texts of the panel's buttons a player can see.
func _shown_buttons() -> Array[String]:
	var texts: Array[String] = []
	for node in ui.get_node("Menu").find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree():
			texts.append(button.text)
	return texts


## Every text the panel shows.
func _panel_text() -> String:
	var texts := PackedStringArray()
	for node in ui.get_node("Menu").find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree():
			texts.append(label.text)
	return " | ".join(texts)


func _button(text: String) -> Button:
	for node in ui.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


#region The readout
func test_the_readout_sits_in_the_middle_of_the_top_edge() -> void:
	await _start(GameRound.Mode.ENDLESS)
	await frames(2)
	var labels: Array[Label] = []
	for node in ui.get_node("Readout").find_children("*", "Label", true, false):
		labels.append(node as Label)
	if not assert_eq(labels.size(), 2, "the readout is two texts"):
		return
	var time_rect := labels[0].get_global_rect()
	var points_rect := labels[1].get_global_rect()
	var both := time_rect.merge(points_rect)
	var screen := ui.get_viewport().get_visible_rect().size
	note("readout %s on a %s screen" % [both, screen])
	assert_eq(labels[0].text, ui.readout()[0], "the first is the time")
	assert_eq(labels[1].text, ui.readout()[1], "and the second the points")
	assert_near(time_rect.get_center().y, points_rect.get_center().y, 1.0,
			"they stand side by side on one line")
	assert_less(time_rect.end.x, points_rect.position.x + 0.5, "the time left of the points")
	assert_near(both.get_center().x, screen.x * 0.5, 4.0, "the pair centred across the screen")
	assert_between(both.position.y, 0.0, 48.0, "at the top edge")


func test_the_readout_lets_the_pointer_through_and_is_drawn_over_the_level_ui() -> void:
	await _start(GameRound.Mode.ENDLESS)
	var readout := ui.get_node("Readout") as Control
	assert_eq(readout.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the readout ignores the pointer")
	for node in readout.find_children("*", "Control", true, false):
		assert_eq((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
				"and so does its %s" % node.get_class())
	for node in demo.find_children("*", "CanvasLayer", true, false):
		if node != ui:
			assert_greater(float(ui.layer), float((node as CanvasLayer).layer),
					"the round UI is drawn over %s" % node.name)
	assert_eq(ui.process_mode, Node.PROCESS_MODE_ALWAYS, "and keeps running while the game is paused")


func test_an_endless_round_shows_the_time_played_counting_up() -> void:
	await _start(GameRound.Mode.ENDLESS)
	assert_eq(ui.readout()[0], "0:00", "an endless round starts at 0:00")
	await physics_frames(130)
	# Frozen to read it: the readout refreshes on idle frames, which the sped-up clock
	# spaces seconds of game time apart.
	tree.paused = true
	await frames(2)
	assert_eq(ui.readout()[0], "0:02", "and counts up by itself: 0:02 after two seconds")
	await _freeze_at(65.7, 1)
	assert_eq(ui.readout()[0], "1:05", "65.7 s played reads 1:05")
	assert_true(ui.readout()[1].begins_with("1 "), "the points read 1: %s" % ui.readout()[1])
	await _freeze_at(65.7, 12)
	assert_true(ui.readout()[1].begins_with("12 "), "and then 12: %s" % ui.readout()[1])


func test_a_timed_round_shows_the_time_left_counting_down() -> void:
	await _start(GameRound.Mode.TIMED, 300.0)
	assert_eq(ui.readout()[0], "5:00", "a five minute round starts at 5:00")
	await _freeze_at(0.5)
	assert_eq(ui.readout()[0], "5:00", "half a second in it still reads 5:00, rounded up")
	await _freeze_at(61.0)
	assert_eq(ui.readout()[0], "3:59", "61 s in, 3:59 are left")
	await _freeze_at(299.5)
	assert_eq(ui.readout()[0], "0:01", "with half a second left it reads 0:01")
	await _freeze_at(299.99)
	assert_eq(ui.readout()[0], "0:01", "and still 0:01 a hundredth before the end")
	await _freeze_at(300.0, 4)
	assert_eq(ui.readout()[0], "0:00", "0:00 once the time is up")
	assert_true(ui.readout()[1].begins_with("4 "), "the points read 4: %s" % ui.readout()[1])
	assert_false(ui.readout()[1].contains("/"), "with no target beside them")


func test_a_target_score_round_shows_the_time_played_and_the_points_out_of_the_target() -> void:
	await _start(GameRound.Mode.TARGET_SCORE, 300.0, 20)
	assert_eq(ui.readout(), PackedStringArray(["0:00", "0 / 20 points"]),
			"a target score round starts at 0:00 and 0 / 20 points")
	await _freeze_at(65.0, 3)
	assert_eq(ui.readout(), PackedStringArray(["1:05", "3 / 20 points"]),
			"65 s and three points read 1:05 and 3 / 20 points")
#endregion


#region Pausing
func test_esc_pauses_the_game_and_esc_again_resumes() -> void:
	await _start(GameRound.Mode.ENDLESS)
	assert_false(ui.menu_open(), "no panel is up at the start")
	await _press(KEY_ESCAPE)
	assert_true(ui.menu_open(), "Esc opens the pause panel")
	assert_true(tree.paused, "and pauses the game")
	assert_eq(_shown_buttons(), ["Resume", "Restart", "Main menu"] as Array[String],
			"the pause panel offers Resume, Restart and Main menu")
	await _press(KEY_ESCAPE)
	assert_false(ui.menu_open(), "Esc again closes it")
	assert_false(tree.paused, "and the game runs again")


func test_the_resume_button_resumes() -> void:
	await _start(GameRound.Mode.ENDLESS)
	ui.pause()
	await frames(1)
	var resume := _button("Resume")
	if not assert_not_null(resume, "the pause panel shows a Resume button"):
		return
	resume.pressed.emit()
	await frames(1)
	assert_false(ui.menu_open(), "Resume closes the panel")
	assert_false(tree.paused, "and the game runs again")


func test_a_pause_stops_the_clock_and_the_trains() -> void:
	clear_all()
	var train := make_train(express_type, north_main, 400.0, 1, stops([central, east_gate]))
	await _start(GameRound.Mode.ENDLESS)
	await physics_frames(120)
	await _press(KEY_ESCAPE)
	var at := game_round.elapsed
	var nose := nose_on(train, north_main)
	await physics_frames(120)
	assert_eq(game_round.elapsed, at, "the clock stands still while paused")
	assert_eq(nose_on(train, north_main), nose, "and so does the train")
	await _press(KEY_ESCAPE)
	await physics_frames(60)
	assert_greater(game_round.elapsed, at + 0.9, "the clock runs again once resumed")
	assert_greater(nose_on(train, north_main), nose, "and the train goes on")


func test_the_panel_covers_the_screen_and_takes_every_click() -> void:
	await _start(GameRound.Mode.ENDLESS)
	ui.pause()
	await frames(2)
	var shade := ui.get_node("Menu") as Control
	assert_eq(shade.mouse_filter, Control.MOUSE_FILTER_STOP, "the shade behind the panel stops the pointer")
	var screen := ui.get_viewport().get_visible_rect()
	assert_eq(shade.get_global_rect(), screen, "and covers the whole screen")


func test_no_button_takes_the_keyboard_focus() -> void:
	# A focused button is pressed by Space, the player's stop / go key.
	await _start(GameRound.Mode.ENDLESS)
	ui.pause()
	await frames(1)
	var buttons := ui.find_children("*", "Button", true, false)
	assert_greater(float(buttons.size()), 0.0, "the panel has buttons")
	for node in buttons:
		var button := node as Button
		assert_eq(button.focus_mode, Control.FOCUS_NONE, "%s never takes focus" % button.text)
#endregion


#region The end of a round
func test_the_end_of_a_timed_round_freezes_the_game_and_shows_the_result() -> void:
	clear_all()
	var train := make_train(express_type, north_main, 400.0, 1, stops([central, east_gate]))
	await _start(GameRound.Mode.TIMED, 1.0)
	await drive_until(func() -> bool: return game_round.over, 300)
	await frames(2)
	assert_true(game_round.over, "the timed round is over")
	assert_true(tree.paused, "the game is frozen")
	assert_true(ui.menu_open(), "the result panel is up")
	assert_eq(ui.readout()[0], "0:00", "the readout shows no time left")
	var shown := _shown_buttons()
	assert_eq(shown, ["Play again", "Main menu"] as Array[String],
			"the result panel offers Play again and Main menu, no Resume")
	var text := _panel_text()
	note("panel: %s" % text)
	assert_true(text.contains(GameRound.format_time(game_round.elapsed)), "the panel shows the time played")
	assert_true(text.contains("%d point" % game_round.points), "and the points")
	var nose := nose_on(train, north_main)
	await physics_frames(60)
	assert_eq(nose_on(train, north_main), nose, "the trains are frozen")


func test_the_end_of_a_target_score_round_shows_the_points_and_the_time() -> void:
	var train := make_train(express_type, north_main, 595.0, 1, stops([central, east_gate]))
	await _start(GameRound.Mode.TARGET_SCORE, 300.0, 1)
	game_round.watch(train)
	await drive_until(func() -> bool: return game_round.over)
	await frames(2)
	assert_true(game_round.over, "the target score round is over")
	assert_true(tree.paused, "the game is frozen")
	assert_true(ui.menu_open(), "the result panel is up")
	assert_eq(_shown_buttons(), ["Play again", "Main menu"] as Array[String],
			"the result panel offers Play again and Main menu")
	var text := _panel_text()
	note("panel: %s" % text)
	assert_true(text.contains("1 point"), "the panel shows the one point")
	assert_true(text.contains(GameRound.format_time(game_round.elapsed)), "and the time it took")


func test_esc_does_nothing_once_the_round_is_over() -> void:
	await _start(GameRound.Mode.TIMED, 1.0)
	await drive_until(func() -> bool: return game_round.over, 300)
	await frames(2)
	var before := _panel_text()
	await _press(KEY_ESCAPE)
	assert_true(ui.menu_open(), "Esc leaves the result panel up")
	assert_true(tree.paused, "and the game frozen")
	assert_eq(_panel_text(), before, "the result is still what the panel shows")
	assert_eq(_shown_buttons(), ["Play again", "Main menu"] as Array[String],
			"with Play again and Main menu, not the pause panel's buttons")
	await _press(KEY_ESCAPE)
	assert_true(ui.menu_open(), "a second Esc does not close it either")
	assert_true(tree.paused, "nor unfreeze the game")
#endregion
