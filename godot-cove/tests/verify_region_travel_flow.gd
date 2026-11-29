extends SceneTree


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await ready_game(game)
	var gateway: Dictionary = game.river.region.gateway("road_west_swisha")
	var point: Array = gateway.position_xz
	game.player.global_position = Vector3(float(point[0]), game.river.ground_height(float(point[0]),
		float(point[1])) + .12, float(point[1]))
	game.player.reset_physics_interpolation()
	game.authorize_region_travel(game.campaign.crew.my_id(), gateway)
	var deadline := Time.get_ticks_msec() + 120000
	while (current_scene == null or current_scene.river == null or
			current_scene.river.region.id != "swisha") and Time.get_ticks_msec() < deadline:
		await process_frame
	if current_scene == null or current_scene.river == null:
		push_error("REGION_TRAVEL_FLOW FAIL: destination scene did not load")
		quit(1)
		return
	var arrived = current_scene
	await ready_game(arrived)
	var failures: Array[String] = []
	check(arrived.river.region.id == "swisha", "Swisha region active", failures)
	check(arrived.river.region.contains_playable_point(Vector2(arrived.player.global_position.x,
		arrived.player.global_position.z)), "player arrived inside destination", failures)
	var swisha_landing: Dictionary = arrived.campaign.landings.sites[3]
	check(arrived.player.global_position.distance_to(swisha_landing.stand) < 2.0,
		"road arrival uses the Swisha landing staging point", failures)
	check(str(arrived.campaign.ledger.state.get("region_id", "")) == "swisha",
		"destination persisted in save state", failures)
	check(arrived.river.region.gateway("road_east_deep_river").destination_region == "deep_river",
		"return route is available", failures)
	var return_gateway: Dictionary = arrived.river.region.gateway("road_east_deep_river")
	var return_point: Array = return_gateway.position_xz
	arrived.player.global_position = Vector3(float(return_point[0]), arrived.river.ground_height(
		float(return_point[0]), float(return_point[1])) + .12, float(return_point[1]))
	arrived.player.reset_physics_interpolation()
	arrived.authorize_region_travel(arrived.campaign.crew.my_id(), return_gateway)
	var return_deadline := Time.get_ticks_msec() + 120000
	while (current_scene == null or current_scene.river == null or
			current_scene.river.region.id != "deep_river") and Time.get_ticks_msec() < return_deadline:
		await process_frame
	check(current_scene != null and current_scene.river != null and
		current_scene.river.region.id == "deep_river", "return transfer reaches Deep River", failures)
	if failures.is_empty():
		print("REGION_TRAVEL_FLOW PASS deep_river_to_swisha_to_deep_river save=preserved")
		quit(0)
	else:
		for failure in failures:
			push_error("REGION_TRAVEL_FLOW FAIL: " + failure)
		quit(1)


func ready_game(game: Node) -> void:
	while game.eye == null or game.river == null or game.campaign == null or game.marina_cars == null:
		await process_frame
	for frame in 3:
		await physics_frame


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(label)
