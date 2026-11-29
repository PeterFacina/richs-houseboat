extends SceneTree

const Residents = preload("res://town_residents.gd")
const Avatar = preload("res://pedestrians/pedestrian_avatar.gd")
const Crew = preload("res://multiplayer_session.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	print("CHECK ", label, ": ", condition)
	failures += int(not condition)


func run() -> void:
	if not "houseboat-144" in OS.get_user_data_dir().to_lower():
		push_error("Run with an isolated APPDATA directory containing houseboat-144.")
		quit(2)
		return
	var game: Node3D = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	game.set_physics_process(false)
	game.set_process(false)
	var residents: Residents = game.town_residents
	var camera: Camera3D = game.eye
	camera.global_position = Vector3(10000, 500, 10000)
	var peers: Array[Dictionary] = []
	residents.tick(1.0 / 60.0, camera, peers, true, PackedVector3Array())
	check(residents.initialized and residents.routes.points.size() > 100, "World pedestrian graph")
	check(residents.residents.size() == 20 and Avatar.MODELS.size() == 20, "Twenty distinct models and resident slots")

	var sizes: Array[int] = []
	for district in residents.routes.districts:
		sizes.append(district.size())
	sizes.sort()
	sizes.reverse()
	print("GRAPH nodes=", residents.routes.points.size(), " components=", sizes,
		" seams=", residents.routes.seam_links.size(), " crossings=", residents.routes.crossing_count)
	check(residents.routes.seam_links.size() > 0 and sizes[0] >= 649, "Finished waterfront paths join across their paved seam")
	var last_direction := PackedVector3Array()
	var last_velocity := PackedFloat32Array()
	var last_goal := PackedInt32Array()
	var last_waypoint := PackedInt32Array()
	var reversals := PackedInt32Array()
	var waypoint_updates := PackedInt32Array()
	var needless_stops := PackedInt32Array()
	var broken_commitments := PackedInt32Array()
	var count := Residents.NAMES.size()
	last_direction.resize(count)
	last_velocity.resize(count)
	last_goal.resize(count)
	last_waypoint.resize(count)
	reversals.resize(count)
	waypoint_updates.resize(count)
	needless_stops.resize(count)
	broken_commitments.resize(count)
	last_goal.fill(-1)
	last_waypoint.fill(-1)
	for i in residents.residents.size():
		var walker := residents.residents[i]
		var landmark: Vector2 = Residents.LANDMARKS[i]
		if walker.node < 0:
			check(false, Residents.NAMES[i] + " has no safe spawn in a connected district")
			continue
		var offset := Vector2(walker.feet.x, walker.feet.z) - landmark
		var stops: PackedInt32Array = residents.destinations[residents.routes.components[walker.node]]
		print("START ", Residents.NAMES[i], " ", walker.feet, " stops ", stops.size())
		check(walker.feet.is_finite() and offset.length() < 35.0 and stops.size() >= 2,
			Residents.NAMES[i] + " starts at a landmark with reachable stops")
	var started := Time.get_ticks_usec()
	for frame in 72000:
		residents.tick(1.0 / 60.0, camera, peers, true, PackedVector3Array())
		for i in residents.residents.size():
			if residents.frame != i % Residents.UPDATE_GROUPS:
				continue
			var walker := residents.residents[i]
			var direction := walker.movement.slide(Vector3.UP).normalized()
			if walker.destination >= 0 and walker.destination == last_goal[i]:
				if walker.node != last_waypoint[i]:
					waypoint_updates[i] += 1
					if walker.movement.length_squared() < .0001 and not walker.interrupted and walker.speed > .3:
						needless_stops[i] += 1
				if walker.movement.length_squared() > .30 and last_velocity[i] > .30 \
						and last_direction[i].dot(direction) < -.90 and not walker.interrupted:
					reversals[i] += 1
			elif walker.destination >= 0 and last_goal[i] >= 0:
				broken_commitments[i] += 1
			last_direction[i] = direction
			last_velocity[i] = walker.movement.length_squared()
			last_goal[i] = walker.destination
			last_waypoint[i] = walker.node
	print("Mean simulation tick us ", float(Time.get_ticks_usec() - started) / 72000)
	var long_journeys := 0
	for i in residents.residents.size():
		var walker := residents.residents[i]
		var longest := 0.0
		var total := 0.0
		var visits := []
		for arrival in walker.arrivals:
			total += arrival.distance
			if not arrival.interrupted:
				longest = maxf(longest, arrival.distance)
			visits.append(residents.named_stops.get(arrival.node, "node %s" % arrival.node))
		var average := total / maxf(1.0, walker.arrivals.size())
		print("JOURNEYS ", Residents.NAMES[i], " total=", snappedf(walker.distance_walked, .1),
			" longest_uninterrupted=", snappedf(longest, .1), " average=", snappedf(average, .1),
			" destinations=", visits, " plans=", walker.planned_count, " turnarounds=", reversals[i],
			" recoveries=", walker.recoveries, " failed_paths=", walker.failed_plans,
			" abandoned=", walker.abandoned, " waypoints=", waypoint_updates[i], " stops=", needless_stops[i],
			" interrupted_goals=", broken_commitments[i], " at=", walker.feet, " remaining=", walker.remaining)
		check(walker.arrivals.size() >= 2 and walker.recent_destinations.size() >= 2 and average >= 30.0
			and waypoint_updates[i] > 30, Residents.NAMES[i] + " completes several distinct journeys outside rendering range")
		var culled := walker.avatar == null or not walker.avatar.visible
		check(reversals[i] == 0 and needless_stops[i] == 0 and broken_commitments[i] == 0 and culled,
			Residents.NAMES[i] + " holds the goal and walks through intermediate waypoints")
		long_journeys += int(longest >= 100.0)
	check(long_journeys >= 14, "Most residents complete an uninterrupted journey over 100 m")

	for i in residents.residents.size():
		verify_avatar(i)

	var presentation := Residents.new()
	game.add_child(presentation)
	presentation.setup(PackedVector3Array(), PackedVector3Array(), game.river.ground_height)
	var packet := residents.snapshot()
	camera.global_position = packet[0] + Vector3.UP * 1.6
	presentation.tick(.10, camera, peers, false, packet)
	check(not presentation.initialized and presentation.residents[0].avatar != null
		and presentation.residents[0].avatar.global_position.distance_to(packet[0]) < .1,
		"Guest uses authoritative positions")
	check(game.campaign.ship_packet().pedestrians == packet and game.campaign.initial_ship_packet().pedestrians == packet,
		"Ship updates and initial packet include residents")
	await verify_network(game, residents)
	await verify_obstacle(game, residents)
	await verify_journey_recovery(game)
	verify_head_on(game, residents)
	check(is_instance_valid(game.campaign.rich) and is_instance_valid(game.shannon_job), "Story characters still initialize")
	game.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


func verify_avatar(index: int) -> void:
	var avatar := Avatar.new()
	root.add_child(avatar)
	avatar.setup(index)
	var rig := avatar.skeleton
	var name: String = Residents.NAMES[index]
	check(rig.get_bone_count() == 53, name + " imported skeleton")
	var meshes := avatar.model.find_children("*", "MeshInstance3D", true, false)
	var textured := 0
	var transparent := 0
	var eyes_masked := false
	for mesh: MeshInstance3D in meshes:
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			if material and material.albedo_texture:
				textured += 1
				transparent += int(material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
				if str(mesh.name).ends_with("high-poly"):
					eyes_masked = material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	check(textured >= 9 and transparent >= 2, name + " skin and cutout materials")
	check(eyes_masked, name + " eye material preserves the cornea cutout")
	var arm := rig.find_bone("upperarm_l")
	var calf := rig.find_bone("calf_l")
	var idle := rig.get_bone_pose_rotation(arm)
	var idle_calf := rig.get_bone_pose_rotation(calf)
	avatar.present(Vector3.ZERO, Vector3.ZERO, 0, 1.0 / 60.0)
	var foot_error := 0.0
	for frame in 120:
		avatar.present(Vector3.FORWARD * (frame / 60.0), Vector3.FORWARD, 0, 1.0 / 60.0)
		var lowest := INF
		for point in avatar.sole_points.size():
			var sole := rig.get_bone_global_pose(avatar.sole_bones[point]) * avatar.sole_points[point]
			lowest = minf(lowest, (avatar.skeleton_to_model * sole).y)
		foot_error = maxf(foot_error, absf(lowest))
	check(avatar.sole_points.size() == 4 and foot_error < .035, name + " sole contact over a full stride")
	check(avatar.gait_weight > .99 and rig.get_bone_pose_rotation(arm).angle_to(idle) > .02
		and rig.get_bone_pose_rotation(calf).angle_to(idle_calf) > .04, name + " animates arms and knees")
	for frame in 25:
		avatar.present(Vector3.FORWARD, Vector3.ZERO, PI * .5, 1.0 / 60.0)
	check(absf(angle_difference(avatar.rotation.y, -PI * .5)) < .05, name + " turns smoothly")
	for frame in 30:
		avatar.present(Vector3.FORWARD, Vector3.ZERO, PI * .5, 1.0 / 60.0)
	check(avatar.gait_weight == 0.0, name + " settles into idle")
	avatar.queue_free()


func verify_obstacle(game: Node3D, residents: Residents) -> void:
	var walker := residents.residents[0]
	var routes := residents.routes
	var space := game.get_world_3d().direct_space_state
	var edge := Vector2i(-1, -1)
	for from: int in routes.districts[routes.components[walker.node]]:
		for to: int in routes.graph.get_point_connections(from):
			var a := routes.points[from]
			var b := routes.points[to]
			if a.distance_to(b) > .65 and routes.clear(space, a, b):
				edge = Vector2i(from, to)
				break
		if edge.x >= 0:
			break
	check(edge.x >= 0, "Downtown graph has a clear test link")
	if edge.x < 0:
		return
	var blocker := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.19, 1.8, .19)
	collision.shape = box
	blocker.add_child(collision)
	game.add_child(blocker)
	var a := routes.points[edge.x]
	var b := routes.points[edge.y]
	blocker.global_position = a.lerp(b, .70) + Vector3.UP * .9
	await physics_frame
	await physics_frame
	walker.feet = a
	walker.node = edge.x
	walker.path = PackedInt64Array([edge.x, edge.y])
	walker.destination = edge.y
	walker.next = 1
	walker.wait = 0
	walker.retreating = false
	for frame in 34:
		residents.simulate(walker, .1, space)
		if walker.retreating:
			break
	check(walker.retreating and walker.feet.distance_to(a) < a.distance_to(b),
		"Resident stops before the obstacle and retreats")
	check(not routes.graph.are_points_connected(edge.x, edge.y), "Obstructed link closes for all residents")
	blocker.queue_free()
	await physics_frame
	await physics_frame
	routes.recheck_blocked_links(routes.BLOCK_RECHECK, space)
	for link in routes.blocked_edges.size():
		routes.recheck_blocked_links(0.0, space)
	check(routes.graph.are_points_connected(edge.x, edge.y), "Cleared link reopens")


func verify_journey_recovery(game: Node3D) -> void:
	var town := Residents.new()
	game.add_child(town)
	var origin := Vector3(10000, 100, 10000)
	var end := origin + Vector3(12, 0, 0)
	var before := origin + Vector3(0, 0, 3)
	var after := end + Vector3(0, 0, 3)
	town.routes.build(PackedVector3Array([origin, end, origin, before, before, after, after, end]),
		PackedVector3Array())
	town.routes.seal()
	var recent: Array[Vector2i] = [Vector2i(0, 1)]
	check(town.routes.prefer_fresh_edges(PackedInt64Array([0, 1]), recent, 30.0).size() == 4
		and town.routes.graph.get_id_path(0, 1).size() == 2,
		"Recent links favor the other side of a loop without changing normal shortest-path routing")
	var walker := Residents.Resident.new()
	walker.feet = origin
	walker.node = 0
	walker.destination = 1
	town.residents.append(walker)
	var blocker := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.35, 1.6, .35)
	collision.shape = box
	blocker.add_child(collision)
	game.add_child(blocker)
	blocker.global_position = origin + Vector3(2, .8, 0)
	var space := game.get_world_3d().direct_space_state
	town.moving_bodies = [blocker.get_rid()]
	await physics_frame
	await physics_frame
	for frame in 110:
		town.simulate(walker, .05, space)
	check(walker.destination == 1 and walker.recoveries == 0 and walker.planned_count == 1 and walker.feet.x < origin.x + 2,
		"Temporary moving obstruction yields without closing the edge or replanning")
	blocker.global_position = origin + Vector3(6, .8, 0)
	await physics_frame
	await physics_frame
	for frame in 35:
		town.simulate(walker, .05, space)
	check(walker.feet.x > origin.x + 2 and walker.destination == 1 and walker.planned_count == 1,
		"Walker resumes the original untouched route when the temporary blockage moves")
	town.moving_bodies.clear()
	for frame in 850:
		town.simulate(walker, .05, space)
		if not walker.arrivals.is_empty():
			break
	check(walker.arrivals.size() == 1 and walker.arrivals[0].node == 1 and walker.feet.distance_to(end) < .03
		and walker.recoveries == 1 and walker.planned_count == 2 and walker.abandoned == 0,
		"Static obstruction triggers an alternate route that reaches the original destination")
	blocker.queue_free()
	town.queue_free()


func verify_head_on(game: Node3D, town: Residents) -> void:
	var test := Residents.new()
	game.add_child(test)
	test.routes = town.routes
	var routes := test.routes
	var room := Vector3(17965.5, 19.6, 13391.8)
	var space := game.get_world_3d().direct_space_state
	var chosen := PackedInt64Array()
	for a in routes.near(room, 4.0):
		for b in routes.near(routes.points[a], 14.0):
			var distance := routes.points[a].distance_to(routes.points[b])
			if distance < 9.0 or routes.components[a] != routes.components[b]:
				continue
			var path := routes.graph.get_id_path(a, b)
			if path.size() < 2 or routes.path_distance(path) > distance * 1.04:
				continue
			var direction := (routes.points[b] - routes.points[a]).slide(Vector3.UP).normalized()
			var right := direction.cross(Vector3.UP) * .40
			if routes.supported(space, routes.points[a] + right, routes.points[b] + right) \
					and routes.supported(space, routes.points[a] - right, routes.points[b] - right):
				chosen = path
				break
		if not chosen.is_empty():
			break
	check(chosen.size() >= 2, "Test found a usable two-way sidewalk outside Godfather’s Pizza")
	if chosen.size() < 2:
		test.queue_free()
		return
	for pair: Vector2i in [Vector2i(chosen[0], chosen[-1]), Vector2i(chosen[-1], chosen[0])]:
		var walker := Residents.Resident.new()
		walker.node = pair.x
		walker.destination = pair.y
		walker.feet = routes.points[pair.x]
		test.residents.append(walker)
	var clearance := INF
	for frame in 420:
		for walker in test.residents:
			if walker.arrivals.is_empty():
				test.simulate(walker, .05, space)
		clearance = minf(clearance, test.residents[0].feet.distance_to(test.residents[1].feet))
		if not test.residents[0].arrivals.is_empty() and not test.residents[1].arrivals.is_empty():
			break
	check(test.residents.all(func(walker: Residents.Resident) -> bool:
		return walker.arrivals.size() == 1 and walker.planned_count == 1 and walker.recoveries == 0)
		and clearance >= .54, "Two walkers slow and pass on a sidewalk without changing destinations")
	test.queue_free()



func endpoint(label: String, vessel: Node3D) -> Crew:
	var group := Node.new()
	group.name = label
	root.add_child(group)
	var api := SceneMultiplayer.new()
	api.root_path = group.get_path()
	set_multiplayer(api, group.get_path())
	var crew := Crew.new()
	crew.name = "Crew"
	crew.boat = vessel
	crew.local_profile = label.md5_text()
	crew.progression_secret = label.sha256_text().left(32)
	group.add_child(crew)
	return crew


func until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return predicate.call()


func verify_network(game: Node3D, residents: Residents) -> void:
	var host := endpoint("ResidentHost", game.vessel)
	var guest := endpoint("ResidentGuest", game.vessel)
	var incoming := {}
	var expected := residents.snapshot()
	host.requested.connect(func(peer: int, action: String, _value: Variant):
		if action == "connected":
			host.enter_river.rpc_id(peer, game.campaign.initial_ship_packet()))
	guest.ship_received.connect(func(data: Dictionary): incoming.merge(data, true))
	guest.pedestrians_received.connect(func(data: PackedVector3Array): incoming.pedestrians = data)
	host.host("ResidentHost")
	host.start_session()
	guest.join("ResidentGuest", "127.0.0.1")
	check(await until(func() -> bool: return guest.started and incoming.get("pedestrians") == expected),
		"Late-joining ENet guest receives all twenty residents")
	var first := residents.residents[0]
	first.yaw = wrapf(first.yaw + .65, -PI, PI)
	var updated := residents.snapshot()
	host.send_ship_state(game.campaign.ship_packet())
	check(await until(func() -> bool: return incoming.get("pedestrians") == updated and updated != expected),
		"ENet guest receives subsequent authoritative movement")
	guest.stop()
	host.stop()
	guest.get_parent().queue_free()
	host.get_parent().queue_free()
