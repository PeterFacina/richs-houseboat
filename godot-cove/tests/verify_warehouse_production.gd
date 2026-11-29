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


func exercise() -> void:
	if not "houseboat-production-" in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(Ledger.SAVE):
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var build: Node = game.properties
	var market = game.warehouse_market
	var ledger: Ledger = game.campaign.ledger
	var site := Warehouse.new()
	site.property_id = "test_production"
	site.property_name = "Production test"
	site.price = 350
	site.floor_bounds = Rect2(-16, -9, 32, 18)
	site.sale_position = Vector3(18.5, 0, 7.2)
	game.add_child(site)
	site.position = Vector3(18500, 220, 13800)
	build.register_site(site)
	game.boarded = false
	ledger.set_wallet_cents(100000)
	game.player.global_position = site.to_global(Vector3(14.8, .15, 8.3))
	game.campaign.request(build.ACTION, [site.property_id, "supply", "seed"])
	check(market.market().inventory.is_empty(), "Unowned supply purchase")
	game.player.global_position = site.to_global(site.sale_position)
	check(game.campaign.local_interact(), "Listing is accessible")
	build.purchase.pressed.emit()
	build.close()
	game.player.global_position = site.to_global(Vector3(14.8, .15, 8.3))
	check(game.campaign.local_interact(), "Owned Build Mode opens")
	build.set_aiming(false)
	for supply in ["seed", "soil", "can", "feed", "feed", "feed"]:
		buy(build, supply)
	build.request("place", ["pot", 2, 2, false])
	build.request("place", ["light", 2, 1, false])
	build.request("place", ["packer", 4, 1, false])
	build.select_tile(Vector2i(2, 2))
	build.batch.pressed.emit()
	var planted: Dictionary = build.items().get("2,2", {}).get("plant", {})
	if planted.is_empty():
		push_error("Seed did not plant through Build Mode")
		quit(1)
		return
	var neglected := Production.condition(planted, float(planted.at) + Production.GROWTH)
	check(Production.stage(neglected.growth) < 5 and neglected.health < 90.0, "Neglect slows growth and reduces plant health")
	check(planted.lit and market.market().inventory.seed == 0 and market.market().inventory.soil == 0,
		"Planting consumes its supplies and detects the placed light")
	build.request("reap", "2,2")
	check(build.items()["2,2"].has("plant"), "Early harvest rejected")
	build.water.pressed.emit()
	build.feed.pressed.emit()
	for day in range(1, 4):
		ledger.state.work_minutes += Production.DAY
		build.refresh()
		var plant: Dictionary = build.items()["2,2"].plant
		var condition := Production.condition(plant, ledger.state.work_minutes)
		check(Production.stage(condition.growth) > 0, "Calendar advances the plant stage")
		if day < 3:
			build.water.pressed.emit()
			build.feed.pressed.emit()
		await process_frame
		await process_frame
		var model_key: Array = site.rendered_items["2,2"].key
		check(model_key.back() == Production.stage(condition.growth), "Rendered stage follows the campaign clock")
	check(build.batch.text == "Harvest plant" and not build.batch.disabled, "Plant UI shows readiness")
	await capture("plant")
	build.batch.pressed.emit()
	var inventory: Dictionary = market.market().inventory
	check(not build.items()["2,2"].has("plant") and inventory.get("raw_2", 0) == 3, "Harvest converts one mature plant into graded stock")
	build.select_tile(Vector2i(4, 1))
	build.pack.select(2)
	for i in 3:
		build.pack_button.pressed.emit()
	check(inventory.get("raw_2", -1) == 0 and inventory.get("pack_2", 0) == 3, "Station converts available stock to same-grade packages")
	build.close()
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
	await exercise_network(game, site)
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


func exercise_network(game: Node3D, site: Node3D) -> void:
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
	var feet: Vector3 = game.town_residents.residents[1].feet
	var expected: Vector3 = game.player.global_position - Vector3(3, 0, 0)
	game.town_residents.residents[1].feet = expected
	var day := floori(market.now() / Production.DAY)
	var serial := int(market.market().serial)
	var sale := ["sell", 1, 2, 1, 20, day, 0, serial]
	guest.order.rpc_id(1, market.ACTION, sale)
	check(await until(func() -> bool: return not results.is_empty()), "Host responds to a sale without a nearby pose")
	check(not market.market().customers.has("tyler"), "Host rejects a remote sale without proximity")
	guest.pose.rpc_id(1, expected, 0.0, false, {})
	check(await until(func() -> bool: return host.poses.has(guest.my_id())), "Host receives the guest pose")
	guest.order.rpc_id(1, market.ACTION, ["talk", 1])
	guest.order.rpc_id(1, market.ACTION, ["talk", 1])
	check(await until(func() -> bool:
		return snapshots.back().progression.self.get("resident_phone", {}).get("contacts", {}).has("tyler")),
		"ENet guest discovers a resident through a host-validated conversation")
	check(not campaign.snapshot_for(host.my_id()).progression.self.get("resident_phone", {}).get("contacts", {}).has("tyler"),
		"Resident contacts are private to the acting profile")
	for supply in ["seed", "soil"]:
		guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "supply", supply])
	guest.order.rpc_id(1, game.properties.ACTION, [site.property_id, "plant", "2,2"])
	check(await until(func() -> bool:
		return snapshots.back().properties[site.property_id].items["2,2"].has("plant")),
		"Guest planting commands update the host and replicate the plant checkpoint")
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
