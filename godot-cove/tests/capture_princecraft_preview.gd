extends SceneTree

const PRINCECRAFT = preload("res://princecraft.tscn")

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var stage := Node3D.new()
	stage.name = "PrincecraftPreview"
	root.add_child(stage)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.44, 0.67, 0.79)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.72, 0.78, 0.83)
	world.environment.ambient_light_energy = 0.8
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-43.0, -32.0, 0.0)
	sun.light_energy = 1.3
	stage.add_child(sun)
	var boat := PRINCECRAFT.instantiate()
	boat.position.y = 0.25
	stage.add_child(boat)
	var camera := Camera3D.new()
	camera.position = Vector3(3.6, 2.3, -4.6)
	camera.current = true
	camera.fov = 52.0
	stage.add_child(camera)
	camera.look_at(Vector3(0.0, 0.75, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	await process_frame
	var image := root.get_viewport().get_texture().get_image()
	var output := "res://../docs/evidence/princecraft-preview.png"
	var err := image.save_png(ProjectSettings.globalize_path(output))
	print("PRINCECRAFT_PREVIEW_PATH=", ProjectSettings.globalize_path(output), " ERROR=", err)
	quit(0 if err == OK else 1)
