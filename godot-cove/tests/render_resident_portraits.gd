extends SceneTree

const Avatar = preload("res://pedestrians/pedestrian_avatar.gd")


func _initialize() -> void:
	call_deferred("render")


func render() -> void:
	var destination := OS.get_environment("HOUSEBOAT_RESIDENT_PORTRAITS")
	if destination.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(144, 144)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#314659")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#e5eaff")
	world.environment.ambient_light_energy = .72
	viewport.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, 24, 0)
	key.light_energy = 1.0
	viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -65, 0)
	fill.light_energy = .38
	viewport.add_child(fill)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = .48
	viewport.add_child(camera)
	camera.make_current()
	for index in Avatar.MODELS.size():
		var avatar := Avatar.new()
		viewport.add_child(avatar)
		avatar.setup(index)
		var skeleton := avatar.skeleton
		var head := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin)
		camera.position = head + Vector3(.26, .05, 1.9)
		camera.look_at(head + Vector3(0, .025, 0))
		await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var size := image.get_size()
		var center := Vector2(size) * .5
		image.convert(Image.FORMAT_RGBA8)
		for y in size.y:
			for x in size.x:
				var opacity := clampf(center.x - 1.0 - Vector2(x + .5, y + .5).distance_to(center), 0.0, 1.0)
				image.set_pixel(x, y, Color(image.get_pixel(x, y), opacity))
		if image.save_png(destination.path_join("resident_%02d.png" % index)) != OK:
			quit(1)
			return
		avatar.queue_free()
		await process_frame
	quit()
