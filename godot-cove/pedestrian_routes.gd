extends RefCounted

const Roads = preload("res://deep_river_roads.gd")
const Traffic = preload("res://deep_river_traffic_controls.gd")
const CELL := 12.0
const BLOCK_RECHECK := 8.0
const PARK_WALK_LAYER := 1 << 19
const SEAM_REACH := 3.0

class JourneyGraph extends AStar3D:
	var recent: Dictionary[Vector2i, bool] = {}

	func _compute_cost(from_id: int, to_id: int) -> float:
		var length := get_point_position(from_id).distance_to(get_point_position(to_id))
		if recent.has(Vector2i(mini(from_id, to_id), maxi(from_id, to_id))):
			return length * 2.4
		return length


var graph := JourneyGraph.new()
var points := PackedVector3Array()
var cells := {}
var visited := {}
var components := PackedInt32Array()
var districts: Array[PackedInt32Array] = []
var query := PhysicsShapeQueryParameters3D.new()
var crossing_count := 0
var crossing_links: Array[Vector2i] = []
var seam_links: Array[Vector2i] = []
var driveway_link := Vector2i(-1, -1)
var floor_ray := PhysicsRayQueryParameters3D.new()
var blocked_edges: Dictionary[Vector2i, float] = {}
var block_clock := 0.0


func build(edges: PackedVector3Array, waterfront: PackedVector3Array) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = .27
	shape.height = 1.38
	query.shape = shape
	query.collision_mask = 1
	floor_ray.collision_mask = Roads.ROAD_LAYER | PARK_WALK_LAYER
	for runs in [edges, waterfront]:
		for index in range(0, runs.size(), 2):
			link(vertex(runs[index]), vertex(runs[index + 1]))
	visited.clear()


func vertex(position: Vector3) -> int:
	var flat := Vector2(position.x, position.z)
	var key := Vector2i((flat * 12.0).round())
	if visited.has(key):
		return visited[key]
	var id := points.size()
	points.append(position)
	graph.add_point(id, position)
	visited[key] = id
	var cell := Vector2i((flat / CELL).floor())
	if not cells.has(cell):
		cells[cell] = PackedInt32Array()
	cells[cell].append(id)
	return id


func link(a: int, b: int) -> void:
	if a != b and not graph.are_points_connected(a, b):
		graph.connect_points(a, b)


func path_distance(path: PackedInt64Array) -> float:
	var distance := 0.0
	for i in range(1, path.size()):
		distance += points[path[i - 1]].distance_to(points[path[i]])
	return distance


func prefer_fresh_edges(path: PackedInt64Array, recent: Array[Vector2i], limit: float) -> PackedInt64Array:
	if path.size() < 2 or recent.is_empty():
		return path
	for edge in recent:
		graph.recent[edge] = true
	var alternate := graph.get_id_path(path[0], path[-1])
	graph.recent.clear()
	if alternate.size() >= 2 and path_distance(alternate) <= limit:
		return alternate
	return path


func near(position: Vector3, radius: float) -> PackedInt32Array:
	var center := Vector2(position.x, position.z)
	var padding := Vector2.ONE * radius
	var first := Vector2i(((center - padding) / CELL).floor())
	var last := Vector2i(((center + padding) / CELL).floor())
	var found := PackedInt32Array()
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			for id: int in cells.get(Vector2i(x, z), PackedInt32Array()):
				if points[id].distance_squared_to(position) <= radius * radius:
					found.append(id)
	return found


func connect_crossings(space: PhysicsDirectSpaceState3D, ground: Callable) -> void:
	# A marked crossing is usable only when there are paved approaches on both sides.
	for crossing in [Traffic.LAURIER_CROSSING, Traffic.DEEP_RIVER_CROSSING]:
		var center := Vector3(crossing.x, ground.call(crossing.x, crossing.y), crossing.y)
		var axis := Vector3(crossing.z, 0, crossing.w)
		var across := axis.cross(Vector3.UP)
		var ends := [-1, -1]
		var scores := [INF, INF]
		for id in near(center, 14.0):
			var offset := points[id] - center
			var lateral := offset.dot(across)
			var along := absf(offset.dot(axis))
			if absf(lateral) < 2.8 or along > .85:
				continue
			var side := int(lateral > 0.0)
			var score := absf(lateral) + along * 4.0
			if score < scores[side]:
				ends[side] = id
				scores[side] = score
		if ends[0] >= 0 and ends[1] >= 0:
			var a := points[ends[0]]
			var b := points[ends[1]]
			# Road paint ends around 3.35 m from the centre. Require the road
			# between the markings and walking surfaces all the way to both ends.
			if safe_grade(a, b, ground) and supported(space, a, b, center, across):
				if clear(space, a, b) and clear(space, b, a):
					link(ends[0], ends[1])
					crossing_links.append(Vector2i(ends[0], ends[1]))
					crossing_count += 1


func connect_seams(space: PhysicsDirectSpaceState3D) -> void:
	seal()
	for a in points.size():
		if graph.get_point_connections(a).size() != 1:
			continue
		var choices: Array[Vector2] = []
		for b in near(points[a], SEAM_REACH):
			if components[a] != components[b]:
				choices.append(Vector2(points[a].distance_squared_to(points[b]), b))
		choices.sort_custom(func(left: Vector2, right: Vector2) -> bool: return left.x < right.x)
		for choice in choices:
			var b := int(choice.y)
			if graph.get_point_connections(a).size() > 1:
				break
			if absf(points[a].y - points[b].y) <= .25 and supported(space, points[a], points[b]) \
					and clear(space, points[a], points[b]) and clear(space, points[b], points[a]):
				link(a, b)
				seam_links.append(Vector2i(a, b))

	# Champlain's east walk is interrupted by the authored Town Hall driveway.
	# Link its two ramp ends only if the parking apron actually supports the
	# whole walking line. The adjacent street mesh is never a valid sample.
	var ends := Vector2i(-1, -1)
	var scores := Vector2(INF, INF)
	var throat := Vector2(17985.85, 13329.25)
	for a in points.size():
		if graph.get_point_connections(a).size() != 1:
			continue
		var offset := Vector2(points[a].x, points[a].z) - throat
		if absf(offset.x) > 3.0 or absf(offset.y) > 6.4:
			continue
		var side := int(offset.y > 0.0)
		if offset.length_squared() < scores[side]:
			scores[side] = offset.length_squared()
			ends[side] = a
	if ends.x >= 0 and ends.y >= 0 and components[ends.x] != components[ends.y]:
		var a := points[ends.x]
		var b := points[ends.y]
		if supported(space, a, b, Vector3.INF, Vector3.ZERO, true) and clear(space, a, b) and clear(space, b, a):
			link(ends.x, ends.y)
			seam_links.append(ends)
			driveway_link = ends


func passing_surface_height(space: PhysicsDirectSpaceState3D, point: Vector3) -> float:
	var driveway := false
	if driveway_link.x >= 0:
		var center := Geometry3D.get_closest_point_to_segment(point, points[driveway_link.x], points[driveway_link.y])
		driveway = center.distance_squared_to(point) < .65 * .65
	return surface_height(space, point, false, driveway)


func surface_height(space: PhysicsDirectSpaceState3D, point: Vector3, allow_road := false, driveway := false) -> float:
	floor_ray.from = point + Vector3.UP * .42
	floor_ray.to = point - Vector3.UP * .30
	var hit := space.intersect_ray(floor_ray)
	if hit.is_empty():
		return INF
	var label := str(hit.collider.get_parent().name)
	if label.begins_with("Sidewalk") or label.begins_with("ChamplainSidewalk") \
			or label == "GazeboRiverWalk" or (allow_road and label.begins_with("Asphalt")) \
			or (driveway and label == "ParkingAsphalt"):
		return hit.position.y
	return INF


func supported(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3,
		crossing := Vector3.INF, across := Vector3.ZERO, driveway := false) -> bool:
	var count := maxi(1, ceili(a.distance_to(b) / .26))
	var previous := a.y
	for i in range(count + 1):
		var point := a.lerp(b, float(i) / count)
		var road := crossing.is_finite() and absf((point - crossing).dot(across)) < 3.45
		var height := surface_height(space, point, road, driveway)
		if not is_finite(height) or absf(previous - height) > .20:
			return false
		previous = height
	return true


func seal() -> void:
	districts.clear()
	components.resize(points.size())
	components.fill(-1)
	for point in points.size():
		if components[point] >= 0:
			continue
		var group := PackedInt32Array([point])
		components[point] = districts.size()
		var cursor := 0
		while cursor < group.size():
			for next in graph.get_point_connections(group[cursor]):
				if components[next] < 0:
					components[next] = districts.size()
					group.append(next)
			cursor += 1
		districts.append(group)


func home_link(entry: Dictionary, space: PhysicsDirectSpaceState3D, ground: Callable) -> int:
	var foot: Vector3 = entry.foot
	var outward: Vector3 = entry.out
	var candidates: Array[Vector2] = []
	for id in near(foot, 31.0):
		if districts[components[id]].size() < 28:
			continue
		var difference := points[id] - foot
		if (difference * Vector3(1, 0, 1)).normalized().dot(outward) < .48:
			continue
		candidates.append(Vector2(difference.length_squared(), id))
	if candidates.is_empty() or not clear(space, entry.door, entry.door) or not clear(space, entry.door, foot):
		return -1
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var tried := PackedVector3Array()
	for candidate in candidates:
		var id := int(candidate.y)
		var to := points[id]
		var duplicate := false
		for previous in tried:
			if to.distance_squared_to(previous) < 1.7 * 1.7:
				duplicate = true
				break
		if duplicate:
			continue
		tried.append(to)
		if tried.size() > 14:
			break
		# A front walk can cross its own lawn. Skip connections through traffic lanes.
		if safe_grade(foot, to, ground) and clear_of_road(space, foot, to) and clear(space, foot, to):
			return id
	return -1


func clear_of_road(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Roads.ROAD_LAYER
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for i in range(1, steps):
		var sample := from.lerp(to, float(i) / steps)
		ray.from = sample + Vector3.UP * 1.5
		ray.to = sample - Vector3.UP * 1.5
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			var surface: Node = hit.collider.get_parent()
			if str(surface.name).begins_with("Asphalt"):
				return false
	return true


func safe_grade(from: Vector3, to: Vector3, ground: Callable) -> bool:
	var run := Vector2(from.x, from.z).distance_to(Vector2(to.x, to.z))
	var steps := maxi(1, ceili(run / .9))
	var previous := from.y
	for i in range(1, steps + 1):
		var position := from.lerp(to, float(i) / steps)
		var height: float = to.y if i == steps else ground.call(position.x, position.z)
		if absf(height - previous) > .48:
			return false
		previous = height
	return true


func clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, height := .88) -> bool:
	query.transform.origin = from + Vector3.UP * height
	query.motion = to - from
	var travel := space.cast_motion(query)
	query.transform.origin = to + Vector3.UP * height
	query.motion = Vector3.ZERO
	return travel[0] >= 1.0 and space.intersect_shape(query, 1).is_empty()


func block_link(a: int, b: int) -> void:
	if graph.are_points_connected(a, b):
		graph.disconnect_points(a, b)
		blocked_edges[Vector2i(mini(a, b), maxi(a, b))] = block_clock + BLOCK_RECHECK


func recheck_blocked_links(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	block_clock += delta
	# Probe at most one due link per physics tick.
	var due := Vector2i(-1, -1)
	for edge in blocked_edges:
		if block_clock >= blocked_edges[edge]:
			due = edge
			break
	if due.x < 0:
		return
	var a := points[due.x]
	var b := points[due.y]
	if clear(space, a, b) and clear(space, b, a):
		graph.connect_points(due.x, due.y)
		blocked_edges.erase(due)
	else:
		blocked_edges[due] = block_clock + BLOCK_RECHECK
