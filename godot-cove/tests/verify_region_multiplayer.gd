extends SceneTree

const WorldRegion = preload("res://world_region.gd")
const MANIFEST := "res://deep_river/regions/deep_river.json"
const PORT := 38462
const SAVE := "user://region_multiplayer_fixture.json"

class Endpoint extends Node:
	var region: WorldRegion
	var vehicle := Vector2(18410, 15750)
	var passengers := PackedInt32Array()
	var gateway_latch := ""
	var prompt_count := 0
	var prompt_gateway := ""
	var received_snapshot := false
	var current_region := "deep_river"
	var received_transfer := false

	func configure() -> void:
		region = WorldRegion.load_manifest(MANIFEST)

	func authoritative_step(direction: Vector2, speed: float, seconds: float) -> void:
		for frame in ceili(seconds * 60.0):
			var candidate := vehicle + direction.normalized() * speed / 60.0
			if region.permits_motion(vehicle, candidate):
				vehicle = candidate

	func offer_gateway(peer: int, mode: String) -> void:
		var gateway := region.gateway_near(vehicle, mode)
		if gateway.is_empty() or gateway_latch == str(gateway.id):
			return
		gateway_latch = str(gateway.id)
		prompt_count += 1
		show_gateway.rpc_id(peer, gateway_latch, str(gateway.destination_region))

	@rpc("authority", "call_remote", "reliable")
	func receive_state(at: Vector2, riders: PackedInt32Array, latch: String) -> void:
		vehicle = at
		passengers = riders
		gateway_latch = latch
		received_snapshot = true

	@rpc("authority", "call_remote", "reliable")
	func show_gateway(gateway_id: String, _destination: String) -> void:
		prompt_gateway = gateway_id
		prompt_count += 1

	@rpc("authority", "call_remote", "reliable")
	func transfer(bundle: Dictionary) -> void:
		if int(bundle.get("schema_version", 0)) != 2:
			return
		current_region = str(bundle.destination_region)
		passengers = PackedInt32Array(bundle.player_ids)
		received_transfer = true

	@rpc("any_peer", "call_remote", "reliable")
	func decline_gateway(gateway_id: String) -> void:
		if not multiplayer.is_server() or not passengers.has(multiplayer.get_remote_sender_id()):
			return
		gateway_latch = gateway_id


var failures: Array[String] = []
var host_branch: Node
var host: Endpoint
var host_api: SceneMultiplayer
var guest_branch: Node
var guest: Endpoint
var guest_api: SceneMultiplayer


func _initialize() -> void:
	call_deferred("exercise")


func endpoint(label: String) -> Array:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	api.root_path = branch.get_path()
	set_multiplayer(api, branch.get_path())
	var node := Endpoint.new()
	node.name = "RegionalHarness"
	branch.add_child(node)
	node.configure()
	return [branch, node, api]


func exercise() -> void:
	var created := endpoint("RegionHost")
	host_branch = created[0]
	host = created[1]
	host_api = created[2]
	var server := ENetMultiplayerPeer.new()
	check(server.create_server(PORT, 4) == OK, "ENet host starts")
	host_api.multiplayer_peer = server
	host_api.peer_connected.connect(func(peer: int):
		await process_frame
		host.receive_state.rpc_id(peer, host.vehicle, host.passengers, host.gateway_latch))
	await connect_guest("RegionGuest")
	check(await until(func(): return guest.received_snapshot), "guest receives initial authoritative snapshot")
	var guest_id := guest_api.get_unique_id()
	host.passengers = PackedInt32Array([1, guest_id])
	host.authoritative_step(Vector2(0.54, 0.84), 30.0, 4.0)
	check(host.region.contains_playable_point(host.vehicle), "host contains maximum-speed vehicle")
	host.receive_state.rpc_id(guest_id, host.vehicle, host.passengers, host.gateway_latch)
	check(await until(func(): return guest.passengers.has(guest_id)), "guest passenger remains in authoritative vehicle")
	check(guest.vehicle.is_equal_approx(host.vehicle), "guest receives contained vehicle pose")

	host.vehicle = Vector2(18383, 15800)
	host.gateway_latch = ""
	host.offer_gateway(guest_id, "road")
	check(await until(func(): return guest.prompt_gateway == "road_east_chalk_river_labs"), "guest receives Yes/No gateway prompt")
	guest.decline_gateway.rpc_id(1, guest.prompt_gateway)
	check(await until(func(): return host.gateway_latch == guest.prompt_gateway), "host records passenger decline")
	var prompts := host.prompt_count
	host.offer_gateway(guest_id, "road")
	await create_timer(.15).timeout
	check(host.prompt_count == prompts, "gateway prompt does not repeat while nearby")
	var transfer_bundle := WorldRegion.transfer_bundle("deep_river", "chalk_river_labs",
		"road_east_chalk_river_labs", [guest_id], {"kind":"foot"}, 17)
	host.transfer.rpc_id(guest_id, transfer_bundle)
	check(await until(func(): return guest.received_transfer), "guest receives authoritative regional transfer")
	check(guest.current_region == "chalk_river_labs", "guest switches destination region")
	check(host.current_region == "deep_river", "host need not render guest destination")

	var saved := {"vehicle": [host.vehicle.x, host.vehicle.y], "passengers": Array(host.passengers)}
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var restored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	host.vehicle = Vector2(float(restored.vehicle[0]), float(restored.vehicle[1]))
	host.passengers = PackedInt32Array(restored.passengers)
	host.gateway_latch = ""
	check(host.region.contains_playable_point(host.vehicle), "save resumes on playable boundary")
	check(host.passengers.has(guest_id), "save/resume preserves vehicle passenger")

	disconnect_guest()
	check(await until(func(): return not host_api.get_peers().has(guest_id)), "guest disconnect reaches host")
	await connect_guest("RegionGuestReconnect")
	var reconnect_id := guest_api.get_unique_id()
	check(await until(func(): return host_api.get_peers().has(reconnect_id)), "reconnected peer reaches host")
	host.passengers = PackedInt32Array([1, reconnect_id])
	host.receive_state.rpc_id(reconnect_id, host.vehicle, host.passengers, host.gateway_latch)
	check(await until(func(): return guest.received_snapshot and guest.passengers.has(reconnect_id)), "reconnected passenger receives current state")
	check(guest.gateway_latch.is_empty(), "transient gateway prompt is not restored after reconnect")

	disconnect_guest()
	host_api.multiplayer_peer.close()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	if failures.is_empty():
		print("REGION_MULTIPLAYER_VERIFY PASS host_guest=ENet passenger=preserved prompt=latched save=restored reconnect=synced")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func connect_guest(label: String) -> void:
	var created := endpoint(label)
	guest_branch = created[0]
	guest = created[1]
	guest_api = created[2]
	var client := ENetMultiplayerPeer.new()
	check(client.create_client("127.0.0.1", PORT) == OK, "%s client starts" % label)
	guest_api.multiplayer_peer = client
	check(await until(func(): return guest_api.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED), "%s connects" % label)


func disconnect_guest() -> void:
	guest_api.multiplayer_peer.close()
	guest_branch.queue_free()
	await process_frame


func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append("REGION_MULTIPLAYER_VERIFY FAIL: " + label)
