extends SceneTree

const PRINCECRAFT_SCENE = preload("res://princecraft.tscn")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run_checks")


func run_checks() -> void:
	var boat := PRINCECRAFT_SCENE.instantiate()
	root.add_child(boat)
	await process_frame
	await process_frame
	var model: Node3D = boat.get("princecraft_model")
	check(is_instance_valid(model), "Imported Princecraft model instantiated")
	if not is_instance_valid(model):
		finish()
		return
	for marker_name: String in ["RH_Driver_Seat", "RH_Passenger_Seat", "RH_Driver_Camera",
		"RH_Passenger_Camera", "RH_Boarding_Port", "RH_Boarding_Starboard",
		"RH_Bow_Fishing_Position", "RH_Rear_Fishing_Position", "RH_Waterline",
		"RH_Bow_Reference", "RH_Stern_Reference", "RH_Engine_Audio_Position", "RH_Wake_Reference"]:
		check(model.find_child(marker_name, true, false) != null, "Model marker %s exists" % marker_name)
	for pivot_name: String in ["RH_Outboard_Steering_Pivot", "RH_Propeller_Pivot",
		"RH_Steering_Wheel_Pivot", "RH_Throttle_Lever_Pivot", "RH_Speedometer_Needle_Pivot",
		"RH_Tachometer_Needle_Pivot", "RH_Fuel_Gauge_Needle_Pivot", "RH_Trim_Gauge_Needle_Pivot"]:
		check(model.find_child(pivot_name, true, false) != null, "Model animation pivot %s exists" % pivot_name)
	var waterline: Node3D = model.find_child("RH_Waterline", true, false)
	check(absf(waterline.global_position.y) < .02, "Waterline marker meets the boat's mean water level")
	check(boat.mooring.leads.size() == 3 and absf(boat.mooring.leads[0].x) < .01
		and boat.mooring.leads[1].x < -.9 and boat.mooring.leads[2].x > .9,
		"Dock lines originate at the bow cleat and both stern cleats")
	var driver_camera: Node3D = model.find_child("RH_Driver_Camera", true, false)
	check(absf(boat.helm_anchor().y + boat.helm_eye_height() - driver_camera.global_position.y) < .02,
		"Driver camera matches its imported reference marker")
	var static_batches := 0
	var visible_meshes := 0
	var transparent_materials := 0
	for child: Node in model.get_children():
		if child is MeshInstance3D and child.name.begins_with("StaticBatch_"):
			static_batches += 1
	for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
		if mesh_node.visible and mesh_node.mesh != null:
			visible_meshes += 1
			for surface_index in mesh_node.mesh.get_surface_count():
				var material: Material = mesh_node.get_active_material(surface_index)
				if material is BaseMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					transparent_materials += 1
	check(static_batches > 0 and static_batches <= 45, "Static geometry is batched by material (%d batches)" % static_batches)
	check(visible_meshes <= 70, "Batched model keeps visible mesh count practical (%d meshes)" % visible_meshes)
	check(transparent_materials > 0, "Transparent glazing material survives static batching")
	var collisions := boat.find_children("*", "CollisionShape3D", true, false)
	check(collisions.size() >= 2, "Simple deck and cockpit collision shapes remain")

	boat.ignition = 2
	boat.throttle = .65
	boat.wheel_angle = .65
	boat.speed = 4.75
	boat.update_motor(.5)
	var pivots: Dictionary = boat.get("model_pivots")
	var rest: Dictionary = boat.get("model_pivot_rest")
	var outboard: Node3D = pivots["RH_Outboard_Steering_Pivot"]
	var propeller: Node3D = pivots["RH_Propeller_Pivot"]
	var propeller_meshes := propeller.find_children("*", "MeshInstance3D", true, false)
	var steering_wheel: Node3D = pivots["RH_Steering_Wheel_Pivot"]
	var throttle_lever: Node3D = pivots["RH_Throttle_Lever_Pivot"]
	var speedometer: Node3D = pivots["RH_Speedometer_Needle_Pivot"]
	var tachometer: Node3D = pivots["RH_Tachometer_Needle_Pivot"]
	print("PRINCECRAFT_STATE gear=", boat.motor.gear, " rpm=", boat.motor.rpm,
		" propeller_angle=", boat.get("propeller_angle"), " batches=", static_batches, "/", visible_meshes)
	check(absf(outboard.rotation.y) > .1, "Outboard follows actual steering state")
	var wheel_rest: Transform3D = rest["RH_Steering_Wheel_Pivot"]
	var wheel_delta: Transform3D = wheel_rest.affine_inverse() * steering_wheel.transform
	check(steering_wheel.transform.basis.z.is_equal_approx(wheel_rest.basis.z)
		and absf(wheel_rest.basis.z.z) > .85, "Wheel turns around the physical axle")
	check(absf(wheel_delta.basis.get_euler().z) > .2,
		"Steering wheel follows the helm angle")
	check(boat.get("propeller_angle") > .1, "Propeller spins in forward gear")
	check(propeller.transform != rest["RH_Propeller_Pivot"], "Propeller pivot applies its dynamic spin transform")
	check(not propeller_meshes.is_empty(), "Propeller geometry remains attached to its animated pivot")
	check(absf(throttle_lever.rotation.x) > .1, "Throttle lever follows forward throttle")
	check(speedometer.transform != boat.get("model_pivot_rest")["RH_Speedometer_Needle_Pivot"],
		"Speedometer responds to boat speed")
	check(tachometer.transform != boat.get("model_pivot_rest")["RH_Tachometer_Needle_Pivot"],
		"Tachometer responds to engine RPM")
	var forward_angle: float = boat.get("propeller_angle")
	boat.throttle = -.32
	boat.speed = -1.0
	boat.update_motor(.25)
	var reverse_delta := wrapf(boat.get("propeller_angle") - forward_angle + PI, 0.0, TAU) - PI
	check(reverse_delta < 0.0, "Propeller reverses in reverse gear")
	boat.ignition = 0
	boat.throttle = 0.0
	var stopped_angle: float = boat.get("propeller_angle")
	boat.update_motor(.25)
	check(is_equal_approx(boat.get("propeller_angle"), stopped_angle), "Propeller stops in neutral with engine off")
	finish()


func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures.append(description)
		push_error("FAIL: " + description)


func finish() -> void:
	if failures.is_empty():
		print("PRINCECRAFT_MODEL_CHECKS_OK")
		quit(0)
	else:
		print("PRINCECRAFT_MODEL_CHECKS_FAILED count=", failures.size())
		quit(1)
