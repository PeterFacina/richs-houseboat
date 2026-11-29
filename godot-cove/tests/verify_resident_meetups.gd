extends SceneTree

const Ledger = preload("res://game_ledger.gd")
const Market = preload("res://warehouse_production.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("exercise")


func check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		push_error(detail)


func exercise() -> void:
	if not "houseboat-meetups-" in OS.get_user_data_dir().to_lower() or FileAccess.file_exists(Ledger.SAVE):
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.boarded = false
	await physics_frame
	var manager = game.resident_messages
	verify_dialogue_pool(manager)
	var sales = game.warehouse_market
	var ledger = game.campaign.ledger
	var town = game.town_residents
	var space: PhysicsDirectSpaceState3D = town.get_world_3d().direct_space_state
	town.prepare(space)
	var index := -1
	for slot in town.residents.size():
		if Market.eligible(slot) and not manager.location(slot).is_empty():
			index = slot
			break
	if index < 0:
		push_error("No eligible resident has a connected meetup stop")
		quit(1)
		return
	var resident = town.residents[index]
	var id: String = Market.CUSTOMERS[index]
	var item_grade := index % Market.GRADES.size()
	var key := Market.unit_key("pack", item_grade)
	var peer: int = game.campaign.crew.my_id()
	game.player.global_position = resident.feet + Vector3(.8, 0, 0)
	game.campaign.request(sales.ACTION, ["talk", index])
	game.campaign.request(sales.ACTION, ["talk", index])
	var phone: Dictionary = manager.phone_for(peer)
	check(phone.get("contacts", {}).size() == 1, "Repeat conversations discover one contact")
	check(game.phone.resident_ui.toast.visible and game.phone.resident_ui.toast_row.get_child(0).texture != null,
		"Discovery displays the rendered portrait in its notification")
	if phone.is_empty():
		quit(1)
		return
	phone.next = manager.clock()
	manager.tick()
	var contact: Dictionary = phone.contacts[id]
	check(contact.thread.is_empty() and game.phone.resident_ui.total_unread() == 0,
		"Newly discovered residents do not send social texts")
	var count := int(phone.serial)
	manager.tick()
	check(int(phone.serial) == count, "The same time slot cannot deliver a duplicate")

	var inventory: Dictionary = sales.market().inventory
	inventory[key] = 6
	var day := floori(manager.clock() / Market.DAY)
	game.campaign.request(sales.ACTION, ["sell", index, item_grade, 1, 12, day, 0, 0])
	check(int(inventory[key]) == 5, "First sale establishes a customer relationship")
	seed(122)
	ledger.state.work_minutes = float(phone.next) + 5.0
	manager.tick()
	var offer_message: Dictionary = {} if contact.thread.is_empty() else contact.thread.back()
	if offer_message.is_empty():
		push_error("Returning customer never sent a meetup request")
		quit(1)
		return
	check(game.phone.resident_ui.total_unread() == 1 and offer_message.text.contains(offer_message.offer.place),
		"One real customer offer creates an unread text with the correct stop")
	var first_id := int(offer_message.id)
	check(not manager.send_message(peer), "Immediate repeat is blocked by cooldown")
	var first_template: String = offer_message.template
	ledger.state.work_minutes = minf(float(contact.next) + 5.0, float(offer_message.offer.deadline) - 1.0)
	contact.next = manager.clock()
	check(not manager.send_message(peer), "Pending offer blocks another request after cooldown")
	game.campaign.request(manager.ACTION, ["decline", id, first_id])
	check(offer_message.offer.status == "declined" and contact.thread.back().template.begins_with("declined:"),
		"Declining records the state and a matching customer response")
	check(manager.send_message(peer), "A returning customer can send a new request when the window clears")
	offer_message = contact.thread.back()
	check(offer_message.template != first_template, "A resident does not immediately reuse a request template")
	game.phone.show_phone()
	game.phone.resident_ui.open_thread(id, "Messages")
	check(game.phone.resident_ui.total_unread() == 0 and game.phone.app_title.text == town.NAMES[index],
		"Opening conversation updates unread state and identifies the resident")
	var offer_id := int(offer_message.id)
	await process_frame
	await process_frame
	check(game.phone.app_title.size.x > 70, "Conversation header leaves space for the resident name")
	await capture("thread")
	game.phone.resident_ui.action("accept", id, offer_id)
	game.phone.resident_ui.action("accept", id, offer_id)
	var active: Dictionary = manager.active()
	check(not active.is_empty() and game.chart.meetup_pin.visible and game.notebook.meetup_summary.visible, "Accepting sets one chart pin")
	if active.is_empty():
		quit(1)
		return
	check(contact.thread[-2].outgoing and contact.thread.back().template.begins_with("accepted:")
		and int(active.id) == offer_id, "Acceptance records the player reply and matching NPC acknowledgement")
	check(game.campaign.snapshot_for(peer).resident_meetup.mine, "Host snapshot identifies the assigned player")
	game.phone.close_phone()
	var initial_feet: Vector3 = resident.feet
	var ready := false
	for frame in 16000:
		town.simulate(resident, .125, space)
		if resident.meetup_waiting:
			ready = true
			break
	check(ready and resident.feet.distance_to(initial_feet) > 1.0 and resident.feet.distance_to(manager.point(active)) < .3,
		"The original resident walks the graph to the stop and waits")
	var cash: int = ledger.wallet_cents()
	var quantity := int(active.quantity)
	var serial := int(sales.market().serial)
	var profile: Dictionary = sales.market().customers[id]
	ledger.state.work_minutes = minf(float(active.deadline) - 1.0, (floorf(manager.clock() / Market.DAY) + 1.0) * Market.DAY + 1.0)
	day = floori(manager.clock() / Market.DAY)
	var payload := ["sell", index, item_grade, quantity, 12, day, int(profile.revision), serial]
	game.campaign.request(sales.ACTION, payload)
	check(ledger.wallet_cents() == cash, "A transaction cannot complete the meetup from the old location")
	game.player.global_position = resident.feet + Vector3(0, 0, .8)
	game.eye.look_at(resident.feet + Vector3.UP)
	check(sales.interact() and sales.grade.selected == item_grade and int(sales.quantity.value) == quantity,
		"The waiting resident opens the existing sales interface with the agreed product")
	sales.asking.value = 12
	sales.confirm.pressed.emit()
	game.campaign.request(sales.ACTION, payload)
	check(ledger.wallet_cents() == cash + quantity * 1200, "The reserved sale commits and pays exactly once")
	check(manager.active().is_empty() and not game.chart.meetup_pin.visible and not game.notebook.meetup_summary.visible and not resident.meetup_waiting,
		"Completing the meetup clears its pin and releases the resident")
	check(offer_message.offer.status == "completed" and contact.thread.back().template.begins_with("completed:"),
		"Completion writes a receipt without changing the conversation history")
	var alternate: Dictionary = offer_message.offer.duplicate()
	alternate.deadline = manager.clock() + Market.DAY
	alternate.status = "offered"
	var cancelled: Dictionary = manager.append(phone, contact, "Can we meet again?", false, alternate)
	game.campaign.request(manager.ACTION, ["accept", id, int(cancelled.id)])
	game.campaign.request(manager.ACTION, ["cancel", id, int(cancelled.id)])
	check(cancelled.offer.status == "cancelled" and manager.active().is_empty() and resident.meetup_node < 0,
		"Cancellation releases the resident and the meetup")
	var expired_offer := alternate.duplicate()
	expired_offer.status = "offered"
	var expired: Dictionary = manager.append(phone, contact, "Are you free tomorrow?", false, expired_offer)
	game.campaign.request(manager.ACTION, ["accept", id, int(expired.id)])
	var saved := Ledger.new()
	check(saved.load_file() and int(saved.state.resident_meetup.get("id", -1)) == int(expired.id),
		"An accepted meetup is saved with its stable message ID")
	ledger.state.work_minutes += Market.DAY + 1.0
	manager.tick()
	check(expired.offer.status == "expired" and contact.thread.any(func(entry: Dictionary) -> bool: return str(entry.get("template", "")).begins_with("expired:")) and manager.active().is_empty() and resident.meetup_node < 0,
		"Expiration clears the meetup and restores routine scheduling")
	var loaded := Ledger.new()
	check(loaded.load_file() and loaded.state.progression.values().any(
		func(record: Dictionary) -> bool: return record.get("resident_phone", {}).get("contacts", {}).has(id)),
		"Contacts and conversation records survive campaign reload")
	print("Resident contacts, texts, graph travel, sale and reload passed: ", failures == 0)
	quit(1 if failures else 0)


func verify_dialogue_pool(manager) -> void:
	var request_lines := {}
	for style: Dictionary in manager.Dialogue.styles.values():
		for line: String in style.request:
			request_lines[line] = true
		for state in ["accepted", "declined", "completed", "expired"]:
			check(style[state].size() > 1, "Each personality has alternate wording for " + state)
	check(request_lines.size() >= 40, "The resource contains at least 40 unique initial customer requests")


func capture(name: String) -> void:
	var out := OS.get_environment("HOUSEBOAT_MEETUP_CAPTURES")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(.45).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
