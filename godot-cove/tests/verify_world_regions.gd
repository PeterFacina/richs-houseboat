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
	check(region.gateways.size() == 4, "four playable gateways loaded", failures)
	check(region.gateway("river_upstream_swisha").destination_region == "swisha", "gateway lookup", failures)
	check(region.playable_polygon.size() == 14, "screenshot boundary polygon loaded", failures)
	check(region.contains_playable_point(Vector2(18104, 12665)), "marina playable", failures)
	check(region.contains_playable_point(Vector2(18622, 13194)), "Lamure Beach playable", failures)
	check(not region.contains_playable_point(Vector2(14000, 12000)), "west unconstructed area contained", failures)
	check(not region.permits_motion(Vector2(14960, 12030), Vector2(14000, 12000)), "outbound walking blocked", failures)
	check(region.permits_motion(Vector2(14000, 12000), Vector2(14500, 12200)), "legacy save recovery inward", failures)
	for gateway_id in ["road_west_swisha", "road_east_chalk_river_labs", "river_upstream_swisha", "river_downstream_chalk_river_labs"]:
		var gateway := region.gateway(gateway_id)
		check(gateway.has("position_xz") and float(gateway.trigger_radius) >= 72.0,
			"%s has confirmed trigger" % gateway_id, failures)
	check(region.gateway_near(Vector2(14962.357, 12021.003), "road").id == "road_west_swisha",
		"Highway 17 northwest gateway", failures)
	check(region.gateway_near(Vector2(20500, 13206), "river").id == "river_downstream_chalk_river_labs",
		"downstream channel gateway", failures)
	var bundle := WorldRegion.transfer_bundle("deep_river", "swisha", "river_upstream_swisha",
		[1, 7], {"kind": "houseboat", "passengers": [1, 7]}, 42)
	check(bundle.schema_version == 2 and bundle.persistent_revision == 42, "transfer bundle version", failures)
	check(bundle.player_ids == [1, 7], "transfer party preserved", failures)
	for manifest in ["swisha", "chalk_river_labs"]:
		var destination := WorldRegion.load_manifest("res://deep_river/regions/%s.json" % manifest)
		check(destination.id == manifest, "%s destination manifest" % manifest, failures)
		check(destination.gateways.size() >= 2, "%s return gateways" % manifest, failures)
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
