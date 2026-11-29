extends SceneTree

const RegionalTravel = preload("res://regional_travel_state.gd")


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var requested := "swisha"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--region="):
			requested = argument.trim_prefix("--region=")
	RegionalTravel.select(requested)
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	while game.eye == null or game.river == null or game.campaign == null or game.marina_cars == null:
		await process_frame
	for frame in 3:
		await physics_frame
	var failures: Array[String] = []
	check(game.river.region.id == requested, "requested region constructed", failures)
	check(game.river.region.gateways.size() >= 2, "road and river return gateways", failures)
	var landing := 3 if requested == "swisha" else 4
	var site: Dictionary = game.campaign.landings.sites[landing]
	check(game.river.region.contains_playable_point(Vector2(site.plot.x, site.plot.z)),
		"destination landing inside playable boundary", failures)
	var query := PhysicsRayQueryParameters3D.create(site.plot + Vector3.UP * 500.0,
		site.plot + Vector3.DOWN * 500.0)
	check(not game.get_world_3d().direct_space_state.intersect_ray(query).is_empty(),
		"destination has terrain collision", failures)
	if requested == "swisha":
		check(game.river.find_child("Swisha*", true, false) != null or
			game.river.swisha_patch.area.has_point(Vector2(site.plot.x, site.plot.z)),
			"Swisha detailed terrain loaded", failures)
	else:
		check(game.find_child("ChalkRiverLookout", true, false) != null,
			"Chalk River lookout retained", failures)
	game.apply_region_arrival({
		"arrival_xz":[site.plot.x, site.plot.z],
		"destination_landing":landing,
		"mode":"river",
		"vehicle_state":{"kind":"boat", "speed":8.0},
		"destination_region":requested,
	})
	check(game.vessel.center.distance_to(site.berth) < .5,
		"boat arrival is berthed at the authored destination dock", failures)
	check(not game.region_gateway_id.is_empty(),
		"return prompt remains suppressed until the arriving boat leaves the dock", failures)
	if failures.is_empty():
		print("REGION_DESTINATION_VERIFY PASS region=", requested)
		quit(0)
	else:
		for failure in failures:
			push_error("REGION_DESTINATION_VERIFY FAIL: " + failure)
		quit(1)


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(label)
