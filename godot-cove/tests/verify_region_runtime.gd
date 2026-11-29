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
	check(river.region.gateway("road_west_swisha").has("arrival_xz"),
		"gateway has a constructed destination arrival", failures)
	# Exercise the same state used by a player actively driving the houseboat. This
	# catches regressions where containment stops the hull but the UI checks the
	# wrong travel mode or only a single point on the wide river boundary.
	game.driving = true
	game.campaign.captain = game.campaign.crew.my_id()
	game.vessel.center = Vector3(18800.0, 0.0, 10500.0)
	game.update_region_gateway()
	check(game.region_travel_dialog.visible, "upstream boat shows travel prompt before containment", failures)
	check(game.region_gateway_id == "river_upstream_swisha", "upstream boat selects Swisha gateway", failures)
	game.region_travel_dialog.hide()
	game.region_gateway_id = ""
	game.vessel.center = Vector3(20300.0, 0.0, 12600.0)
	game.update_region_gateway()
	check(game.region_travel_dialog.visible, "downstream boat shows travel prompt before containment", failures)
	check(game.region_gateway_id == "river_downstream_chalk_river_labs",
		"downstream boat selects Chalk River gateway", failures)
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
