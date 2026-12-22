extends StationsDemoCase
## Step 9's points and modes: [GameRound] on the stations demo. A point is one train
## reaching one interest point of its route - +1 for every station of its route it stops
## at, +1 for leaving by its destination only when it missed no station on the way, and
## nothing for the point it was put down at. Endless never ends, Timed ends when its time
## is up, Target Score when its points are reached; once over, nothing more is counted.
##
## A level taken with [method TestCase.load_scene] is not the current scene, so the
## session gives it no round: each test builds its own and adds it to the demo. A round
## with no [RoundUi] beside it never pauses the tree, which is what lets a test watch a
## train go on arriving after the end. Time is the physics delta: 60 frames, one second.
##
## The express starting at 595 m eastbound on the north main is the one station_test
## uses: nothing between it and Central's platform, where it stops with its nose at 726.

const EAST_EXIT := "CentralEastExitNorth"


func after_each() -> void:
	# A round that ended under a RoundUi left the tree paused.
	tree.paused = false


## A round of [param mode] on the demo, counting from now.
func _round(mode: GameRound.Mode, time_limit := 300.0, target := 20) -> GameRound:
	var game_round := GameRound.new()
	game_round.name = "GameRound"
	game_round.mode = mode
	game_round.time_limit = time_limit
	game_round.target_score = target
	demo.add_child(game_round)
	return game_round


func _ui(game_round: GameRound) -> RoundUi:
	var ui := RoundUi.new(game_round)
	ui.name = "RoundUi"
	demo.add_child(ui)
	return ui


## The express bound for Central and then the east gate, standing 131 m short of its stop.
## Built by hand, so neither on the level when [param game_round] joined it nor spawned:
## the round is told to watch it, as it would have been either way.
func _express(game_round: GameRound) -> Train:
	var train := make_train(express_type, north_main, 595.0, 1, stops([central, east_gate]))
	game_round.watch(train)
	return train


func _gone(id: int) -> bool:
	return not is_instance_id_valid(id)


#region No round where nothing asked for one
func test_a_level_loaded_by_a_test_has_no_round_and_no_readout() -> void:
	var found := 0
	for node in demo.find_children("*", "", true, false):
		if node is GameRound or node is RoundUi:
			found += 1
	assert_eq(found, 0, "the session gave the instanced level neither a round nor a readout")
	assert_null(GameSession.current_round(tree), "and there is no current round")
#endregion


#region Points
func test_a_train_stopping_at_a_station_of_its_route_scores_a_point() -> void:
	var game_round := _round(GameRound.Mode.ENDLESS)
	var train := _express(game_round)
	var reported := []
	game_round.points_changed.connect(func(points: int) -> void: reported.append(points))
	var stopped := await drive_until(func() -> bool: return train.dwelling_at != null)
	assert_true(stopped, "the express stops at Central")
	assert_eq(game_round.points, 1, "stopping at Central scored one point")
	assert_eq(reported, [1], "and the new score was reported once")


func test_leaving_by_the_destination_after_every_stop_scores_another() -> void:
	clear_all()
	var game_round := _round(GameRound.Mode.ENDLESS)
	var train := _express(game_round)
	var train_id := train.get_instance_id()
	var reported := []
	game_round.points_changed.connect(func(points: int) -> void: reported.append(points))
	await drive_until(_gone.bind(train_id), 6000)
	assert_true(_gone(train_id), "the express left by the east gate")
	assert_eq(game_round.points, 2, "Central and the east gate scored a point each")
	assert_eq(reported, [1, 2], "each reported as it was scored")


func test_a_train_that_missed_a_station_gets_nothing_for_its_destination() -> void:
	# Nose 15 m short of Central's stop mark at 18 m/s: too fast to stop, so Central is
	# missed - station_test's case - and the express runs on and out by the east gate.
	clear_all()
	var game_round := _round(GameRound.Mode.ENDLESS)
	var train := make_train(express_type, north_main, 0.0, 1, stops([central, east_gate]))
	train.distance = stop_mark(central, north_main, 1) - 15.0 - train.half_length()
	train.roll(18.0)
	game_round.watch(train)
	var train_id := train.get_instance_id()
	var finished := []
	train.route_finished.connect(func(done: bool) -> void: finished.append(done))
	await drive_until(_gone.bind(train_id), 6000)
	assert_eq(finished, [false], "the express left without having stopped at Central")
	assert_eq(game_round.points, 0, "and leaving by its destination scored nothing")


func test_a_train_put_down_at_its_entry_station_scores_nothing_for_it() -> void:
	# StationLocal enters at Central and runs to the Halt and out by the east gate: two
	# points, the Halt's and the gate's. Central, where it was put down, gives none.
	var game_round := _round(GameRound.Mode.ENDLESS)
	var route: TrainRoute = spawner.get_node("StationLocal")
	# Put down first and the line cleared after: the spawner keeps out of the block
	# of any green ([Interlocking]).
	var train := spawner.spawn_at(route, central, track_on(central, north_main), local_type)
	if not assert_not_null(train, "a local is put down at Central"):
		return
	clear_all()
	assert_eq(train.dwelling_at, central, "it stands at Central")
	var train_id := train.get_instance_id()
	await drive_until(func() -> bool:
		return _gone(train_id) or (instance_from_id(train_id) as Train).dwelling_at == null, 3000)
	assert_eq(game_round.points, 0, "its stop at Central, where it was put down, scored nothing")
	await drive_until(_gone.bind(train_id), 9000)
	assert_true(_gone(train_id), "the local left by the east gate")
	assert_eq(game_round.points, 2, "the Halt and the east gate scored, Central did not")


func test_a_train_already_on_the_level_is_counted_too() -> void:
	var train := make_train(express_type, north_main, 595.0, 1, stops([central, east_gate]))
	await drive(2)
	var game_round := _round(GameRound.Mode.ENDLESS)
	await drive_until(func() -> bool: return train.dwelling_at != null)
	assert_eq(game_round.points, 1, "a train there before the round began scores when it stops")


func test_a_train_spawned_after_the_round_began_is_counted() -> void:
	var game_round := _round(GameRound.Mode.ENDLESS)
	var route: TrainRoute = spawner.get_node("Express")
	# Put down first and the line cleared after: the spawner keeps out of the block
	# of any green ([Interlocking]), and with every signal green that is everywhere.
	var train := spawner.spawn_at(route, west_gate, west_gate.tracks()[0], express_type)
	if not assert_not_null(train, "an express is spawned at the west gate"):
		return
	clear_all()
	var train_id := train.get_instance_id()
	await drive_until(func() -> bool:
		return _gone(train_id) or (instance_from_id(train_id) as Train).dwelling_at != null, 12000)
	assert_eq(game_round.points, 1, "the spawned express scored for stopping at Central")
	assert_eq(train.dwelling_at, central, "where it stands")
#endregion


#region Modes
func test_an_endless_round_never_ends() -> void:
	# A limit and a target it would have passed in either of the other modes.
	clear_all()
	var game_round := _round(GameRound.Mode.ENDLESS, 1.0, 1)
	var ui := _ui(game_round)
	var train_id := _express(game_round).get_instance_id()
	await drive_until(_gone.bind(train_id), 6000)
	assert_eq(game_round.points, 2, "the express scored twice")
	assert_greater(game_round.elapsed, 1.0, "well past the time limit")
	assert_false(game_round.over, "and the endless round is not over")
	assert_false(tree.paused, "the game is not frozen")
	assert_false(ui.menu_open(), "and no result panel is up")


func test_a_timed_round_ends_exactly_at_its_limit() -> void:
	var game_round := _round(GameRound.Mode.TIMED, 2.0)
	var ui := _ui(game_round)
	var ends := []
	game_round.ended.connect(func() -> void: ends.append(true))
	var frames_run := 0
	while not game_round.over and frames_run < 600:
		await physics_frames(1)
		frames_run += 1
	note("over after %d physics frames, elapsed %.4f s" % [frames_run, game_round.elapsed])
	assert_between(float(frames_run), 119.0, 121.0, "the 2 s round ended after 120 frames")
	assert_eq(game_round.elapsed, 2.0, "with the clock stopped exactly on the limit")
	assert_eq(game_round.clock(), 0.0, "no time is left")
	assert_eq(ends, [true], "the end was announced once")
	assert_true(tree.paused, "the game is frozen")
	assert_true(ui.menu_open(), "the result panel is up")
	await physics_frames(60)
	assert_eq(game_round.elapsed, 2.0, "the clock stays stopped after the end")
	assert_eq(ends, [true], "and the end is not announced again")


func test_a_timed_round_does_not_end_on_points() -> void:
	var game_round := _round(GameRound.Mode.TIMED, 300.0, 1)
	var train := _express(game_round)
	await drive_until(func() -> bool: return train.dwelling_at != null)
	assert_eq(game_round.points, 1, "the express scored its point")
	assert_false(game_round.over, "and the timed round goes on past the target")


func test_a_target_score_round_ends_at_the_target() -> void:
	var game_round := _round(GameRound.Mode.TARGET_SCORE, 300.0, 1)
	var ui := _ui(game_round)
	var ends := []
	game_round.ended.connect(func() -> void: ends.append(true))
	var train := _express(game_round)
	var ended := await drive_until(func() -> bool: return game_round.over)
	assert_true(ended, "the target score round is over")
	assert_eq(game_round.points, 1, "on reaching its target of one point")
	assert_true(train.dwelling_at == central, "the moment the express stopped at Central")
	assert_eq(ends, [true], "the end was announced once")
	assert_true(tree.paused, "the game is frozen")
	assert_true(ui.menu_open(), "the result panel is up")
	var at := game_round.elapsed
	await physics_frames(60)
	assert_eq(game_round.elapsed, at, "the clock stopped with the end")


func test_a_target_score_round_does_not_end_on_time() -> void:
	var game_round := _round(GameRound.Mode.TARGET_SCORE, 1.0, 20)
	await physics_frames(180)
	assert_near(game_round.elapsed, 3.0, 0.05, "three seconds were played")
	assert_false(game_round.over, "and the target score round is not over past the time limit")


func test_points_stop_counting_once_the_round_is_over() -> void:
	# No RoundUi, so nothing freezes the game: the express goes on and stops at Central
	# after the one second round is over.
	var game_round := _round(GameRound.Mode.TIMED, 1.0)
	var train := _express(game_round)
	var reported := []
	game_round.points_changed.connect(func(points: int) -> void: reported.append(points))
	var stopped := await drive_until(func() -> bool: return train.dwelling_at != null)
	assert_true(stopped, "the express stops at Central")
	assert_true(game_round.over, "after the round was over")
	assert_eq(game_round.points, 0, "and its stop scored nothing")
	assert_eq(reported, [], "nor was any score reported")
#endregion


#region Settings and the clock
func test_the_round_takes_its_limit_and_target_from_the_spawner() -> void:
	spawner.time_limit = 90.0
	spawner.target_score = 7
	var game_round := own(GameRound.new()) as GameRound
	game_round.use_settings_of(spawner)
	assert_eq(game_round.time_limit, 90.0, "the time limit is the spawner's")
	assert_eq(game_round.target_score, 7, "and so is the target")


func test_without_a_spawner_the_defaults_hold() -> void:
	var game_round := own(GameRound.new()) as GameRound
	game_round.use_settings_of(null)
	assert_eq(game_round.time_limit, 300.0, "a round with no spawner lasts five minutes")
	assert_eq(game_round.target_score, 20, "and plays for 20 points")
	var fresh := own(TrainSpawner.new()) as TrainSpawner
	assert_eq(fresh.time_limit, 300.0, "a spawner's time limit is five minutes unless set")
	assert_eq(fresh.target_score, 20, "and its target 20 points")


func test_the_clock_counts_down_in_a_timed_round_and_up_otherwise() -> void:
	var game_round := own(GameRound.new()) as GameRound
	game_round.time_limit = 300.0
	game_round.elapsed = 100.0
	game_round.mode = GameRound.Mode.TIMED
	assert_eq(game_round.clock(), 200.0, "a timed round's clock is the time left")
	game_round.elapsed = 400.0
	assert_eq(game_round.clock(), 0.0, "and never goes below nothing")
	game_round.elapsed = 100.0
	game_round.mode = GameRound.Mode.ENDLESS
	assert_eq(game_round.clock(), 100.0, "an endless round's clock is the time played")
	game_round.mode = GameRound.Mode.TARGET_SCORE
	assert_eq(game_round.clock(), 100.0, "and so is a target score round's")


func test_time_reads_as_minutes_and_seconds() -> void:
	assert_eq(GameRound.format_time(0.0), "0:00", "nothing is 0:00")
	assert_eq(GameRound.format_time(5.0), "0:05", "seconds take two digits")
	assert_eq(GameRound.format_time(59.9), "0:59", "time played is rounded down")
	assert_eq(GameRound.format_time(60.0), "1:00", "a minute is 1:00")
	assert_eq(GameRound.format_time(245.0), "4:05", "four minutes five is 4:05")
	assert_eq(GameRound.format_time(605.0), "10:05", "ten minutes take two digits")
	assert_eq(GameRound.format_time(0.2, true), "0:01", "a countdown is rounded up")
	assert_eq(GameRound.format_time(59.2, true), "1:00", "up to the next whole minute too")
	assert_eq(GameRound.format_time(0.0, true), "0:00", "and reads 0:00 only at nothing left")


func test_the_clock_is_game_time_and_stops_while_paused() -> void:
	var game_round := _round(GameRound.Mode.ENDLESS)
	await physics_frames(60)
	assert_near(game_round.elapsed, 1.0, 0.02, "60 physics frames are one second")
	tree.paused = true
	var at := game_round.elapsed
	await physics_frames(60)
	assert_eq(game_round.elapsed, at, "the clock does not run while the game is paused")
#endregion
