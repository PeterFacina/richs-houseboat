extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless" or not "houseboat-perf-197-" in OS.get_user_data_dir().to_lower():
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	while not is_instance_valid(game.hardware_shop.category):
		await process_frame
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	if root.focus_exited.is_connected(game.pause_menu.release_cursor):
		root.focus_exited.disconnect(game.pause_menu.release_cursor)
	if game.pause_menu.visible:
		game.pause_menu.close()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	Engine.max_fps = 0
	game.graphics.level = 0
	game.graphics.apply(game.river, game.eye)
	game.campaign.ledger.state.work_minutes = 720.0
	var site: Node3D = game.river.hardware
	await measure(game, "home_hardware", site.to_global(Vector3(0.4, .05, -5.0)),
		site.to_global(Vector3(2.9, 1.2, -2.74)))
	var paving: Array = game.river.meta.downtown_paving
	var downtown := Vector2((paving[0] + paving[2]) * .5, (paving[1] + paving[3]) * .5)
	var street: Array = game.river.meta.streets[6]
	var residential := Vector2(street[1][0], street[1][1])
	var pavilion: Array = game.river.meta.marina.pavilion
	await outdoor(game, "downtown", downtown, Vector2(0, -1))
	await outdoor(game, "residential", residential, Vector2(0, 1))
	await outdoor(game, "waterfront", Vector2(pavilion[0], pavilion[1]) + Vector2(5, 2), Vector2(1, -1))
	quit()


func outdoor(game: Node3D, label: String, at: Vector2, toward: Vector2) -> void:
	var feet := Vector3(at.x, game.river.ground_height(at.x, at.y) + .04, at.y)
	await measure(game, label, feet, feet + Vector3(toward.x, .02, toward.y).normalized() * 15.0 + Vector3.UP * 1.5)


func measure(game: Node3D, label: String, feet: Vector3, view_target: Vector3) -> void:
	game.player.global_position = feet
	game.player.reset_physics_interpolation()
	game.eye.look_at(view_target)
	for frame in 72:
		await process_frame
	var frame_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var memory: Array[float] = []
	var tick := Time.get_ticks_usec()
	for frame in 120:
		await process_frame
		var next := Time.get_ticks_usec()
		frame_ms.append((next - tick) / 1000.0)
		tick = next
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		memory.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	var mean_frame := float(frame_ms.reduce(func(sum: float, n: float) -> float: return sum + n, 0.0)) / frame_ms.size()
	frame_ms.sort()
	draw_calls.sort()
	memory.sort()
	print("SITE_PROFILE %s fps=%.2f p50_ms=%.2f p95_ms=%.2f draws_p50=%.0f static_mib_p50=%.2f" %
		[label, 1000.0 / mean_frame, frame_ms[60], frame_ms[113], draw_calls[60], memory[60]])
	var destination := OS.get_environment("HOUSEBOAT_PERF_197_CAPTURE")
	if not destination.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(destination.path_join(label + ".png"))
