class_name WorldRegion
extends RefCounted

## Runtime ownership policy for one independently constructed world region.
## Coordinates remain in the unchanged source-world metre grid.

const FULL_WORLD_ARGUMENT := "--full-world"

var id: String
var playable_bounds: Rect2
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


## Stable future hand-off shape. This task deliberately does not load a destination.
## The host will author this bundle, destination readiness will be acknowledged, and
## only then will the source region release the transferred entity group.
static func transfer_bundle(region_from: String, region_to: String, gateway_id: String,
		player_ids: Array, vehicle_state: Dictionary, persistent_revision: int) -> Dictionary:
	return {
		"schema_version": 1,
		"source_region": region_from,
		"destination_region": region_to,
		"gateway_id": gateway_id,
		"player_ids": player_ids.duplicate(),
		"vehicle_state": vehicle_state.duplicate(true),
		"persistent_revision": persistent_revision,
	}
