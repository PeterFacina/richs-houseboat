extends Node3D

const Avatar = preload("res://pedestrians/pedestrian_avatar.gd")
const Routes = preload("res://pedestrian_routes.gd")

const NAMES := ["Rick", "Tyler", "Sarah", "Linda", "Dave"]
const PACES := [1.15, 1.60, 1.35, .90, 1.25]
# Godfather's Pizza, Giant Tiger, downtown Champlain, and two Riverbank Park walks.
const LANDMARKS := [Vector2(17965, 13392), Vector2(17981, 13273), Vector2(17970, 13328),
	Vector2(18070, 12860), Vector2(18185, 13092)]
const ACTIVE_RADIUS := 85.0

class Resident:
	var avatar: Avatar
	var random := RandomNumberGenerator.new()
	var destinations := PackedInt32Array()
	var node := -1
	var path := PackedInt64Array()
	var next := 0
	var retreating := false
	var feet := Vector3.INF
	var movement := Vector3.ZERO
	var yaw := 0.0
	var pace := 1.15
	var speed := 0.0
	var wait := 0.0
	var blocked_for := 0.0
	var yielding_for := 0.0

var routes := Routes.new()
var residents: Array[Resident] = []
var initialized := false
var frame := 0
var ground: Callable
var park_edges := PackedVector3Array()
var town_edges := PackedVector3Array()
var moving_bodies: Array[RID] = []


func setup(edges: PackedVector3Array, waterfront: PackedVector3Array,
		height: Callable, movable: Array[RID] = []) -> void:
	ground = height
	moving_bodies = movable
	park_edges = waterfront
	town_edges = edges
	for i in NAMES.size():
		var resident := Resident.new()
		resident.random.seed = hash(NAMES[i])
		resident.pace = PACES[i]
		resident.wait = resident.random.randf_range(.8, 4.0)
		residents.append(resident)


func prepare(space: PhysicsDirectSpaceState3D) -> void:
	routes.build(town_edges, park_edges)
	routes.query.exclude = moving_bodies
	routes.connect_crossings(space, ground)
	routes.seal()
	for i in residents.size():
		var landmark: Vector2 = LANDMARKS[i]
		var center := Vector3(landmark.x, ground.call(landmark.x, landmark.y), landmark.y)
		var resident := residents[i]
		var nearest := INF
		for node in routes.near(center, 35.0):
			var point := routes.points[node]
			var distance := point.distance_squared_to(center)
			if distance < nearest and routes.districts[routes.components[node]].size() >= 24 \
					and routes.clear(space, point, point):
				resident.node = node
				nearest = distance
		if resident.node < 0:
			push_warning("No clear pedestrian route near %s" % NAMES[i])
			continue
		var district := routes.components[resident.node]
		resident.feet = routes.points[resident.node]
		# Fix a set of local stops from the authored sidewalks. The host shuffles the
		# stops on each trip and replans when a link is blocked.
		for node in routes.near(resident.feet, 47.0):
			if routes.components[node] != district:
				continue
			var point := routes.points[node]
			var spaced := point.distance_squared_to(resident.feet) >= 64.0
			for stop in resident.destinations:
				spaced = spaced and point.distance_squared_to(routes.points[stop]) >= 36.0
			if spaced and routes.clear(space, point, point):
				resident.destinations.append(node)
	routes.query.exclude = []
	initialized = true


func tick(delta: float, camera: Camera3D, peers: Array[Dictionary], authoritative: bool,
		incoming: PackedVector3Array) -> void:
	if authoritative:
		var space := get_world_3d().direct_space_state
		if not initialized:
			prepare(space)
		routes.recheck_blocked_links(delta, space)
		frame = (frame + 1) % 4
		for i in residents.size():
			var resident := residents[i]
			var near_player := is_near_player(resident.feet, camera.global_position, peers)
			if near_player or frame == i % 4:
				simulate(resident, delta if near_player else delta * 4.0, space)
			display(i, resident.feet, resident.movement, resident.yaw, camera.global_position, delta)
		return

	for i in residents.size():
		var feet := Vector3.INF
		var motion := Vector3.ZERO
		if incoming.size() == residents.size() * 2:
			feet = incoming[i * 2]
			motion = incoming[i * 2 + 1]
		display(i, feet, Vector3(motion.y, 0, motion.z), motion.x, camera.global_position, delta)


func snapshot() -> PackedVector3Array:
	if not initialized:
		return PackedVector3Array()
	var result := PackedVector3Array()
	for resident in residents:
		result.append(resident.feet)
		result.append(Vector3(resident.yaw, resident.movement.x, resident.movement.z))
	return result


func is_near_player(at: Vector3, eye: Vector3, peers: Array[Dictionary]) -> bool:
	if eye.distance_squared_to(at) < ACTIVE_RADIUS * ACTIVE_RADIUS:
		return true
	for peer in peers:
		if Vector3(peer.at).distance_squared_to(at) < ACTIVE_RADIUS * ACTIVE_RADIUS:
			return true
	return false


func simulate(resident: Resident, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	resident.movement = Vector3.ZERO
	if resident.node < 0:
		return
	if resident.wait > 0.0:
		resident.wait -= delta
		resident.speed = 0.0
		return
	if resident.retreating:
		if advance(resident, routes.points[resident.node], delta, space, true):
			resident.retreating = false
			resident.wait = resident.random.randf_range(.5, 1.4)
		return
	if resident.next >= resident.path.size():
		resident.path = choose_path(resident)
		resident.next = 1
		if resident.path.size() < 2:
			resident.wait = resident.random.randf_range(.7, 1.5)
			return
	var next := int(resident.path[resident.next])
	if not routes.graph.are_points_connected(resident.node, next):
		retreat(resident)
	elif advance(resident, routes.points[next], delta, space, resident.next == resident.path.size() - 1):
		resident.node = next
		resident.next += 1
		if resident.next == resident.path.size():
			resident.wait = resident.random.randf_range(2.5, 7.0)
	elif resident.blocked_for > 2.2:
		routes.block_link(resident.node, next)
		retreat(resident)
	elif resident.yielding_for > 1.2:
		retreat(resident)


func retreat(resident: Resident) -> void:
	resident.path.clear()
	resident.next = 0
	resident.retreating = true
	resident.speed = 0.0
	resident.blocked_for = 0.0
	resident.yielding_for = 0.0


func choose_path(resident: Resident) -> PackedInt64Array:
	var stops := resident.destinations.duplicate()
	while not stops.is_empty():
		var choice := resident.random.randi_range(0, stops.size() - 1)
		var node := stops[choice]
		stops.remove_at(choice)
		if resident.feet.distance_squared_to(routes.points[node]) < 25.0:
			continue
		var busy := false
		for other in residents:
			if other == resident:
				continue
			if other.feet.distance_squared_to(routes.points[node]) < 4.0 or (
					other.next < other.path.size() and other.path[-1] == node):
				busy = true
				break
		if not busy:
			var path := routes.graph.get_id_path(resident.node, node)
			if path.size() >= 2:
				return path
	return PackedInt64Array()


func advance(resident: Resident, target: Vector3, delta: float,
		space: PhysicsDirectSpaceState3D, stopping: bool) -> bool:
	var previous := resident.feet
	var gap := previous.distance_to(target)
	if gap < .005:
		resident.feet = target
		resident.blocked_for = 0.0
		return true
	var planar := Vector2(target.x - previous.x, target.z - previous.z)
	resident.yaw = atan2(-planar.x, -planar.y)
	var pace := resident.pace
	if stopping:
		pace = minf(pace, maxf(.24, sqrt(2.0 * 3.0 * gap)))
	resident.speed = move_toward(resident.speed, pace, delta * 3.0)
	var next := previous.move_toward(target, resident.speed * delta)
	for other in residents:
		if other != resident and next.distance_squared_to(other.feet) < .58 * .58 \
				and next.distance_squared_to(other.feet) < previous.distance_squared_to(other.feet):
			resident.speed = 0.0
			resident.yielding_for += delta
			return false
	resident.yielding_for = 0.0
	if not routes.clear(space, previous, next):
		resident.speed = 0.0
		resident.blocked_for += delta
		return false
	resident.feet = next
	resident.blocked_for = 0.0
	resident.movement = (next - previous) / delta
	return next == target


func display(index: int, feet: Vector3, movement: Vector3, yaw: float, eye: Vector3, delta: float) -> void:
	var resident := residents[index]
	var radius := ACTIVE_RADIUS + 12.0 if resident.avatar != null and resident.avatar.visible else ACTIVE_RADIUS
	var available := feet.is_finite() and eye.distance_squared_to(feet) <= radius * radius
	if not available:
		if resident.avatar != null and resident.avatar.visible:
			resident.avatar.hide()
			resident.avatar.established = false
		return
	if resident.avatar == null:
		resident.avatar = Avatar.new()
		resident.avatar.name = NAMES[index]
		add_child(resident.avatar)
		resident.avatar.setup(index)
	resident.avatar.show()
	resident.avatar.present(feet, movement, yaw, delta)
