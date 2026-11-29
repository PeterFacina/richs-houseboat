extends SceneTree

const Production = preload("res://warehouse_production.gd")
const Ledger = preload("res://game_ledger.gd")
const Warehouse = preload("res://warehouse_property.gd")
const Crew = preload("res://multiplayer_session.gd")
var failed := false


func _initialize() -> void:
	call_deferred("exercise")


func check(condition: bool, description: String) -> void:
	if not condition:
		failed = true
		push_error(description)


func buy(build: Node, supply: String) -> void:
	for index in build.supplies.item_count:
		if build.supplies.get_item_metadata(index) == supply:
			build.supplies.select(index)
			build.buy_supply.pressed.emit()
			return


func aim_at_planter(game: Node3D, feet: Vector3, target: Vector3) -> void:
	game.player.global_position = feet
	game.player.reset_physics_interpolation()
	var direction: Vector3 = (target - game.eye.global_position).normalized()
	game.yaw = atan2(-direction.x, -direction.z)
	game.pitch = asin(direction.y)
	game.update_view()


func use_planter(game: Node3D) -> void:
	await wait_for_action(game.properties, game.campaign.crew.my_id())
	game.properties.update_tool_view(1.0)
	check(game.campaign.local_interact() and not game.properties.panel.visible, "Interacts without opening Build Mode")


func wait_for_action(build: Node, peer: int) -> void:
	while Time.get_ticks_msec() < int(build.action_cooldowns.get(peer, 0)):
		await process_frame


func exercise() -> void:
	if not "houseboat-production-" in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(Ledger.SAVE):
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	var build: Node = game.properties
	var market = game.warehouse_market
	var ledger: Ledger = game.campaign.ledger
	var site: Warehouse = build.sites.mcanulty_freight
	game.boarded = false
	ledger.set_wallet_cents(1000000)
	game.player.global_position = site.to_global(Vector3(14.8, .15, 8.3))
	game.campaign.request(build.ACTION, [site.property_id, "supply", "seed"])
	check(market.market().inventory.is_empty(), "Unowned supply purchase")
	game.player.global_position = site.to_global(site.sale_position)
	check(game.campaign.local_interact(), "Listing is accessible")
	build.purchase.pressed.emit()
	build.close()
	game.player.global_position = site.to_global(Vector3(14.8, .15, 8.3))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await process_frame
	await process_frame
	check(build.build_prompt.visible and build.build_prompt.text.begins_with("[Z"), "Build prompt appears indoors")
	check(not game.campaign.local_interact() and not build.panel.visible, "E does not open Build Mode")
	await capture("warehouse-build-prompt")
	var build_key := InputEventKey.new()
	build_key.physical_keycode = KEY_Z
	build_key.pressed = true
	game._input(build_key)
	check(build.aiming and site.overlay.visible, "Z opens Build Mode")
	await capture("warehouse-build-mode")
	game._input(build_key)
	check(not build.panel.visible and game.play_input() and game.eye.current, "Z restores first-person gameplay")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_UP
	pad.pressed = true
	game._input(pad)
	check(build.aiming, "Controller opens Build Mode")
	game._input(pad)
	check(not build.panel.visible and game.play_input(), "Controller exits Build Mode")
	game.pause_menu.preferences.build_keyboard = KEY_BACKSLASH
	game.pause_menu.apply_build_bindings()
	game._input(build_key)
	check(not build.panel.visible, "Previous binding no longer opens Build Mode")
	build_key.physical_keycode = KEY_BACKSLASH
	game._input(build_key)
	check(build.aiming, "Custom binding opens Build Mode")
	build.set_aiming(false)
	for supply in ["seed", "soil", "can", "feed", "feed", "feed", "feed"]:
		buy(build, supply)
	build.request("place", ["pot", 2, 2, false])
	build.request("place", ["light", 2, 1, false])
	build.request("place", ["packer", 4, 1, false])
	build.close()
	var planter := site.to_global(site.tile_center(Rect2i(2, 2, 1, 1)) + Vector3.UP * .36)
	var feet := planter + Vector3(1.45, -.21, .24)
	aim_at_planter(game, feet, planter)
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame
	check(build.hint().contains("Equip fertilizer"), "Empty planter explains preparation")
	check(not build.state_for(site).items["2,2"].get("prepared", false), "New pot starts empty")
	await capture("empty")
	game.equip_gear(game.Backpack.SEEDS)
	check(not build.hint().contains("Plant seed"), "Equipped seeds cannot bypass preparation")
	game.equip_gear(game.Backpack.FERTILIZER)
	check(build.hint().contains("Prepare"), "Fertilizer targets the empty pot")
	await use_planter(game)
	check(build.state_for(site).items["2,2"].prepared and market.market().inventory.feed == 3,
		"Preparation fills the pot and consumes one fertilizer")
	await capture("prepare")
	var prepared_save := Ledger.new()
	check(prepared_save.load_file() and prepared_save.state.properties[site.property_id].items["2,2"].prepared,
		"Prepared soil persists independently of planted state")
	game.equip_gear(game.Backpack.SEEDS)
	check(build.hint().contains("Plant seed"), "Equipped seed packet exposes planting")
	await use_planter(game)
	await capture("planting")
	var planted: Dictionary = build.state_for(site).items["2,2"].get("plant", {})
	if planted.is_empty():
		push_error("Seed did not plant through direct interaction")
		quit(1)
		return
	var neglected := Production.condition(planted, float(planted.at) + Production.GROWTH)
	check(Production.stage(neglected.growth) < 5 and neglected.health < 90.0, "Neglect slows growth and reduces plant health")
	check(planted.lit and market.market().inventory.seed == 0 and market.market().inventory.soil == 0,
		"Planting consumes its supplies and detects the placed light")
	var can_slot: int = game.backpack.shortcuts.find(game.Backpack.WATERING_CAN)
	check(can_slot >= 0 and game.backpack.gear_available(game.Backpack.FERTILIZER), "Purchased tools are visible in the backpack and hotbar")
	aim_at_planter(game, feet, planter)
	await physics_frame
	await physics_frame
	build.perform(game.campaign.crew.my_id(), [site.property_id, "physical_water", "2,2"])
	check(build.state_for(site).items["2,2"].plant.water == 85.0, "Host rejects watering without equipped gear")
	game.open_backpack()
	game.backpack.select_gear(game.Backpack.WATERING_CAN)
	game.backpack.equip_button.pressed.emit()
	check(game.backpack.equipped == game.backpack.shortcuts[can_slot] and not build.interact(),
		"Backpack equips the assigned watering can and blocks competing world input")
	game.close_backpack()
	game.player.global_position = site.to_global(Vector3(14.8, .15, 8.3))
	build.perform(game.campaign.crew.my_id(), [site.property_id, "physical_water", "2,2"])
	check(build.state_for(site).items["2,2"].plant.water == 85.0, "Host rejects watering outside tool reach")
	aim_at_planter(game, feet, planter)
	var ready: Dictionary = build.focused_plant(site)
	check(ready.get("action") == "water", "Watering can activates the contextual action")
	await use_planter(game)
	build.update_tool_view(.30)
	check(build.tool_view.visible and build.tool_models.can.visible and absf(build.tool_view.rotation.z) > .3,
		"Accepted watering displays the animated held can")
	var watering_pose: Dictionary = game.capture_crew_pose()
	check(watering_pose.get("warehouse_tool") == "can", "Watering animation is included in the crew pose")
	check(build.state_for(site).items["2,2"].plant.water == 100.0, "Watering restores the existing water condition")
	var action_age: float = build.action_age
	build.perform(game.campaign.crew.my_id(), [site.property_id, "physical_water", "2,2"])
	check(build.action_age == action_age, "Watering again at full condition has no effect")
	await capture("watering")
	game.equip_gear(game.Backpack.FERTILIZER)
	await use_planter(game)
	check(build.state_for(site).items["2,2"].plant.feed == 100.0 and market.market().inventory.feed == 2,
		"Fertilizing updates nutrients and consumes one bag")
	build.update_tool_view(.25)
	check(build.tool_view.visible and build.tool_models.feed.visible and absf(build.tool_view.rotation.z) > .3,
		"Accepted fertilizing displays the animated fertilizer bag")
	await capture("fertilizer")
	build.perform(game.campaign.crew.my_id(), [site.property_id, "physical_feed", "2,2"])
	check(market.market().inventory.feed == 2, "Repeat fertilizing preserves inventory and condition")
	var saved := Ledger.new()
	check(saved.load_file() and saved.state.properties[site.property_id].items["2,2"].plant.feed == 100.0
		and saved.state.warehouse_trade.inventory.feed == 2 and saved.state.warehouse_trade.inventory.can == 1,
		"Plant care and shared tools survive reload")
	for day in range(1, 4):
		ledger.state.work_minutes += Production.DAY
		if day < 3:
			game.equip_gear(game.Backpack.WATERING_CAN)
			await use_planter(game)
			game.equip_gear(game.Backpack.FERTILIZER)
			await use_planter(game)
		await process_frame
		await process_frame
		var plant: Dictionary = build.state_for(site).items["2,2"].plant
		var condition := Production.condition(plant, ledger.state.work_minutes)
		check(site.rendered_items["2,2"].key.back() == Production.stage(condition.growth),
			"Rendered stage follows the campaign clock")
	game.equip_gear(game.Backpack.NONE)
	check(build.hint().contains("Harvest"), "Mature planter shows a harvest prompt")
	await capture("plant")
	await use_planter(game)
	var inventory: Dictionary = market.market().inventory
	check(not build.state_for(site).items["2,2"].has("plant") and inventory.get("raw_2", 0) == 3,
		"Direct harvest converts one mature plant into graded stock")
	await capture("harvest")
	var station := site.to_global(site.tile_center(Rect2i(4, 1, 2, 1)) + Vector3.UP * .86)
	aim_at_planter(game, station + Vector3(0, -.71, 1.75), station)
	check(build.hint().contains("Package"), "Packaging can be targeted outside Build Mode")
	for i in 3:
		await use_planter(game)
		if i == 0:
			await capture("packaging")
	check(inventory.get("raw_2", -1) == 0 and inventory.get("pack_2", 0) == 3, "Station converts available stock to same-grade packages")
	game.pitch = -.07
	game.update_view()
	game.town_residents.residents[0].feet = game.player.global_position + Vector3.FORWARD
	var cash := ledger.wallet_cents()
	var day := floori(market.now() / Production.DAY)
	var serial := int(market.market().serial)
	game.town_residents.residents[0].feet = game.player.global_position - game.eye.global_basis.z.normalized() * 2.0
	check(market.interact(), "Nearby resident interaction opens dialogue")
	check(game.town_residents.residents[0].conversation_peer == game.campaign.crew.my_id(),
		"Host pauses a nearby resident for conversation")
	market.content.get_child(1).pressed.emit()
	check(market.panel.visible and market.grade.selected == 2, "The sales screen selects stocked product")
	await capture("sale")
	var sale := ["sell", 0, 2, 1, 20, day, 0, serial]
	game.campaign.request(market.ACTION, ["sell", 0, 2, 1, 40, day, 0, serial])
	check(ledger.wallet_cents() == cash, "Customer rejects excessive price")
	market.asking.value = 20
	market.confirm.pressed.emit()
	check(game.town_residents.residents[0].conversation_until == 0, "Closing a sale releases the resident")
	game.campaign.request(market.ACTION, sale)
	check(ledger.wallet_cents() == cash + 2000 and inventory.pack_2 == 2, "One credit and one debit for duplicate confirmation")
	game.campaign.request(market.ACTION, ["sell", 0, 2, 1, 20, day, 1, serial + 1])
	var customer: Dictionary = market.market().customers.get("rick", {})
	check(customer.get("sales", 0) == 2 and customer.has("order"), "Repeat sale creates a persistent order")
	if not customer.has("order"):
		quit(1)
		return
	game.phone.show_phone()
	game.phone.show_screen("Orders")
	check(game.phone.body.get_child_count() > 0, "Orders app lists customer history")
	await capture("orders")
	game.phone.accept_customer_order(0, int(customer.order.id))
	customer = market.market().customers.rick
	check(customer.order.accepted, "Phone acceptance reaches the campaign")
	game.phone.close_phone()
	ledger.state.work_minutes += Production.DAY
	day += 1
	inventory.pack_0 = customer.order.quantity
	game.campaign.request(market.ACTION, ["sell", 0, 0, int(customer.order.quantity), 14,
		day, int(customer.revision), int(market.market().serial)])
	customer = market.market().customers.rick
	check(not customer.has("order") and customer.history[0].delivery, "In-person delivery clears the accepted order")
	var copy := Ledger.new()
	check(copy.load_file() and copy.state.warehouse_trade == JSON.parse_string(JSON.stringify(ledger.state.warehouse_trade)),
		"Trade stock, relationship and history survive save and load")
	var profile: Dictionary = game.campaign.progression_for(game.campaign.crew.my_id())
	check(int(profile.get("xp", 0)) >= 120, "Harvest and sales grant Universal XP")
	await exercise_network(game, site, watering_pose)
	print("Warehouse production, sales, orders, persistence and ENet passed: ", not failed)
	quit(1 if failed else 0)


func capture(name: String) -> void:
	var directory := OS.get_environment("HOUSEBOAT_PRODUCTION_CAPTURES")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(name + ".png"))


func until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 6500
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return predicate.call()


func send_guest_pose(host: Crew, guest: Crew, at: Vector3, animation := {}) -> bool:
	var deadline := Time.get_ticks_msec() + 6500
	while Time.get_ticks_msec() < deadline:
		guest.pose.rpc_id(1, at, 0.0, false, animation)
		await create_timer(.08).timeout
		var sample: Dictionary = host.poses.get(guest.my_id(), {})
		var position: Vector3 = sample.get("at", Vector3.INF)
		if position.distance_to(at) < .05 and sample.get("animation", {}).get("warehouse_tool", "") == animation.get("warehouse_tool", ""):
			return true
	return false


func exercise_network(game: Node3D, site: Node3D, watering_pose: Dictionary) -> void:
	var campaign = game.campaign
	var host: Crew = campaign.crew
	var market = game.warehouse_market
	var guest_branch := Node.new()
	guest_branch.name = "ProductionGuest"
	root.add_child(guest_branch)
	var api := SceneMultiplayer.new()
	api.root_path = guest_branch.get_path()
	set_multiplayer(api, guest_branch.get_path())
	var world_proxy := Node.new()
	world_proxy.name = game.name
	guest_branch.add_child(world_proxy)
	var campaign_proxy := Node.new()
	campaign_proxy.name = campaign.name
	world_proxy.add_child(campaign_proxy)
	var guest := Crew.new()
	guest.name = host.name
	guest.boat = game.vessel
	guest.local_profile = "production_guest".md5_text()
	guest.progression_secret = "production_guest_secret".sha256_text().left(32)
	campaign_proxy.add_child(guest)
	var snapshots: Array[Dictionary] = []
	var results: Array[String] = []
	guest.state_received.connect(func(state: Dictionary, _dock: int, _captain: int, _revision: int):
		snapshots.append(state))
	guest.result_received.connect(func(message: String, where: int, _boat: bool):
		if where == market.RESULT:
			results.append(message))
	# Use the campaign request handler for every action. The lightweight guest skips
	# unrelated subsystem welcomes because it only instantiates the Crew endpoint.
	host.changed.disconnect(game.marina_cars.crew_changed)
	host.requested.disconnect(campaign.remote_request)
	host.requested.connect(func(peer: int, action: String, payload: Variant):
		if action == "connected":
			host.share_state.rpc_id(peer, campaign.snapshot_for(peer), campaign.dock, campaign.captain, campaign.revision)
			host.enter_river.rpc_id(peer, campaign.initial_ship_packet())
		else:
			campaign.remote_request(peer, action, payload))
	host.host("Production host")
	host.start_session()
	guest.join("Production guest", "127.0.0.1")
	if not await until(func() -> bool: return guest.started and not snapshots.is_empty()):
		check(false, "ENet guest connects and receives the campaign snapshot")
		guest.stop()
		host.stop()
		return
	check(snapshots.back().properties[site.property_id].items.size() == 3 and
		snapshots.back().warehouse_trade.customers.rick.history.size() == 3,
		"ENet snapshot shares warehouse equipment, stock and customer history")
	var effects: Array[String] = []
	guest.warehouse_acted.connect(func(_peer: int, _site: String, action: String, _at: Vector3):
		effects.append(action))
	var feet: Vector3 = game.town_residents.residents[1].feet
	var expected: Vector3 = game.player.global_position - Vector3(3, 0, 0)
	game.town_residents.residents[1].feet = expected
	var day := floori(market.now() / Production.DAY)
	var serial := int(market.market().serial)
	var sale := ["sell", 1, 2, 1, 20, day, 0, serial]
	guest.order.rpc_id(1, market.ACTION, sale)
	check(await until(func() -> bool: return not results.is_empty()), "Host responds to a sale without a nearby pose")
	check(not market.market().customers.has("tyler"), "Host rejects a remote sale without proximity")
	check(await send_guest_pose(host, guest, expected), "Host receives the guest pose")
	guest.order.rpc_id(1, market.ACTION, ["talk", 1])
	guest.order.rpc_id(1, market.ACTION, ["talk", 1])
	check(await until(func() -> bool:
		return snapshots.back().progression.self.get("resident_phone", {}).get("contacts", {}).has("tyler")),
		"ENet guest discovers a resident through a host-validated conversation")
	check(not campaign.snapshot_for(host.my_id()).progression.self.get("resident_phone", {}).get("contacts", {}).has("tyler"),
		"Resident contacts are private to the acting profile")
	var planter: Vector3 = site.to_global(site.tile_center(Rect2i(2, 2, 1, 1)))
	var plant_feet := planter + Vector3(-1.55, .15, .15)
	check(await send_guest_pose(host, guest, plant_feet, watering_pose),
		"Guest approaches the planter and transmits the watering can pose")
	host.tick(.016, game.player, false, game.yaw, game.capture_crew_pose, game.clock, game.eye.global_position)
	var avatar: Node3D = host.avatars.get(guest.my_id())
	check(avatar != null and avatar.warehouse_models.has("can") and avatar.warehouse_models.can.visible,
		"The host avatar renders the visitor's watering can")
	for supply in ["seed", "soil", "feed"]:
		guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "supply", supply])
	guest.order.rpc_id(1, game.properties.ACTION, ["", "equip_tool", "seed"])
	guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "physical_plant", "2,2"])
	check(await until(func() -> bool:
		return snapshots.back().properties[site.property_id].items["2,2"].has("plant") and effects.has("plant")),
		"Guest planting replicates the checkpoint and the interaction effect")
	await wait_for_action(game.properties, guest.my_id())
	guest.order.rpc_id(1, game.properties.ACTION, ["", "equip_tool", "can"])
	guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "physical_water", "2,2"])
	check(await until(func() -> bool: return effects.has("water")), "Guest watering is accepted")
	await wait_for_action(game.properties, guest.my_id())
	guest.order.rpc_id(1, game.properties.ACTION, ["", "equip_tool", "feed"])
	guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "physical_feed", "2,2"])
	guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "physical_feed", "2,2"])
	check(await until(func() -> bool:
		return effects.has("feed") and snapshots.back().properties[site.property_id].items["2,2"].plant.feed == 100.0),
		"Guest plant care replicates the host state and effects")
	check(effects.count("water") == 1 and effects.count("feed") == 1
		and int(market.market().inventory.get("feed", 0)) == 0 and int(snapshots.back().warehouse_trade.inventory.get("feed", 0)) == 0,
		"Host applies each successful tool action once")
	check(await send_guest_pose(host, guest, expected), "Guest returns to the customer")
	results.clear()
	var cash: int = campaign.ledger.wallet_cents()
	guest.order.rpc_id(1, market.ACTION, sale)
	guest.order.rpc_id(1, market.ACTION, sale)
	check(await until(func() -> bool: return results.size() >= 2 and \
		snapshots.back().warehouse_trade.customers.has("tyler")), "Guest receives sale and rejection results")
	check(campaign.ledger.wallet_cents() == cash + 2000 and
		snapshots.back().warehouse_trade.customers.get("tyler", {}).get("sales", 0) == 1,
		"Only one guest sale commits and its authoritative state replicates")
	guest.stop()
	check(await until(func() -> bool: return host.people.size() == 1), "Host removes disconnected guest")
	snapshots.clear()
	guest.join("Production guest", "127.0.0.1")
	check(await until(func() -> bool: return guest.started and not snapshots.is_empty()), "Guest reconnects")
	check(not snapshots.is_empty() and snapshots.back().warehouse_trade.customers.has("tyler") and
		snapshots.back().progression.self.get("resident_phone", {}).get("contacts", {}).has("tyler") and
		snapshots.back().properties[site.property_id].items["2,2"].has("plant"),
		"Reconnecting guest receives the completed transaction")
	game.town_residents.residents[1].feet = feet
	guest.stop()
	host.stop()
	guest_branch.queue_free()
