extends SceneTree

const Data = preload("res://game_campaign_data.gd")


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var failures: Array[String] = []
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	while game.eye == null or game.river == null or game.campaign == null:
		await process_frame
	for frame in 3:
		await physics_frame
	var river = game.river
	check(not river.region.full_world, "regional mode is default", failures)
	check(get_nodes_in_group("ottawa_terrain").size() == 136, "only 133 region tiles plus 3 compatibility tiles", failures)
	check(game.campaign.landings.sites.size() == Data.SITES.size(), "all existing landing indices preserved", failures)
	for group_name in ["regional_crown", "regional_trunk"]:
		for node: GeometryInstance3D in get_nodes_in_group(group_name):
			var bounds := node.global_transform * node.get_aabb()
			var footprint := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
			check(river.region.owns_playable(footprint), "%s outside playable ownership" % group_name, failures)
	for index in [3, 4]:
		var landing: Dictionary = game.campaign.landings.sites[index]
		var query := PhysicsRayQueryParameters3D.create(landing.plot + Vector3.UP * 500.0,
			landing.plot + Vector3.DOWN * 500.0)
		var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty(), "%s has collision support" % Data.dock_name(index), failures)
	check(river.region.gateway("road_west_swisha").status == "unavailable_destination",
		"unbuilt gateway cannot strand players", failures)
	if failures.is_empty():
		print("REGION_RUNTIME_VERIFY PASS terrain=136 landings=5")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append("REGION_RUNTIME_VERIFY FAIL: " + label)
