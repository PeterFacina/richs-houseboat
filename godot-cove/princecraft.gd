extends "res://houseboat.gd"

const PRINCECRAFT_MODEL = preload("res://boats/princecraft_holiday_dlx_ws_2016.glb")
const WHEEL_RADIUS := .145
const FLOOR := .07
const MODEL_WATERLINE_OFFSET := -.25
const OUTBOARD_PIVOT := "RH_Outboard_Steering_Pivot"
const PROPELLER_PIVOT := "RH_Propeller_Pivot"
const STEERING_WHEEL_PIVOT := "RH_Steering_Wheel_Pivot"
const THROTTLE_PIVOT := "RH_Throttle_Lever_Pivot"
const SPEEDOMETER_PIVOT := "RH_Speedometer_Needle_Pivot"
const TACHOMETER_PIVOT := "RH_Tachometer_Needle_Pivot"
const FLOOR_FILL_CENTER := Vector3(0.0, .337, .75)
const FLOOR_FILL_SIZE := Vector2(1.72, 2.90)
var black := SceneKit.paint(Color("#181c1b"), .34, .25)
var trim := SceneKit.paint(Color("#172320"), .64)
var aluminum := SceneKit.paint(Color("#c5ccca"), .35, .57)
var gold := SceneKit.paint(Color("#bb9451"), .41, .34)
var princecraft_model: Node3D
var model_pivots: Dictionary = {}
var model_pivot_rest: Dictionary = {}
var propeller_angle := 0.0


func _init() -> void:
	skiff = true
	river_engine = true
	yaw_rate = .52
	wave_response = 1.37
	turn_heel = -.13
	steering_rate = .94 * 1.15
	throttle_rate = .48
	drive_response = .66
	coast_response = 1.43
	wake_spread = .56
	wake_peak_speed = 5.8
	wheel_radius = WHEEL_RADIUS


func _ready() -> void:
	super._ready()
	name = "PrincecraftHolidayDLX"
	if is_instance_valid(motor):
		# Keep the shared outboard's RPM, gear, audio, cooling and thrust state,
		# while using the supplied model for its visible housing and propeller.
		motor.leg.visible = false
		for child: Node in motor.get_children():
			if child is MeshInstance3D:
				child.visible = false
		var audio_marker := model_marker("RH_Engine_Audio_Position")
		if audio_marker != null:
			motor.sound.position = motor.to_local(audio_marker.global_position)
			motor.load_sound.position = motor.sound.position
			startup_audio.position = motor.sound.position
			shutdown_audio.position = motor.sound.position
		animate_model_pivots(0.0)


func model_marker(node_name: String) -> Node3D:
	return princecraft_model.find_child(node_name, true, false) as Node3D if princecraft_model != null else null


func fit_mooring() -> void:
	mooring.fit([Vector3(0, .320, -1.88), Vector3(-.843, .302, 2.18), Vector3(.843, .302, 2.18)],
		[Vector3(0, .387, -2.38), Vector3(-1.013, .330, 2.14), Vector3(1.013, .330, 2.14)],
		["Bow", "Stern port", "Stern starboard"], Vector3(.841, .376, -1.43))


func helm_anchor() -> Vector3:
	return Vector3(.55, FLOOR + .04, .65)


func helm_eye_height() -> float:
	return 1.12


func status_panel_mount() -> Vector3:
	return Vector3(-.51, .79, -.61)


func board_anchor() -> Vector3:
	return Vector3(.12, FLOOR + .06, .97)


func passenger_anchor() -> Vector3:
	return Vector3(-.55, FLOOR, .65)


func fuel_tank_mount() -> Vector3:
	return Vector3(-.28, FLOOR, 1.38)


func motor_mount() -> Vector3:
	return Vector3(0, .25, 2.36)


func motor_size() -> float:
	return .74


func has_bow_spotlight() -> bool:
	return false


func uses_battery() -> bool:
	return false


func speed_limit(_towing: bool) -> float:
	return 9.5


func launch_half_beam() -> float:
	return 1.065


func waterline(at: Vector3, yaw: float) -> PackedVector2Array:
	return world_outline(at, yaw, [Vector2(0, -2.61), Vector2(.64, -1.94), Vector2(.97, -.95),
		Vector2(1.065, -.20), Vector2(1.065, 1.04), Vector2(.95, 2.33), Vector2(.31, 2.74),
		Vector2(-.31, 2.74), Vector2(-.95, 2.33), Vector2(-1.065, 1.04),
		Vector2(-1.065, -.20), Vector2(-.97, -.95), Vector2(-.64, -1.94)])


func supports_deck(world: Vector3) -> bool:
	var local := to_local(world)
	return (absf(local.x) < 1.03 and local.y > .015 and local.y < 1.95
		and local.z > -2.13 and local.z < 2.13)


func geometry() -> void:
	princecraft_model = PRINCECRAFT_MODEL.instantiate() as Node3D
	princecraft_model.name = "PrincecraftHolidayDLX2016"
	princecraft_model.position.y = MODEL_WATERLINE_OFFSET
	add_child(princecraft_model)
	for pivot_name: String in [OUTBOARD_PIVOT, PROPELLER_PIVOT, STEERING_WHEEL_PIVOT,
		THROTTLE_PIVOT, SPEEDOMETER_PIVOT, TACHOMETER_PIVOT,
		"RH_Fuel_Gauge_Needle_Pivot", "RH_Trim_Gauge_Needle_Pivot"]:
		var pivot := model_marker(pivot_name)
		if pivot != null:
			model_pivots[pivot_name] = pivot
			model_pivot_rest[pivot_name] = pivot.transform
	# Preserve the existing simple collision deck while leaving the supplied
	# detailed hull, cockpit, windscreen and canopy as the only visible geometry.
	SceneKit.collider(self, Vector3(0, FLOOR - .05, .61), Vector3(1.90, .10, 3.17))
	SceneKit.collider(self, Vector3(0, .18, -1.49), Vector3(1.28, .14, 1.17))
	add_floor_gap_fill()
	prepare_model_materials()
	batch_static_model_geometry()


func add_floor_gap_fill() -> void:
	# The imported cockpit pan leaves open seams between the bow pan, footwell
	# and raised stern deck. A thin matching floor underlay closes those water-visible gaps.
	var source := model_marker("RH_Cockpit_Floor") as MeshInstance3D
	if source == null or source.mesh == null:
		return
	var material := source.get_active_material(0)
	if material == null:
		return
	var fill := MeshInstance3D.new()
	fill.name = "RH_Cockpit_Floor_Gap_Fill"
	var plane := PlaneMesh.new()
	plane.size = FLOOR_FILL_SIZE
	fill.mesh = plane
	fill.position = FLOOR_FILL_CENTER
	fill.set_surface_override_material(0, material)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	princecraft_model.add_child(fill)
	var reference := Node3D.new()
	reference.name = "RH_Cockpit_Floor_Gap_Fill_Reference"
	reference.position = FLOOR_FILL_CENTER
	princecraft_model.add_child(reference)


func batch_static_model_geometry() -> void:
	var moving_ids: Dictionary = {}
	for pivot_name: String in [OUTBOARD_PIVOT, PROPELLER_PIVOT, STEERING_WHEEL_PIVOT, THROTTLE_PIVOT,
		SPEEDOMETER_PIVOT, TACHOMETER_PIVOT, "RH_Fuel_Gauge_Needle_Pivot", "RH_Trim_Gauge_Needle_Pivot"]:
		var pivot: Node3D = model_pivots.get(pivot_name)
		if is_instance_valid(pivot):
			moving_ids[pivot.get_instance_id()] = true
	var mesh_nodes: Array[MeshInstance3D] = []
	collect_model_meshes(princecraft_model, princecraft_model, moving_ids, false, mesh_nodes)
	var tools_by_material: Dictionary = {}
	var materials_by_key: Dictionary = {}
	var included: Array[MeshInstance3D] = []
	for mesh_node: MeshInstance3D in mesh_nodes:
		if mesh_node.mesh == null:
			continue
		var local_transform := princecraft_model.global_transform.affine_inverse() * mesh_node.global_transform
		var appended := false
		for surface_index in mesh_node.mesh.get_surface_count():
			var material: Material = mesh_node.get_active_material(surface_index)
			var material_key := material.get_instance_id() if material != null else 0
			if not tools_by_material.has(material_key):
				var surface_tool := SurfaceTool.new()
				surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools_by_material[material_key] = surface_tool
				materials_by_key[material_key] = material
			(tools_by_material[material_key] as SurfaceTool).append_from(mesh_node.mesh, surface_index, local_transform)
			appended = true
		if appended:
			included.append(mesh_node)
	for material_key: Variant in tools_by_material:
		var combined := (tools_by_material[material_key] as SurfaceTool).commit()
		if combined.get_surface_count() == 0:
			continue
		var material: Material = materials_by_key[material_key]
		if material != null:
			combined.surface_set_material(0, material)
		var batch := MeshInstance3D.new()
		batch.name = "StaticBatch_%d" % int(material_key)
		batch.mesh = combined
		princecraft_model.add_child(batch)
	for mesh_node: MeshInstance3D in included:
		mesh_node.queue_free()
	for pivot_name: String in [OUTBOARD_PIVOT, PROPELLER_PIVOT, STEERING_WHEEL_PIVOT,
		THROTTLE_PIVOT, SPEEDOMETER_PIVOT, TACHOMETER_PIVOT,
		"RH_Fuel_Gauge_Needle_Pivot", "RH_Trim_Gauge_Needle_Pivot"]:
		var pivot: Node3D = model_pivots.get(pivot_name)
		if is_instance_valid(pivot):
			batch_animated_part(pivot, moving_ids)


func prepare_model_materials() -> void:
	for mesh_node in princecraft_model.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh_node as MeshInstance3D
		if instance.mesh == null:
			continue
		for surface_index in instance.mesh.get_surface_count():
			var material: Material = instance.get_active_material(surface_index)
			if material is StandardMaterial3D and (material as StandardMaterial3D).albedo_color.a < .999:
				var standard := material as StandardMaterial3D
				standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				standard.cull_mode = BaseMaterial3D.CULL_DISABLED


func batch_animated_part(pivot_root: Node3D, moving_ids: Dictionary) -> void:
	var meshes: Array[MeshInstance3D] = []
	for child: Node in pivot_root.get_children():
		collect_model_meshes(child, pivot_root, moving_ids, false, meshes, true)
	var tools_by_material: Dictionary = {}
	var materials_by_key: Dictionary = {}
	var included: Array[MeshInstance3D] = []
	for mesh_node: MeshInstance3D in meshes:
		if mesh_node.mesh == null:
			continue
		var local_transform := pivot_root.global_transform.affine_inverse() * mesh_node.global_transform
		for surface_index in mesh_node.mesh.get_surface_count():
			var material: Material = mesh_node.get_active_material(surface_index)
			var material_key := material.get_instance_id() if material != null else 0
			if not tools_by_material.has(material_key):
				var surface_tool := SurfaceTool.new()
				surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools_by_material[material_key] = surface_tool
				materials_by_key[material_key] = material
			(tools_by_material[material_key] as SurfaceTool).append_from(mesh_node.mesh, surface_index, local_transform)
			if not included.has(mesh_node):
				included.append(mesh_node)
	for material_key: Variant in tools_by_material:
		var combined := (tools_by_material[material_key] as SurfaceTool).commit()
		if combined.get_surface_count() == 0:
			continue
		var material: Material = materials_by_key[material_key]
		if material != null:
			combined.surface_set_material(0, material)
		var batch := MeshInstance3D.new()
		batch.name = "PartBatch_%d" % int(material_key)
		batch.mesh = combined
		pivot_root.add_child(batch)
	for mesh_node: MeshInstance3D in included:
		mesh_node.queue_free()


func collect_model_meshes(node: Node, model_root: Node3D, moving_ids: Dictionary,
		in_moving_part: bool, meshes: Array[MeshInstance3D], allow_other_pivots := false) -> void:
	var is_other_pivot := allow_other_pivots and node is Node3D and node != model_root and moving_ids.has(node.get_instance_id())
	if is_other_pivot:
		return
	var is_moving := in_moving_part or moving_ids.has(node.get_instance_id())
	if node is MeshInstance3D and not is_moving:
		meshes.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		collect_model_meshes(child, model_root, moving_ids, is_moving, meshes)


func build_controls() -> void:
	var console := HelmConsole.new()
	console.trim = trim
	console.metal = aluminum
	console.accent = gold
	console.grip = black
	mount_controls(console, Transform3D(Basis(Vector3.RIGHT, -.43), Vector3(.49, .942, -.535)),
		Transform3D(Basis.IDENTITY, Vector3(.865, .552, -.103)))
	helm_wheel = model_pivots.get(STEERING_WHEEL_PIVOT)
	hide_console_visuals(helm_console, helm_console.ignition_key)
	var generated_quadrant := get_node_or_null("ThrottleQuadrant")
	if generated_quadrant is Node3D:
		(generated_quadrant as Node3D).visible = false


func hide_console_visuals(node: Node, keep_visible: Node) -> void:
	for child: Node in node.get_children():
		if child == keep_visible:
			continue
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visible = false
	if node != keep_visible:
		for child: Node in node.get_children():
			if child != keep_visible:
				hide_console_visuals(child, keep_visible)


func wake_reference_global_position() -> Vector3:
	var marker := model_marker("RH_Wake_Reference")
	return marker.global_position if marker != null else motor.prop.global_position


func update_motor(delta: float) -> void:
	super.update_motor(delta)
	animate_model_pivots(delta)


func animate_model_pivots(delta: float) -> void:
	var outboard: Node3D = model_pivots.get(OUTBOARD_PIVOT)
	if is_instance_valid(outboard) and is_instance_valid(motor):
		outboard.transform = model_pivot_rest[OUTBOARD_PIVOT] * Transform3D(Basis(Vector3.UP, motor.steering), Vector3.ZERO)
	var propeller: Node3D = model_pivots.get(PROPELLER_PIVOT)
	if is_instance_valid(propeller) and is_instance_valid(motor):
		var gear_direction := float(motor.gear)
		propeller_angle = wrapf(propeller_angle + TAU * motor.rpm / 60.0 / 2.31 * gear_direction * delta, 0.0, TAU)
		propeller.transform = model_pivot_rest[PROPELLER_PIVOT] * Transform3D(Basis(Vector3.BACK, propeller_angle), Vector3.ZERO)
	var steering_wheel: Node3D = model_pivots.get(STEERING_WHEEL_PIVOT)
	if is_instance_valid(steering_wheel):
		steering_wheel.transform = model_pivot_rest[STEERING_WHEEL_PIVOT] * \
			Transform3D(Basis(Vector3.BACK, -wheel_angle * 1.272), Vector3.ZERO)
	var throttle_lever: Node3D = model_pivots.get(THROTTLE_PIVOT)
	if is_instance_valid(throttle_lever):
		throttle_lever.transform = model_pivot_rest[THROTTLE_PIVOT] * \
			Transform3D(Basis(Vector3.RIGHT, -throttle * .65), Vector3.ZERO)
	var speedometer: Node3D = model_pivots.get(SPEEDOMETER_PIVOT)
	if is_instance_valid(speedometer):
		var speed_ratio := clampf(absf(speed) / maxf(speed_limit(false), .1), 0.0, 1.0)
		speedometer.transform = model_pivot_rest[SPEEDOMETER_PIVOT] * \
			Transform3D(Basis(Vector3.BACK, -speed_ratio * deg_to_rad(230.0)), Vector3.ZERO)
	var tachometer: Node3D = model_pivots.get(TACHOMETER_PIVOT)
	if is_instance_valid(tachometer) and is_instance_valid(motor):
		var rpm_ratio := clampf(motor.rpm / Outboard.WIDE_OPEN_RPM, 0.0, 1.0)
		tachometer.transform = model_pivot_rest[TACHOMETER_PIVOT] * \
			Transform3D(Basis(Vector3.BACK, -rpm_ratio * deg_to_rad(230.0)), Vector3.ZERO)
