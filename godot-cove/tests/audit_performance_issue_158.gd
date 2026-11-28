extends SceneTree


func _initialize() -> void:
	call_deferred("run_audit")


func run_audit() -> void:
	var args := OS.get_cmdline_user_args()
	var resolution := Vector2i(1280, 720)
	var use_title_loading_screen := args.has("--title-loading")
	for arg: String in args:
		if arg.begins_with("--profile-resolution="):
			var parts := arg.trim_prefix("--profile-resolution=").split("x")
			if parts.size() == 2:
				resolution = Vector2i(int(parts[0]), int(parts[1]))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(resolution)

	var game: Node = load("res://game_world.tscn").instantiate()
	game.show_loading_screen = use_title_loading_screen
	var world_started := Time.get_ticks_usec()
	var build_started := Time.get_ticks_usec()
	root.add_child(game)
	var build_ready_ms := float(Time.get_ticks_usec() - build_started) / 1000.0
	print("AUDIT_BUILD_READY resolution=", resolution, " synchronous_add_child_ms=", build_ready_ms)
	if use_title_loading_screen:
		while is_instance_valid(game.get("loading_layer")):
			await process_frame
	else:
		while game.eye == null or game.river == null or game.river.waterfront.park_grass == null:
			await process_frame
	print("AUDIT_WORLD_READY title_loading=", use_title_loading_screen,
		" elapsed_ms=", float(Time.get_ticks_usec() - world_started) / 1000.0)
	for frame in 30:
		await process_frame
	game.pause_menu.set_fullscreen(false, false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(resolution)
	game.graphics.level = 0
	game.graphics.apply(game.river, game.eye)
	paused = false
	game.set_process(true)
	game.set_physics_process(true)
	root.size = resolution
	DisplayServer.window_set_size(resolution)
	for frame in 10:
		await process_frame
	for frame in 120:
		await process_frame
	if DisplayServer.window_get_size() != resolution:
		printerr("AUDIT_REJECTED expected_window=", resolution, " actual_window=", DisplayServer.window_get_size())
		quit(1)
		return
	print("AUDIT_SETUP window_size=", root.size, " viewport=", root.get_viewport().get_visible_rect().size,
		" vsync=", DisplayServer.window_get_vsync_mode(), " msaa=", root.get_viewport().msaa_3d,
		" preset=Performance camera_far=", game.eye.far,
		" shadow_range=", game.river.landscape_light.directional_shadow_max_distance)
	await sample(game)
	quit()


func sample(game: Node) -> void:
	var frame_ms: Array[float] = []
	var process_ms: Array[float] = []
	var physics_ms: Array[float] = []
	var draws: Array[float] = []
	var previous := Time.get_ticks_usec()
	for frame in 300:
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append(float(now - previous) / 1000.0)
		previous = now
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	frame_ms.sort()
	process_ms.sort()
	physics_ms.sort()
	draws.sort()
	var worst_one_percent_total := 0.0
	for index in range(297, 300):
		worst_one_percent_total += frame_ms[index]
	var average_ms := 0.0
	for value in frame_ms:
		average_ms += value
	average_ms /= frame_ms.size()
	print("AUDIT_RESULT frames=", frame_ms.size(),
		" average_fps=", 1000.0 / average_ms,
		" median_ms=", frame_ms[150],
		" p95_ms=", frame_ms[284],
		" p99_ms=", frame_ms[296],
		" worst_1_percent_fps=", 1000.0 / (worst_one_percent_total / 3.0),
		" max_ms=", frame_ms[299],
		" process_median_ms=", process_ms[150],
		" physics_median_ms=", physics_ms[150],
		" draws_median=", draws[150],
		" nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		" active_physics=", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		" ram_mb=", Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		" vram_mb=", Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
