class_name WorldRegion
extends RefCounted

## Runtime ownership policy for one independently constructed world region.
## Coordinates remain in the unchanged source-world metre grid.

const FULL_WORLD_ARGUMENT := "--full-world"

var id: String
var playable_bounds: Rect2
var playable_polygon := PackedVector2Array()
var construction_bounds: Array[Rect2] = []
var compatibility_bounds: Array[Rect2] = []
var gateways: Array[Dictionary] = []
var full_world := false


static func load_manifest(path: String) -> WorldRegion:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Invalid world region manifest: %s" % path)
	var region := WorldRegion.new()
	region.id = str(parsed.region_id)
	region.playable_bounds = _rect(parsed.playable_boundary)
	for point: Array in parsed.playable_boundary.get("polygon_xz", []):
		region.playable_polygon.append(Vector2(float(point[0]), float(point[1])))
	region.construction_bounds.append(region.playable_bounds)
	for entry: Dictionary in parsed.get("compatibility_landing_islands", []):
		var bounds := _rect(entry)
		region.compatibility_bounds.append(bounds)
		region.construction_bounds.append(bounds)
	region.gateways.assign(parsed.get("gateways", []))
	region.full_world = OS.get_cmdline_user_args().has(FULL_WORLD_ARGUMENT)
	return region


static func _rect(entry: Dictionary) -> Rect2:
	var minimum: Array = entry.minimum_xz
	var maximum: Array = entry.maximum_xz
	var start := Vector2(float(minimum[0]), float(minimum[1]))
	return Rect2(start, Vector2(float(maximum[0]), float(maximum[1])) - start)


func owns_construction(bounds: Rect2) -> bool:
	if full_world:
		return true
	return construction_bounds.any(func(owned: Rect2) -> bool: return owned.intersects(bounds, true))


func owns_playable(bounds: Rect2) -> bool:
	return full_world or playable_bounds.intersects(bounds, true)


func contains_playable_point(point: Vector2) -> bool:
	if full_world:
		return true
	if compatibility_bounds.any(func(bounds: Rect2) -> bool: return bounds.has_point(point)):
		return true
	if playable_polygon.size() >= 3:
		return Geometry2D.is_point_in_polygon(point, playable_polygon)
	return playable_bounds.has_point(point)


func permits_motion(from: Vector2, to: Vector2) -> bool:
	if full_world or contains_playable_point(to):
		return true
	# Permit recovery from legacy saves outside the region, but never movement farther away.
	if not contains_playable_point(from):
		return to.distance_squared_to(playable_bounds.get_center()) < from.distance_squared_to(playable_bounds.get_center())
	return false


func gateway_near(point: Vector2, mode: String) -> Dictionary:
	if full_world:
		return {}
	for entry: Dictionary in gateways:
		if str(entry.get("mode", "")) != mode:
			continue
		var radius := float(entry.get("trigger_radius", 60.0))
		if entry.has("trigger_line_xz"):
			var raw_line: Array = entry.trigger_line_xz
			for index in range(raw_line.size() - 1):
				var start := Vector2(float(raw_line[index][0]), float(raw_line[index][1]))
				var finish := Vector2(float(raw_line[index + 1][0]), float(raw_line[index + 1][1]))
				if Geometry2D.get_closest_point_to_segment(point, start, finish).distance_squared_to(point) \
						<= radius * radius:
					return entry
		if entry.has("trigger_segment_xz"):
			var raw_segment: Array = entry.trigger_segment_xz
			if raw_segment.size() >= 2:
				var start := Vector2(float(raw_segment[0][0]), float(raw_segment[0][1]))
				var finish := Vector2(float(raw_segment[1][0]), float(raw_segment[1][1]))
				if Geometry2D.get_closest_point_to_segment(point, start, finish).distance_squared_to(point) \
						<= radius * radius:
					return entry
		if not entry.has("position_xz"):
			continue
		var raw: Array = entry.position_xz
		var position := Vector2(float(raw[0]), float(raw[1]))
		if point.distance_squared_to(position) <= radius * radius:
			return entry
	return {}


func owns_point(point: Vector2) -> bool:
	if full_world:
		return true
	return construction_bounds.any(func(owned: Rect2) -> bool: return owned.has_point(point))


func owns_detail(area: Rect2) -> bool:
	return full_world or playable_bounds.intersects(area, true)


func gateway(id_to_find: String) -> Dictionary:
	for entry: Dictionary in gateways:
		if str(entry.id) == id_to_find:
			return entry
	return {}


## Stable regional hand-off shape authored by the multiplayer authority.
static func transfer_bundle(region_from: String, region_to: String, gateway_id: String,
		player_ids: Array, vehicle_state: Dictionary, persistent_revision: int) -> Dictionary:
	return {
		"schema_version": 2,
		"source_region": region_from,
		"destination_region": region_to,
		"gateway_id": gateway_id,
		"player_ids": player_ids.duplicate(),
		"vehicle_state": vehicle_state.duplicate(true),
		"persistent_revision": persistent_revision,
	}
