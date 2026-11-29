extends Node3D

const Avatar = preload("res://pedestrians/pedestrian_avatar.gd")
const Routes = preload("res://pedestrian_routes.gd")
const RouteDebug = preload("res://pedestrian_route_debug.gd")

const NAMES := ["Rick", "Tyler", "Sarah", "Linda", "Dave", "Mark", "Emily", "Daniel", "Jessica",
	"Robert", "Amanda", "Frank", "Carol", "Ben", "Helen", "Michael", "Priya", "Chris", "Olivia", "George"]
const PACES := [1.15, 1.60, 1.35, .90, 1.25, 1.30, 1.22, 1.44, 1.29, 1.16,
	1.18, 1.08, 1.00, 1.56, .94, 1.36, 1.27, 1.52, 1.38, 1.06]
const UPDATE_GROUPS := 8
# Godfather's Pizza, Giant Tiger, downtown Champlain, and two Riverbank Park walks.
const LANDMARKS := [Vector2(17965, 13392), Vector2(17981, 13273), Vector2(17970, 13328),
	Vector2(18070, 12860), Vector2(18185, 13092),
	Vector2(17864, 13145), Vector2(17966, 13354), Vector2(18095, 13353),
	Vector2(17982, 13300), Vector2(18211, 13316), Vector2(17888, 13482),
	Vector2(18017, 12652), Vector2(18217, 13122), Vector2(17961, 12666),
	Vector2(18425, 13754), Vector2(17723, 13135), Vector2(18018, 13515),
	Vector2(18262, 13257), Vector2(18092, 12918), Vector2(17302, 13070)]
const ACTIVE_RADIUS := 85.0
const MIN_JOURNEY := 20.0
const MAX_JOURNEY := 500.0
const RECENT_SEGMENTS := 120
const DESTINATION_MARKERS := {
	"Godfather's Pizza": Vector2(17965.5, 13391.83),
	"Giant Tiger": Vector2(17981.15, 13272.91),
	"Champlain storefronts": Vector2(17966.21, 13327.66),
	"Forest Avenue corner": Vector2(17967, 13406),
	"Riverbank promenade": Vector2(18069.87, 12860.07),
	"Waterfront lookout": Vector2(18191.12, 13088.3),
	"Riverbank gazebo": Vector2(18219.37, 13123.35),
	"Pier Road approach": Vector2(18024.4, 12648.8),
	"Hillcrest sidewalk": Vector2(18143.62, 13320.08),
	"Town Hall east walk": Vector2(17985, 13357),
	"Glendale neighbourhood": Vector2(18018, 13515),
	"Hillcrest neighbourhood": Vector2(18425, 13754),
	"Ridge Road west walk": Vector2(17723, 13135),
	"Deep River Road east walk": Vector2(18211, 13316),
	"Riverbank trail": Vector2(18092, 12918),
}

class Resident:
	var avatar: Avatar
	var random := RandomNumberGenerator.new()
	var node := -1
	var destination := -1
	var path := PackedInt64Array()
	var distance_after_waypoint := PackedFloat32Array()
	var next := 0
	var remaining := 0.0
	var travelled := 0.0
	var recent_destinations := PackedInt32Array()
	var recent_segments: Array[Vector2i] = []
	var previous_direction := Vector3.ZERO
	var retreating := false
	var recovery_attempts := 0
	var feet := Vector3.INF
	var movement := Vector3.ZERO
	var yaw := 0.0
	var pace := 1.15
	var speed := 0.0
	var wait := 0.0
	var meetup_node := -1
	var meetup_waiting := false
	var conversation_peer := 0
	var conversation_until := 0
	var blocked_for := 0.0
	var yielding_for := 0.0
	var distance_walked := 0.0
	var planned_count := 0
	var failed_plans := 0
	var recoveries := 0
	var abandoned := 0
	var interrupted := false
	var arrivals: Array[Dictionary] = []

var routes := Routes.new()
var residents: Array[Resident] = []
var initialized := false
var frame := 0
var ground: Callable
var park_edges := PackedVector3Array()
var town_edges := PackedVector3Array()
var moving_bodies: Array[RID] = []
var destinations: Dictionary[int, PackedInt32Array] = {}
var named_stops: Dictionary[int, String] = {}
var route_debug: RouteDebug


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
		resident.wait = resident.random.randf_range(.8, 4.0 if i < 5 else 8.0)
		residents.append(resident)


func prepare(space: PhysicsDirectSpaceState3D) -> void:
	routes.build(town_edges, park_edges)
	routes.query.exclude = moving_bodies
	routes.connect_seams(space)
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
					and routes.clear(space, point, point) and not residents.any(
						func(other: Resident) -> bool: return other.feet.distance_squared_to(point) < 64.0):
				resident.node = node
				nearest = distance
		if resident.node < 0:
			push_warning("No clear pedestrian route near %s" % NAMES[i])
			continue
		resident.feet = routes.points[resident.node]
		destinations[routes.components[resident.node]] = PackedInt32Array()
	for label: String in DESTINATION_MARKERS:
		var at: Vector2 = DESTINATION_MARKERS[label]
		var center := Vector3(at.x, ground.call(at.x, at.y), at.y)
		var best := -1
		var distance := 24.0 * 24.0
		for node in routes.near(center, 24.0):
			var point := routes.points[node]
			if destinations.has(routes.components[node]) and center.distance_squared_to(point) < distance \
					and routes.clear(space, point, point):
				best = node
				distance = center.distance_squared_to(point)
		if best >= 0:
			named_stops[best] = label
			destinations[routes.components[best]].append(best)
	for district in destinations:
		var stops := destinations[district]
		# Fill in long connected stretches with spaced sidewalk and trail stops.
		for node in routes.districts[district]:
			var point := routes.points[node]
			var spaced := true
			for stop in stops:
				if point.distance_squared_to(routes.points[stop]) < 34.0 * 34.0:
					spaced = false
					break
			if spaced and routes.clear(space, point, point):
				stops.append(node)
		destinations[district] = stops
	routes.query.exclude = []
	initialized = true


func tick(delta: float, camera: Camera3D, peers: Array[Dictionary], authoritative: bool,
		incoming: PackedVector3Array) -> void:
	if authoritative:
		var space := get_world_3d().direct_space_state
		if not initialized:
			prepare(space)
		routes.recheck_blocked_links(delta, space)
		frame = (frame + 1) % UPDATE_GROUPS
		for i in residents.size():
			var resident := residents[i]
			var near_player := is_near_player(resident.feet, camera.global_position, peers)
			var planning_frame := frame == i % UPDATE_GROUPS
			if near_player or planning_frame:
				simulate(resident, delta if near_player else delta * UPDATE_GROUPS, space, planning_frame)
			display(i, resident.feet, resident.movement, resident.yaw, camera.global_position, delta)
		if is_instance_valid(route_debug):
			route_debug.update_routes(delta, routes, residents)
		return

	var slots := mini(residents.size(), incoming.size() / 2) if incoming.size() % 2 == 0 else 0
	for i in residents.size():
		var feet := Vector3.INF
		var motion := Vector3.ZERO
		if i < slots:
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


func toggle_route_debug() -> void:
	if is_instance_valid(route_debug):
		route_debug.queue_free()
		route_debug = null
	elif initialized and OS.is_debug_build():
		route_debug = RouteDebug.new()
		add_child(route_debug)
		route_debug.build(routes, named_stops)


func is_near_player(at: Vector3, eye: Vector3, peers: Array[Dictionary]) -> bool:
	if eye.distance_squared_to(at) < ACTIVE_RADIUS * ACTIVE_RADIUS:
		return true
	for peer in peers:
		if Vector3(peer.at).distance_squared_to(at) < ACTIVE_RADIUS * ACTIVE_RADIUS:
			return true
	return false


func assign_meetup(index: int, stop: String) -> void:
	if not initialized or index < 0 or index >= residents.size():
		return
	var resident := residents[index]
	for node: int in named_stops:
		if named_stops[node] != stop or resident.meetup_node == node or resident.node < 0:
			continue
		if routes.components[node] != routes.components[resident.node]:
			continue
		reset_journey(resident)
		resident.wait = 0
		resident.conversation_until = 0
		resident.meetup_node = node
		resident.meetup_waiting = resident.node == node and resident.feet.distance_to(routes.points[node]) < .25
		resident.retreating = resident.feet.distance_to(routes.points[resident.node]) > .25
		return


func clear_meetup(index: int) -> void:
	if index < 0 or index >= residents.size():
		return
	var resident := residents[index]
	resident.meetup_node = -1
	resident.meetup_waiting = false
	resident.wait = 0
	resident.conversation_until = 0
	reset_journey(resident)
	if resident.node >= 0:
		resident.retreating = resident.feet.distance_to(routes.points[resident.node]) > .25


func simulate(resident: Resident, delta: float, space: PhysicsDirectSpaceState3D, can_plan := true) -> void:
	if resident.meetup_waiting:
		resident.movement = Vector3.ZERO
		return
	if resident.conversation_until > Time.get_ticks_msec():
		resident.movement = Vector3.ZERO
		return
	resident.conversation_peer = 0
	var before := resident.feet
	resident.movement = Vector3.ZERO
	if resident.node < 0:
		return
	if resident.wait > 0.0:
		resident.wait -= delta
		return
	if resident.retreating:
		if advance(resident, routes.points[resident.node], delta, space, true):
			resident.retreating = false
			resident.path.clear()
			resident.wait = 1.4
		record_motion(resident, before, delta)
		return
	if resident.next >= resident.path.size():
		if not can_plan or not plan(resident):
			return

	var time := delta
	for step in 8:
		var waypoint := int(resident.path[resident.next])
		if not routes.graph.are_points_connected(resident.node, waypoint):
			begin_recovery(resident)
			break
		var target := routes.points[waypoint]
		var previous := resident.feet
		var stopping := waypoint == resident.destination
		if not advance(resident, target, time, space, stopping):
			if resident.blocked_for >= 2.6:
				routes.block_link(resident.node, waypoint)
				begin_recovery(resident)
			break
		resident.recent_segments.append(segment(resident.node, waypoint))
		if resident.recent_segments.size() > RECENT_SEGMENTS:
			resident.recent_segments.pop_front()
		resident.node = waypoint
		resident.next += 1
		if stopping:
			record_motion(resident, before, delta)
			arrive(resident)
			return
		# Consume only the time used to reach this waypoint. The next edge
		# starts immediately even when the current edge is shorter than one step.
		time -= previous.distance_to(resident.feet) / maxf(resident.speed, .001)
		if time <= .0001:
			break
	record_motion(resident, before, delta)


func plan(resident: Resident) -> bool:
	resident.planned_count += 1
	if resident.meetup_node >= 0:
		resident.destination = resident.meetup_node
		if resident.node == resident.meetup_node:
			resident.meetup_waiting = true
			return false
	if resident.destination >= 0:
		resident.path = routes.graph.get_id_path(resident.node, resident.destination)
	else:
		resident.path = choose_path(resident)
	if resident.path.size() >= 2:
		resident.destination = resident.path[-1]
		resident.next = 1
		resident.distance_after_waypoint.resize(resident.path.size())
		resident.distance_after_waypoint[-1] = 0.0
		for i in range(resident.path.size() - 2, -1, -1):
			var distance := routes.points[resident.path[i]].distance_to(routes.points[resident.path[i + 1]])
			resident.distance_after_waypoint[i] = resident.distance_after_waypoint[i + 1] + distance
		resident.remaining = resident.distance_after_waypoint[0]
		return true
	resident.failed_plans += 1
	resident.wait = 3.0
	if resident.destination >= 0:
		resident.recovery_attempts += 1
		if resident.recovery_attempts >= 6:
			resident.abandoned += 1
			# Don't immediately pick the now inaccessible stop again.
			remember_destination(resident)
			reset_journey(resident)
	return false


func choose_path(resident: Resident) -> PackedInt64Array:
	var best := PackedInt64Array()
	var best_score := -INF
	for node in destinations[routes.components[resident.node]]:
		if node == resident.node or resident.feet.distance_squared_to(routes.points[node]) > MAX_JOURNEY ** 2:
			continue
		var occupied := false
		for other in residents:
			if other != resident and (other.destination == node or other.feet.distance_squared_to(routes.points[node]) < 4.0):
				occupied = true
				break
		if occupied:
			continue
		var path := routes.graph.get_id_path(resident.node, node)
		var length := routes.path_distance(path)
		if length < MIN_JOURNEY or length > MAX_JOURNEY:
			continue
		var score := 40.0 - maxf(0.0, 100.0 - length) * 1.7 - maxf(0.0, length - 300.0) * .10
		score += resident.random.randf_range(0.0, 20.0)
		if named_stops.has(node):
			score += 9.0
		if resident.recent_destinations.has(node):
			score -= 38.0
			if node == resident.recent_destinations[-1]:
				score -= 32.0
		var direction := (routes.points[path[1]] - routes.points[path[0]]).slide(Vector3.UP).normalized()
		score += 16.0 * direction.dot(resident.previous_direction)
		for i in range(1, mini(path.size(), 27)):
			if resident.recent_segments.has(segment(path[i - 1], path[i])):
				score -= .65
		if score > best_score:
			best_score = score
			best = path
	# Where the network forms a loop, use the other side on some trips.
	if not best.is_empty() and resident.random.randf() < .35:
		return routes.prefer_fresh_edges(best, resident.recent_segments, MAX_JOURNEY)
	return best


func record_motion(resident: Resident, before: Vector3, delta: float) -> void:
	var motion := resident.feet - before
	resident.movement = motion / delta
	var distance := motion.length()
	resident.distance_walked += distance
	if resident.destination >= 0:
		resident.travelled += distance
		if resident.retreating:
			resident.remaining += distance
		elif resident.next < resident.path.size() and resident.distance_after_waypoint.size() == resident.path.size():
			resident.remaining = resident.distance_after_waypoint[resident.next] \
				+ resident.feet.distance_to(routes.points[resident.path[resident.next]])
	if distance > .002:
		resident.previous_direction = motion.slide(Vector3.UP).normalized()
		var yaw := atan2(-resident.previous_direction.x, -resident.previous_direction.z)
		resident.yaw = rotate_toward(resident.yaw, yaw, delta * 4.0)


func arrive(resident: Resident) -> void:
	if resident.meetup_node >= 0 and resident.node == resident.meetup_node:
		resident.meetup_waiting = true
	resident.arrivals.append({"node": resident.destination,
		"distance": resident.travelled, "interrupted": resident.interrupted})
	if resident.arrivals.size() > 64:
		resident.arrivals.pop_front()
	remember_destination(resident)
	reset_journey(resident)
	resident.wait = resident.random.randf_range(2.5, 6.0)
	resident.speed = 0.0


func remember_destination(resident: Resident) -> void:
	resident.recent_destinations.append(resident.destination)
	if resident.recent_destinations.size() > 4:
		resident.recent_destinations.remove_at(0)


func reset_journey(resident: Resident) -> void:
	resident.destination = -1
	resident.path.clear()
	resident.distance_after_waypoint.clear()
	resident.next = 0
	resident.remaining = 0.0
	resident.travelled = 0.0
	resident.recovery_attempts = 0
	resident.interrupted = false


func begin_recovery(resident: Resident) -> void:
	resident.retreating = true
	resident.interrupted = true
	resident.recoveries += 1
	resident.recovery_attempts += 1
	resident.speed = 0.0
	resident.blocked_for = 0.0
	resident.yielding_for = 0.0


static func segment(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func advance(resident: Resident, target: Vector3, delta: float,
		space: PhysicsDirectSpaceState3D, stopping: bool) -> bool:
	var previous := resident.feet
	var start := routes.points[resident.node]
	var heading := (target - start).slide(Vector3.UP).normalized()
	if resident.retreating:
		heading = (target - previous).slide(Vector3.UP).normalized()
	var center := Geometry3D.get_closest_point_to_segment(previous, start, target) \
		if not resident.retreating else previous
	var gap := center.distance_to(target)
	if gap < .003 and previous.distance_squared_to(target) < .00003:
		return true

	var pace := resident.pace
	if stopping:
		pace = minf(pace, maxf(.20, sqrt(6.0 * previous.distance_to(target))))
	var right := heading.cross(Vector3.UP)
	var pass_offset := Vector3.ZERO
	for other in residents:
		if other == resident or not other.feet.is_finite():
			continue
		var separation := other.feet - previous
		if separation.length_squared() > 2.2 * 2.2:
			continue
		if separation.dot(heading) > -.18:
			pace = minf(pace, lerpf(.38, resident.pace, smoothstep(.62, 1.65, separation.length())))
		if absf(separation.dot(right)) < .85:
			pass_offset = right * .40
	var offset := (previous - center).slide(Vector3.UP)
	var lateral := offset.move_toward(pass_offset, delta * .85)
	var speed := move_toward(resident.speed, pace, delta * 3.0)
	if speed > .5 and gap > .22:
		var lookahead := center.move_toward(target, minf(gap, .55)) + lateral
		if not routes.clear(space, previous, lookahead):
			speed = move_toward(resident.speed, .32, delta * 3.0)
	var route_next := center.move_toward(target, speed * delta)
	var next := route_next + lateral
	if lateral.length_squared() > .0001:
		var y := routes.passing_surface_height(space, next)
		if is_finite(y):
			next.y = y
		else:
			next = previous.move_toward(route_next, speed * delta)
	for other in residents:
		if other != resident and next.distance_squared_to(other.feet) < .55 * .55 \
				and next.distance_squared_to(other.feet) < previous.distance_squared_to(other.feet):
			# Create passing room before attempting to make any forward progress.
			# This also lets a walker merge onto a busy sidewalk from a junction.
			var side_step := previous + lateral - offset
			var side_y := routes.passing_surface_height(space, side_step)
			if is_finite(side_y):
				side_step.y = side_y
				if side_step.distance_squared_to(other.feet) > previous.distance_squared_to(other.feet) \
						and routes.clear(space, previous, side_step) and not occupied(resident, side_step):
					resident.feet = side_step
					resident.speed = 0.0
					resident.yielding_for = 0.0
					return false
			resident.yielding_for += delta
			if resident.yielding_for > 3.0 and not resident.retreating and residents.find(resident) > residents.find(other):
				begin_recovery(resident)
			resident.speed = 0.0
			return false
	resident.yielding_for = 0.0
	if not routes.clear(space, previous, next):
		var static_blocked := true
		if not moving_bodies.is_empty():
			routes.query.exclude = moving_bodies
			static_blocked = not routes.clear(space, previous, next)
			routes.query.exclude = []
		resident.blocked_for = resident.blocked_for + delta if static_blocked else 0.0
		resident.speed = 0.0
		return false
	resident.feet = next
	resident.speed = speed
	resident.blocked_for = 0.0
	return route_next == target and (not stopping or next.distance_squared_to(target) < .22)


func occupied(resident: Resident, point: Vector3) -> bool:
	for other in residents:
		if other != resident and point.distance_squared_to(other.feet) < .55 * .55 \
				and point.distance_squared_to(other.feet) <= resident.feet.distance_squared_to(other.feet):
			return true
	return false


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
	var distance := eye.distance_squared_to(feet)
	var pose_interval := 0.0 if distance < 28.0 ** 2 else (1.0 / 30.0 if distance < 55.0 ** 2 else 1.0 / 15.0)
	resident.avatar.present(feet, movement, yaw, delta, pose_interval)
