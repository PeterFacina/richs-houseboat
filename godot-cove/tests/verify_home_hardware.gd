extends SceneTree

const Ledger = preload("res://game_ledger.gd")
const Road = preload("res://deep_river_roads.gd")
const Shop = preload("res://hardware_shop.gd")
const Crew = preload("res://multiplayer_session.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("exercise")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func exercise() -> void:
	if not "houseboat-hardware-" in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(Ledger.SAVE):
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	if root.focus_exited.is_connected(game.pause_menu.release_cursor):
		root.focus_exited.disconnect(game.pause_menu.release_cursor)
	if game.pause_menu.visible:
		game.pause_menu.close()
	var site: Node3D = game.river.hardware
	var shop: Shop = game.hardware_shop
	var ledger: Ledger = game.campaign.ledger
	await physics_frame
	await physics_frame
	for day in 7:
		for minute in [360.0, 720.0, 1439.99]:
			check(Shop.is_open(day * 1440 + minute), "Open on day %d at %s" % [day, minute])
		for minute in [0.0, 359.99]:
			check(not Shop.is_open(day * 1440 + minute), "Closed on day %d at %s" % [day, minute])
	for lane: int in site.DRIVEWAYS:
		for z: int in [-79, -75, -73, -69, -58, -46]:
			var at: Vector3 = site.to_global(Vector3(lane, 0, z))
			var elevation: float = game.river.ground_height(at.x, at.z)
			at.y = elevation
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2, at - Vector3.UP, Road.ROAD_LAYER)
			var hit := site.get_world_3d().direct_space_state.intersect_ray(ray)
			check(not hit.is_empty(), "Vehicle surface continuity at lane %d, depth %d" % [lane, z])
	verify_drive(game, site, -12, -52.0)
	verify_drive(game, site, 26, -20.0)
	check(game.chart.waypoints.has(game.ChartDestination.HARDWARE) and game.chart.waypoints[game.ChartDestination.HARDWARE].world == site.gps,
		"Notebook and GPS point into Home Hardware parking")
	game.open_chart()
	game.chart.select_waypoint(game.ChartDestination.HARDWARE)
	game.chart.travel_button.pressed.emit()
	check(game.hardware_guidance and not game.notebook.visible, "Notebook selection sets the active GPS target")
	await capture(game, site, "exterior", Vector3(-6, 2.25, -60), Vector3(9, 2.9, -30))
	await capture(game, site, "overhead", Vector3(-21, 92, -95), Vector3(20, 0, -13))
	await capture(game, site, "lumber-yard", Vector3(24, 2.1, 53), Vector3(46, 1.8, 66))
	await capture(game, site, "interior", Vector3(0, 1.67, -26), Vector3(.6, 1.68, 21))
	var vestibule: Vector3 = site.to_global(Vector3(0, .04, -28.9))
	var outdoor: Vector3 = site.to_global(Vector3(0, .04, -31.3))
	site.advance(1.0, outdoor, false)
	check(site.door_open == 0.0 and not site.cashiers[0].visible and not site.cashiers[1].visible, "Closed store blocks entry and cashiers leave")
	site.advance(1.0, vestibule, false)
	check(site.door_open == 1.0, "Closed store opens the door for an exiting player")
	site.advance(1.0, outdoor, true)
	check(site.door_open == 1.0 and site.cashiers[0].visible and site.cashiers[1].visible, "Open store admits players and staffs both registers")
	game.player.global_position = outdoor
	game.player.reset_physics_interpolation()
	for frame in 55:
		await physics_frame
		game.player.velocity = site.global_basis.z * 3.0 + Vector3.DOWN * 1.7
		game.player.move_and_slide()
	check(site.to_local(game.player.global_position).z > -29.5, "Player collision crosses the open threshold")
	var buyer: Vector3 = site.to_global(Vector3(5.65, .04, -27.05))
	game.player.global_position = buyer
	game.eye.look_at(site.to_global(site.CASHIER_POSITIONS[0] + Vector3.UP * 1.57))
	ledger.set_wallet_cents(20000)
	ledger.state.work_minutes = 6 * 1440 + 720.0
	check(site.display_labels.size() == Shop.CATALOG.size(), "Every catalogue product has a physical shelf label")
	var shelf: Array = site.DISPLAYS[1]
	var product_at: Vector3 = shelf[0]
	game.player.global_position = site.to_global(Vector3(.9, .04, product_at.z))
	game.eye.look_at(site.to_global(product_at + Vector3(-.57, .10, 0)))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	pad.pressed = true
	game.interact_pressed = false
	game._unhandled_input(pad)
	check(game.interact_pressed and shop.shelf_focus() == "soil", "Controller X targets the potting-soil display")
	check(game.campaign.local_interact() and shop.cart.get("soil", 0) == 1
		and ledger.wallet_cents() == 20000, "Shelf selection adds one item without charging")
	check(not shop.inventory().has("soil") or int(shop.inventory().soil) == 0, "Shelf selection cannot grant inventory")
	await capture_frame("physical-shelf")
	shop.clear_cart()
	var employee: Node3D = site.employees[0]
	site.advance(.9, game.player.global_position, true, ledger.state.work_minutes)
	site.advance(.2, game.player.global_position, true, ledger.state.work_minutes)
	check(employee.visible and employee.prop.visible, "Stock employee poses with a work prop")
	game.player.global_position = site.to_global(Vector3(-.40, .04, -3.8))
	game.eye.look_at(employee.avatar.global_position + Vector3.UP * 1.42)
	check(shop.employee_focus() == employee and shop.hint().contains("Jamie")
		and game.campaign.local_interact(), "Stock employee offers context-aware dialogue")
	await capture_frame("stock-employee")
	var stop: Vector3 = employee.global_position
	var direction: Vector3 = (site.to_global(employee.route[1]) - stop).normalized()
	check(not employee.path_clear(stop + direction * .2, stop + direction * .62, []),
		"Employees yield to a person in their walking path")
	employee.working = 0.0
	employee.waypoint = 1
	employee.advance(.25, game.player.global_position, true, [])
	check(employee.global_position.distance_to(stop) > .1, "Stock employee walks the clear aisle route")
	site.advance(.1, game.player.global_position, false, 0.0)
	check(not employee.visible, "Employees clock out with the cashiers")
	game.player.global_position = buyer
	game.eye.look_at(site.to_global(site.CASHIER_POSITIONS[0] + Vector3.UP * 1.57))
	site.advance(.25, buyer, shop.open_now(), ledger.state.work_minutes)
	await capture_frame("cashiers")
	var interact := InputEventKey.new()
	interact.physical_keycode = KEY_E
	interact.pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	game._unhandled_input(interact)
	check(game.interact_pressed, "E queues normal interaction")
	check(game.campaign.local_interact() and shop.panel.visible and shop.status.text.begins_with("Morgan:"), "Sunday checkout opens with a greeting")
	var timber: int = ledger.state.wood
	shop.cart = {"can": 1, "soil": 3, "crate": 1, "wood": 1}
	shop.refresh()
	var soil_row := shop.products.get_child(1)
	var remove_buttons := soil_row.find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool: return button.text == "Remove")
	check(remove_buttons.size() == 1, "Potting soil can be removed individually from the cart")
	if remove_buttons.size() == 1:
		remove_buttons[0].pressed.emit()
	check(shop.cart.get("soil") == 2 and shop.cart.size() == 4 and shop.total() == 4400,
		"Removing one bag keeps the other cart lines and updates the total")
	await capture_frame("checkout")
	shop.review()
	check(shop.confirmation.visible, "Checkout requires confirmation")
	shop.confirmation.get_ok_button().pressed.emit()
	check(ledger.wallet_cents() == 15600 and int(shop.inventory().get("soil", 0)) == 2
		and ledger.state.wood == timber + 10 and game.backpack.gear_available(game.Backpack.WATERING_CAN), "Cart charges once and updates existing inventory and hotbar")
	check(shop.status.text.contains("Morgan:") and site.checkout_starts[0] == ledger.state.work_minutes, "Purchase confirms and starts checkout animation")
	check(site.register_sounds[0].max_distance == 10.0
		and site.register_sounds[0].global_position.distance_to(site.register_sounds[1].global_position) > 1.0,
		"Checkout sounds are anchored at separate registers")
	check(game.local_world_sound.streets.size() == 2
		and game.local_world_sound.forest.global_position.distance_to(site.global_position) > 150.0,
		"Street and Pine Reach ambience have fixed world positions")
	var resting_hand: Vector3 = site.cashiers[0].joint_positions[1]
	shop.close()
	site.advance(.25, buyer, true, ledger.state.work_minutes + .45)
	check(site.cashiers[0].joint_positions[1].distance_to(resting_hand) > .25, "Cashier reaches for the terminal after purchase")
	await capture_frame("checkout-animation")
	var other_buyer: Vector3 = site.to_global(Vector3(4.18, .04, -27.05))
	game.player.global_position = other_buyer
	game.eye.look_at(site.to_global(site.CASHIER_POSITIONS[1] + Vector3.UP * 1.57))
	check(game.campaign.local_interact() and shop.status.text.begins_with("Alex:"), "Second register opens with its own cashier")
	shop.close()
	game.player.global_position = buyer
	game.campaign.request(shop.ACTION, {"can": 1, "soil": 3})
	check(ledger.wallet_cents() == 15600 and int(shop.inventory().get("soil", 0)) == 2, "Invalid cart makes no partial changes")
	ledger.state.work_minutes = 7.0 * 1440
	game.campaign.request(shop.ACTION, {"soil": 1})
	check(int(shop.inventory().get("soil", 0)) == 2, "Host rejects a purchase after closing")
	ledger.state.work_minutes = 480.0
	var loaded := Ledger.new()
	check(loaded.load_file() and int(loaded.state.warehouse_trade.inventory.crate) == 1, "Purchased equipment survives reload")
	var depot: Node3D = game.properties.sites.walker_works
	ledger.state.properties[depot.property_id] = {"owned": true, "stock": 0, "items": {}}
	game.player.global_position = depot.to_global(Vector3(1.9, .05, 1.9))
	game.campaign.request(game.properties.ACTION, [depot.property_id, "place", ["crate", 0, 0, false]])
	check(ledger.state.properties[depot.property_id].items.has("0,0")
		and int(shop.inventory().get("crate", 0)) == 0 and ledger.wallet_cents() == 15600,
		"Build Mode consumes the purchased crate without charging again")
	await verify_guest(game, buyer)
	print("Home Hardware site, shopping, stock, hours, GPS and ENet passed: ", failures == 0)
	quit(1 if failures else 0)


func verify_drive(game: Node3D, site: Node3D, lane: int, destination: float) -> void:
	var car = game.marina_cars.cars[0]
	var previous: Transform3D = car.global_transform
	var previous_heading: float = car.heading
	var start: Vector3 = site.to_global(Vector3(lane, 0, -79))
	car.heading = site.rotation.y + PI
	var wheels: PackedFloat32Array = car.footprint(start, car.heading)
	start.y = car.mean_height(wheels)
	car.global_transform = Transform3D(car.ground_basis(car.heading, wheels), start)
	car.speed = 0.0
	for frame in 620:
		car.drive(1.0 / 60.0, .67, 0.0, false, true)
		if site.to_local(car.global_position).z >= destination:
			break
	var reached: float = site.to_local(car.global_position).z
	check(reached >= destination, "Car lane %d stopped at %.2f before %.2f (blocked=%s)" % [lane, reached, destination, car.blocked])
	car.speed = 0.0
	car.heading = previous_heading
	car.global_transform = previous


func capture(game: Node3D, site: Node3D, file: String, position: Vector3, target: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.player.global_position = site.to_global(position - Vector3.UP * 1.58)
	game.eye.look_at(site.to_global(target))
	await capture_frame(file)


func capture_frame(file: String) -> void:
	var directory := OS.get_environment("HOUSEBOAT_HARDWARE_CAPTURES")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(file + ".png"))


func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 6500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func verify_guest(game: Node3D, buyer: Vector3) -> void:
	var campaign = game.campaign
	var host: Crew = campaign.crew
	var branch := Node.new()
	branch.name = "HardwareGuest"
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	api.root_path = branch.get_path()
	set_multiplayer(api, branch.get_path())
	var world := Node.new()
	world.name = game.name
	branch.add_child(world)
	var proxy := Node.new()
	proxy.name = campaign.name
	world.add_child(proxy)
	var guest := Crew.new()
	guest.name = host.name
	guest.boat = game.vessel
	guest.local_profile = "hardware_guest".md5_text()
	guest.progression_secret = "hardware_guest_secret".sha256_text().left(32)
	proxy.add_child(guest)
	var snapshots: Array[Dictionary] = []
	var responses: Array[String] = []
	var checkout_lanes: Array[int] = []
	guest.hardware_checked_out.connect(func(lane: int, _minute: float): checkout_lanes.append(lane))
	guest.state_received.connect(func(data: Dictionary, _dock: int, _captain: int, _rev: int): snapshots.append(data))
	guest.result_received.connect(func(message: String, code: int, _boat: bool):
		if code == Shop.RESULT: responses.append(message))
	host.changed.disconnect(game.marina_cars.crew_changed)
	host.requested.disconnect(campaign.remote_request)
	host.requested.connect(func(peer: int, action: String, value: Variant):
		if action == "connected":
			host.share_state.rpc_id(peer, campaign.snapshot_for(peer), campaign.dock, campaign.captain, campaign.revision)
			host.enter_river.rpc_id(peer, campaign.initial_ship_packet())
		else:
			campaign.remote_request(peer, action, value))
	host.host("Hardware host")
	host.start_session()
	guest.join("Hardware guest", "127.0.0.1")
	if await until(func() -> bool: return guest.started and not snapshots.is_empty()):
		guest.order.rpc_id(1, Shop.ACTION, {"soil": 1})
		check(await until(func() -> bool: return responses.size() == 1), "Guest receives remote rejection")
		var deadline := Time.get_ticks_msec() + 6500
		while not host.poses.has(guest.my_id()) and Time.get_ticks_msec() < deadline:
			guest.pose.rpc_id(1, buyer, 0.0, false, {})
			await create_timer(.08).timeout
		guest.order.rpc_id(1, Shop.ACTION, {"soil": 1})
		check(await until(func() -> bool: return (int(snapshots.back().warehouse_trade.inventory.get("soil", 0)) == 3
			and responses.size() == 2 and checkout_lanes == [0])), "A guest purchase updates inventory and broadcasts the matching register animation")
		var price := Shop.cost("soil") * 100
		campaign.ledger.set_wallet_cents(price)
		game.player.global_position = buyer
		guest.order.rpc_id(1, Shop.ACTION, {"soil": 1})
		campaign.request(Shop.ACTION, {"soil": 1})
		check(await until(func() -> bool: return (responses.size() == 3
			and int(snapshots.back().warehouse_trade.inventory.get("soil", 0)) == 4)),
			"Concurrent host and guest purchases with funds for one add one bag")
		check(campaign.ledger.wallet_cents() == 0
			and int(campaign.ledger.state.warehouse_trade.inventory.get("soil", 0)) == 4,
			"Concurrent checkout spends the available funds once")
	else:
		check(false, "ENet guest connects")
	guest.stop()
	host.stop()
