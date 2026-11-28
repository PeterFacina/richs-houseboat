extends SceneTree

const WorldRegion = preload("res://world_region.gd")
const MANIFEST := "res://deep_river/regions/deep_river.json"


func _init() -> void:
	var failures: Array[String] = []
	var region: WorldRegion = WorldRegion.load_manifest(MANIFEST)
	check(region.id == "deep_river", "manifest id", failures)
	check(region.playable_bounds == Rect2(14500, 10000, 6000, 5800), "playable boundary", failures)
	check(region.owns_point(Vector2(18053, 12729)), "marina retained", failures)
	check(region.owns_point(Vector2(18812, 13122)), "Birch Point retained", failures)
	check(region.owns_point(Vector2(2474, 3796)), "Swisha compatibility landing retained", failures)
	check(region.owns_point(Vector2(27540, 18706)), "Chalk River compatibility landing retained", failures)
	check(not region.owns_point(Vector2(12000, 7000)), "unowned source world excluded", failures)
	check(region.owns_playable(Rect2(14500, 10000, 100, 100)), "crossing playable tile retained", failures)
	check(not region.owns_playable(Rect2(2300, 3550, 350, 420)), "remote forest excluded", failures)
	check(region.gateways.size() == 4, "four future gateways reserved", failures)
	check(region.gateway("river_upstream_swisha").destination_region == "swisha", "gateway lookup", failures)
	var bundle := WorldRegion.transfer_bundle("deep_river", "swisha", "river_upstream_swisha",
		[1, 7], {"kind": "houseboat", "passengers": [1, 7]}, 42)
	check(bundle.schema_version == 1 and bundle.persistent_revision == 42, "transfer bundle version", failures)
	check(bundle.player_ids == [1, 7], "transfer party preserved", failures)
	if failures.is_empty():
		print("WORLD_REGION_VERIFY PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append("WORLD_REGION_VERIFY FAIL: " + label)
