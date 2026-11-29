extends SceneTree

const WorldRegion = preload("res://world_region.gd")
const MANIFEST := "res://deep_river/regions/deep_river.json"


func _init() -> void:
	var failures: Array[String] = []
	var region: WorldRegion = WorldRegion.load_manifest(MANIFEST)
	check_crossing(region, Vector2(14990, 12040), Vector2(-1, 0), 7.0, "walking speed", failures)
	check_crossing(region, Vector2(14990, 12040), Vector2(-1, 0), 2.05, "swimming speed", failures)
	check_crossing(region, Vector2(18410, 15750), Vector2(0.54, 0.84), 30.0, "maximum vehicle speed", failures)
	check_crossing(region, Vector2(20440, 13206), Vector2(1, 0), 10.0, "representative boating speed", failures)
	for gateway: Dictionary in region.gateways:
		var radius := float(gateway.trigger_radius)
		var required := 30.0 * 2.0 if gateway.mode == "road" else 10.0 * 2.0
		check(radius >= required, "%s trigger provides turn-around distance" % gateway.id, failures)
	var northwest := region.gateway("road_west_swisha")
	check(northwest.destination_region == "swisha" and northwest.has("arrival_xz"),
		"Swisha destination is transferable", failures)
	for sample: Vector2 in [Vector2(15300, 10800), Vector2(17000, 10080), Vector2(18800, 10300)]:
		check(str(region.gateway_near(sample, "road").get("destination_region", "")) == "swisha",
			"north road/foot boundary routes to Swisha at %s" % sample, failures)
	for sample: Vector2 in [Vector2(20400, 12100), Vector2(20100, 14100), Vector2(19000, 15500)]:
		check(str(region.gateway_near(sample, "road").get("destination_region", "")) == "chalk_river_labs",
			"south/east road/foot boundary routes to Chalk River at %s" % sample, failures)
	check(region.gateway_near(Vector2(14550, 12500), "road").is_empty(),
		"west forest edge remains containment-only", failures)
	var upstream := region.gateway("river_upstream_swisha")
	check(region.contains_playable_point(Vector2(upstream.position_xz[0], upstream.position_xz[1])),
		"upstream river prompt is reachable before containment", failures)
	for sample: Vector2 in [Vector2(15300, 10800), Vector2(16600, 10200), Vector2(17700, 10200),
			Vector2(18800, 10500), Vector2(19500, 10700)]:
		check(str(region.gateway_near(sample, "river").get("id", "")) == "river_upstream_swisha",
			"upstream corridor covers navigable boundary sample %s" % sample, failures)
	var downstream := region.gateway("river_downstream_chalk_river_labs")
	check(region.contains_playable_point(Vector2(downstream.position_xz[0], downstream.position_xz[1])),
		"downstream river prompt is reachable before containment", failures)
	for sample: Vector2 in [Vector2(19950, 11000), Vector2(20150, 11800), Vector2(20300, 12600),
			Vector2(20300, 13100), Vector2(19900, 14600), Vector2(18800, 15600)]:
		check(str(region.gateway_near(sample, "river").get("id", "")) == "river_downstream_chalk_river_labs",
			"downstream corridor covers navigable boundary sample %s" % sample, failures)
	region.full_world = true
	check(region.permits_motion(Vector2(14990, 12040), Vector2(1000, 1000)), "full-world motion bypass", failures)
	check(region.gateway_near(Vector2(14962, 12021), "road").is_empty(), "full-world prompt bypass", failures)
	if failures.is_empty():
		print("REGION_CONTAINMENT_VERIFY PASS walk=7 swim=2.05 car=30 boat=10")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func check_crossing(region: WorldRegion, start: Vector2, direction: Vector2, speed: float,
		label: String, failures: Array[String]) -> void:
	var position := start
	for frame in 240:
		var candidate := position + direction.normalized() * speed / 60.0
		if region.permits_motion(position, candidate):
			position = candidate
	check(region.contains_playable_point(position), "%s contained" % label, failures)


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append("REGION_CONTAINMENT_VERIFY FAIL: " + label)
