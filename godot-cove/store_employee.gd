extends Node3D

const Avatar = preload("res://crew_avatar.gd")
const Kit = preload("res://scenery.gd")
const SPEED := 1.15
const WORK_SECONDS := 5.0
const CLEARANCE := .78
const ACTIVE_DISTANCE := 36.0

var avatar: Avatar
var display_name: String
var dialogue: String
var role: String
var route: Array[Vector3]
var workstation_facing: Vector3
var waypoint := 0
var working := WORK_SECONDS
var facing: Vector3
var prop: Node3D


func setup(employee_name: String, appearance: int, stops: Array[Vector3], direction: Vector3,
		assignment: String, greeting: String) -> void:
	display_name = employee_name
	dialogue = greeting
	role = assignment
	route = stops
	position = stops[0]
	workstation_facing = direction
	facing = direction
	avatar = Avatar.new()
	add_child(avatar)
	avatar.setup(display_name, appearance, Color("#a42e38"), true, true)
	prop = Node3D.new()
	add_child(prop)
	var wood := Kit.paint(Color("#b38a50"))
	var metal := Kit.paint(Color("#535c5e"))
	match role:
		"sweep":
			Kit.box_at(prop, Vector3(0, .18, 0), Vector3(.027, 1.55, .027), wood)
			Kit.box_at(prop, Vector3(0, -.60, 0), Vector3(.34, .09, .09), metal)
		"stock":
			Kit.box_at(prop, Vector3.ZERO, Vector3(.26, .18, .19), wood)
			Kit.box_at(prop, Vector3(0, .092, 0), Vector3(.045, .006, .19), metal)
		"yard":
			Kit.box_at(prop, Vector3.ZERO, Vector3(.42, .105, .25), wood)
			for side in [-1, 1]:
				Kit.box_at(prop, Vector3(.12 * side, .055, 0), Vector3(.022, .008, .25), metal)
	hide()


func advance(delta: float, player_at: Vector3, open: bool, peers: Array) -> void:
	visible = open and global_position.distance_squared_to(player_at) < ACTIVE_DISTANCE * ACTIVE_DISTANCE
	if not visible:
		return
	var old_position := global_position
	var reach := 0.0
	var phase := 0.0
	if working > 0.0:
		var progress := WORK_SECONDS - working
		phase = .5 + .5 * sin(progress * (7.0 if role == "sweep" else 3.2))
		reach = smoothstep(0.0, .28, progress) * smoothstep(0.0, .45, working)
		working = maxf(0.0, working - delta)
		if working == 0.0:
			waypoint = (waypoint + 1) % route.size()
	else:
		var target := route[waypoint]
		var next := position.move_toward(target, SPEED * delta)
		if path_clear(to_global(next - position), player_at, peers):
			var direction := position.direction_to(next)
			position = next
			if direction.length_squared() > .001:
				facing = direction
			if position.is_equal_approx(target):
				facing = workstation_facing
				working = WORK_SECONDS
	var movement := (global_position - old_position) / maxf(delta, .001)
	var forward := get_parent_node_3d().global_basis * facing
	var yaw := atan2(-forward.x, -forward.z)
	avatar.apply_sample({"at": global_position, "yaw": yaw, "onboard": false,
		"animation": {"move": movement, "tool": "store_work", "reach": reach,
			"work_role": role, "work_phase": phase}}, self, delta, Time.get_ticks_msec() * .001, player_at)
	prop.visible = reach > .1
	if prop.visible:
		var grip: Vector3 = avatar.to_global(avatar.joint_positions[0].lerp(avatar.joint_positions[1], .5))
		prop.global_transform = Transform3D(avatar.global_basis, grip)
		if role == "sweep":
			prop.rotate_object_local(Vector3.FORWARD, (phase - .5) * .46)


func path_clear(next: Vector3, player_at: Vector3, peers: Array) -> bool:
	if obstructed_by(next, player_at):
		return false
	for peer: Node3D in peers:
		if is_instance_valid(peer) and obstructed_by(next, peer.global_position):
			return false
	var lift := Vector3.UP * .70
	var ray := PhysicsRayQueryParameters3D.create(global_position + lift, next + lift, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func obstructed_by(next: Vector3, person: Vector3) -> bool:
	if absf(next.y - person.y) > 1.25:
		return false
	var distance := Vector2(next.x - person.x, next.z - person.z).length_squared()
	var current := Vector2(global_position.x - person.x, global_position.z - person.z).length_squared()
	return distance < CLEARANCE * CLEARANCE and distance < current
