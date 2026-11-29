extends SceneTree

const STEP := 1.0 / 60.0
var failures := 0

class GroundFixture extends "res://game_world.gd":
	var input_enabled := true

	func _ready() -> void:
		cabin = Cabin.new()
		add_child(cabin)
		add_child(pause_menu)
		build_player()
		player.position = Vector3.ZERO
		stand_query.shape = player_collision.shape.duplicate()
		stand_query.collision_mask = player.collision_mask
		stand_query.exclude = [player.get_rid()]
		set_physics_process(false)
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)

	func play_input() -> bool:
		return input_enabled

	func collect_orphans(node: Node, visited: Dictionary, orphans: Array[Node]) -> void:
		if visited.has(node):
			return
		visited[node] = true
		for property: Dictionary in node.get_property_list():
			if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				continue
			var value: Variant = node.get(property.name)
			if value is Node and is_instance_valid(value):
				if value.get_parent() == null and not value.is_inside_tree() and not orphans.has(value):
					orphans.append(value)
				collect_orphans(value, visited, orphans)


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func block(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.position = at
	body.add_child(collider)
	root.add_child(body)
	return body


func run() -> void:
	block(Vector3(0, -.5, 0), Vector3(20, 1, 20))
	var world := GroundFixture.new()
	root.add_child(world)
	await physics_frame
	world.walk_on_ground(STEP, Vector3.ZERO, false)
	check(world.player.is_on_floor(), "Fixture must start grounded")

	Input.action_press("crouch")
	await physics_frame
	world.walk_on_ground(STEP, Vector3.ZERO, true)
	check(world.crouched and world.player.velocity.y > 0.0, "Jump must launch from crouch")
	check(is_equal_approx(world.player.velocity.y, 4.0), "Tuck must use standard vertical launch speed")
	var capsule := world.player_collision.shape as CapsuleShape3D
	check(capsule.height < world.crouch_height, "Takeoff must tuck the capsule")
	var saw_apex := false
	for frame in range(60):
		await physics_frame
		var was_tucked := world.crouch_tucked
		var previous_velocity := world.player.velocity.y
		var previous_eye := world.eye.global_position.y
		world.walk_on_ground(STEP, Vector3.ZERO, frame == 4)
		if was_tucked and not world.crouch_tucked:
			saw_apex = true
			var eye_delta := world.eye.global_position.y - previous_eye
			print("Apex untuck: eye delta %.4f m, velocity %.4f to %.4f m/s" % [
				eye_delta, previous_velocity, world.player.velocity.y])
			check(eye_delta <= .001 and eye_delta >= -.015, "Eye must start descending smoothly at the apex")
			check(is_equal_approx(world.player.velocity.y, previous_velocity - STEP * 13.0),
				"Capsule expansion must preserve normal gravity")
		if frame == 4:
			check(world.player.velocity.y < 4.0, "Pressing jump midair must not reset velocity")
	check(saw_apex, "Fixture must exercise capsule expansion at the apex")
	check(world.player.is_on_floor() and world.crouched, "Holding crouch must land crouched")
	check(is_equal_approx(capsule.height, world.crouch_height), "Landing must restore crouch capsule")
	check(absf(world.player.position.y) < .015, "Landing must return feet to floor level")

	var ledge := block(Vector3(1.75, .36, 0), Vector3(2, .72, 4))
	await physics_frame
	world.walk_on_ground(STEP, Vector3.RIGHT, true)
	for frame in range(45):
		await physics_frame
		world.walk_on_ground(STEP, Vector3.RIGHT, false)
	check(world.player.is_on_floor() and world.player.position.y > .70,
		"Tucked jump must reach a ledge above the standard jump's apex")
	ledge.queue_free()
	world.player.position = Vector3.ZERO
	world.player.velocity = Vector3.ZERO
	await physics_frame
	world.walk_on_ground(STEP, Vector3.ZERO, false)

	var ceiling := block(Vector3(0, 1.54, 0), Vector3(5, .35, 5))
	Input.action_release("crouch")
	await physics_frame
	world.walk_on_ground(STEP, Vector3.ZERO, false)
	check(world.crouched, "Low ceiling must prevent standing")
	Input.action_press("crouch")
	world.walk_on_ground(STEP, Vector3.ZERO, true)
	for frame in range(36):
		await physics_frame
		world.walk_on_ground(STEP, Vector3.ZERO, false)
	check(world.player.is_on_floor() and world.crouched, "Low ceiling must allow safe crouched landing")
	ceiling.queue_free()
	Input.action_release("crouch")
	await physics_frame
	world.walk_on_ground(STEP, Vector3.ZERO, false)
	check(not world.crouched, "Release must stand once there is clearance")

	world.walk_on_ground(STEP, Vector3.ZERO, true)
	check(not world.crouch_tucked and is_equal_approx(world.player.velocity.y, 4.0),
		"Normal jump must keep its launch speed and standing capsule")
	for frame in range(45):
		await physics_frame
		world.walk_on_ground(STEP, Vector3.ZERO, false)

	Input.action_press("sprint")
	for frame in range(12):
		await physics_frame
		world.walk_on_ground(STEP, Vector3.RIGHT, false)
	check(world.sprint_blend > 0.0, "Fixture must be sprinting before crouch jump")
	Input.action_press("crouch")
	await physics_frame
	world.walk_on_ground(STEP, Vector3.RIGHT, true)
	check(world.crouch_tucked and is_equal_approx(world.player.velocity.x, world.crouch_speed),
		"Jumping from sprint into crouch must use crouched movement speed")
	Input.action_release("sprint")
	for frame in range(45):
		await physics_frame
		var previous_eye := world.eye.global_position.y
		var was_tucked := world.crouch_tucked
		world.walk_on_ground(STEP, Vector3.RIGHT, false)
		if was_tucked and not world.crouch_tucked:
			check(world.eye.global_position.y <= previous_eye + .001,
				"Moving crouch jump must start descending without an upward camera snap")
	check(world.player.is_on_floor() and world.crouched, "Moving crouch jump must land crouched")
	Input.action_release("crouch")

	world.input_enabled = false
	world.walk_on_ground(STEP, Vector3.ZERO, true)
	check(world.player.is_on_floor(), "Blocked input must not launch a jump")

	var help := preload("res://river_backpack.gd").new()
	root.add_child(help)
	for context: int in help.ControlContext.values():
		help.set_control_context(context, true)
		help.update_displays(.2, false, true)
		check(help.controls.visible and help.controls_rows.get_child_count() > 0, "Each F1 context must show rows")
	var original_jump := InputMap.action_get_events(&"jump")
	InputMap.action_erase_events(&"jump")
	var rebind := InputEventKey.new()
	rebind.physical_keycode = KEY_Z
	InputMap.action_add_event(&"jump", rebind)
	help.set_control_context(help.ControlContext.FOOT, true)
	help.update_displays(.2, false, true)
	var jump_key := help.controls_rows.get_child(1).get_child(0) as Label
	check(jump_key.text == "Z", "F1 must show a rebound jump key")
	InputMap.action_erase_events(&"jump")
	for binding: InputEvent in original_jump:
		InputMap.action_add_event(&"jump", binding)
	help.set_control_context(help.ControlContext.FOOT, false)
	help.update_displays(.2, false, true)
	check(not help.controls.visible, "F1 must stay hidden while gameplay input is blocked")
	help.free()

	if failures == 0:
		print("PASS: crouch jump, airborne input, ledge clearance, landing, overhead clearance and F1 contexts")
	var orphans: Array[Node] = []
	world.collect_orphans(world, {}, orphans)
	for orphan: Node in orphans:
		if is_instance_valid(orphan):
			orphan.free()
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
