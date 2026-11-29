extends CanvasLayer

const ACTION := "warehouse_market"
const RESULT := -34
const Production = preload("res://warehouse_production.gd")
const Residents = preload("res://town_residents.gd")
const ThemeKit = preload("res://game_menu_theme.gd")
const XP = preload("res://progression.gd")
const REACH := 4.5

@onready var panel: PanelContainer = $Panel
@onready var content: VBoxContainer = $Panel/Content
var game: Node
var customer_index := -1
var previous_mouse := Input.MOUSE_MODE_CAPTURED
var grade: OptionButton
var quantity: SpinBox
var asking: SpinBox
var summary: Label
var confirm: Button
var quote_day := -1
var quote_revision := -1
var quote_serial := -1


func setup(world: Node) -> void:
	game = world
	panel.theme = ThemeKit.get_theme()
	panel.visibility_changed.connect(func(): $Scrim.visible = panel.visible)
	panel.add_theme_stylebox_override("panel", ThemeKit.box(ThemeKit.CREAM, ThemeKit.GOLD, 16, 20))


func market() -> Dictionary:
	return game.campaign.ledger.state.get("warehouse_trade", {"inventory": {}, "customers": {}, "serial": 0})


func now() -> float:
	return float(game.campaign.ledger.state.work_minutes)


func customer_feet(index: int, authoritative: bool) -> Vector3:
	if not is_instance_valid(game.town_residents):
		return Vector3.INF
	var residents: Array = game.town_residents.residents
	if index < 0 or index >= residents.size():
		return Vector3.INF
	var resident = residents[index]
	if authoritative:
		return resident.feet
	if is_instance_valid(resident.avatar) and resident.avatar.visible:
		return resident.avatar.global_position
	return Vector3.INF


func focus_customer() -> int:
	if not is_instance_valid(game.town_residents) or game.aboard() or game.driving or game.mower.rider != null or game.flying:
		return -1
	var reach := REACH * REACH
	var index := -1
	for i in game.town_residents.residents.size():
		var feet := customer_feet(i, not game.campaign.crew.is_guest())
		var distance: float = game.player.global_position.distance_squared_to(feet)
		if distance < reach and not game.eye.is_position_behind(feet + Vector3.UP):
			reach = distance
			index = i
	return index


func hint() -> String:
	var index := focus_customer()
	return "E  Talk to %s" % Residents.NAMES[index] if index >= 0 else ""


func interact() -> bool:
	var index := focus_customer()
	if index < 0:
		return false
	customer_index = index
	previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	reset_content()
	content.add_child(ThemeKit.text(Residents.NAMES[index], 26, ThemeKit.NAVY, true))
	add_button("Interested in buying something?", open_offer, &"MainAction")
	add_button("Leave", close)
	panel.show()
	game.campaign.request(ACTION, ["talk", index])
	var meetup: Dictionary = game.resident_messages.own_meetup()
	if int(meetup.get("index", -1)) == index and customer_feet(index, not game.campaign.crew.is_guest()).distance_to(game.resident_messages.point(meetup)) <= 2.0:
		open_offer()
	return true


func reset_content() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()


func add_button(title: String, callback: Callable, style: StringName = &"Button") -> Button:
	var button := ThemeKit.button(title, style, "", 38)
	content.add_child(button)
	button.pressed.connect(callback)
	return button


func report(message: String) -> void:
	game.notify_angling(message, 3.5)
	game.phone.refresh_customer_orders()
	if message.begins_with("Sold "):
		game.properties.play_production_feedback(true)
		var feet := customer_feet(customer_index, not game.campaign.crew.is_guest())
		if feet.is_finite() and feet.distance_squared_to(game.player.global_position) <= REACH * REACH:
			var effect: Node3D = game.properties.ACTION_EFFECT.instantiate()
			game.add_child(effect)
			effect.global_position = game.player.global_position.lerp(feet, .55) + Vector3.UP
			game.properties.animate_transfer(effect, "Sale", true)


func close() -> void:
	if not panel.visible:
		return
	panel.hide()
	Input.mouse_mode = previous_mouse
	game.campaign.request(ACTION, ["leave", customer_index])


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open_offer() -> void:
	reset_content()
	content.add_child(ThemeKit.text(Residents.NAMES[customer_index], 26, ThemeKit.NAVY, true))
	if not Production.eligible(customer_index):
		content.add_child(ThemeKit.text("No, thanks. I'm just out for a walk.", 17))
		add_button("Leave", close)
		return
	grade = OptionButton.new()
	for name: String in Production.GRADES:
		grade.add_item("%s cannabis" % name)
	content.add_child(grade)
	quantity = input_amount("Quantity", 4)
	asking = input_amount("Asking price per unit ($)", 40)
	summary = ThemeKit.text("", 15, ThemeKit.MUTED)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(summary)
	confirm = add_button("Confirm sale", submit, &"MainAction")
	add_button("Cancel", close)
	var data := market()
	for i in Production.GRADES.size():
		if int(data.inventory.get(Production.unit_key("pack", i), 0)) > 0:
			grade.select(i)
			break
	var meetup: Dictionary = game.resident_messages.own_meetup()
	if int(meetup.get("index", -1)) == customer_index:
		grade.select(int(meetup.grade))
		quantity.set_value_no_signal(int(meetup.quantity))
	grade.item_selected.connect(func(_index: int): refresh_offer(true))
	quantity.value_changed.connect(func(_value: float): refresh_offer())
	asking.value_changed.connect(func(_value: float): refresh_offer())
	refresh_offer(true)


func input_amount(title: String, maximum: int) -> SpinBox:
	var row := HBoxContainer.new()
	var label := ThemeKit.text(title, 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var field := SpinBox.new()
	field.min_value = 1
	field.max_value = maximum
	field.step = 1
	row.add_child(field)
	content.add_child(row)
	return field


func refresh_offer(reset_price := false) -> void:
	var data := market()
	var profile := Production.customer(data, Production.CUSTOMERS[customer_index])
	var proposal := Production.offer(customer_index, grade.selected, now(), profile,
		game.campaign.skill_effect(game.campaign.crew.my_id(), "local_trader"))
	quote_day = proposal.day
	quote_revision = int(profile.get("revision", 0))
	quote_serial = int(data.serial)
	if reset_price:
		asking.set_value_no_signal(maxi(1, mini(int(proposal.price), floori(float(proposal.budget) / quantity.value))))
	var available := int(data.inventory.get(Production.unit_key("pack", grade.selected), 0))
	var order: Dictionary = profile.get("order", {})
	var meetup: Dictionary = game.resident_messages.own_meetup()
	var delivery := order_matches(order, grade.selected, int(quantity.value), now()) or (int(meetup.get("index", -1)) == customer_index and int(meetup.grade) == grade.selected and int(meetup.quantity) == int(quantity.value))
	var limit := int(proposal.price) + (2 if delivery else 0)
	summary.text = "%d packaged available  ·  %d wanted\nOffer up to $%d each  ·  $%d budget" % [
		available, proposal.limit, limit, proposal.budget]
	if delivery:
		summary.text += "\nFulfills the accepted delivery."
	confirm.disabled = quantity.value > mini(available, proposal.limit) or asking.value > limit \
		or quantity.value * asking.value > proposal.budget


func submit() -> void:
	confirm.disabled = true
	game.campaign.request(ACTION, ["sell", customer_index, grade.selected, int(quantity.value),
		int(asking.value), quote_day, quote_revision, quote_serial])
	close()


static func order_matches(order: Dictionary, product: int, count: int, clock: float) -> bool:
	return bool(order.get("accepted", false)) and float(order.get("deadline", 0.0)) >= clock \
		and int(order.get("grade", -1)) == product and int(order.get("quantity", 0)) == count


func conversation(peer: int, index: int, begin: bool) -> void:
	var feet := customer_feet(index, true)
	if not feet.is_finite():
		return
	var resident = game.town_residents.residents[index]
	if not begin:
		if resident.conversation_peer == peer:
			resident.conversation_until = 0
		return
	var actor: Dictionary = game.campaign.actor(peer)
	var tick := Time.get_ticks_msec()
	if actor.is_empty() or actor.onboard or feet.distance_squared_to(actor.at) > REACH * REACH:
		return
	if resident.conversation_until <= tick or resident.conversation_peer == peer:
		resident.conversation_peer = peer
		resident.conversation_until = tick + 25000
	game.resident_messages.discover(peer, index)


func perform(peer: int, payload: Variant) -> void:
	if game.campaign.crew.is_guest() or not payload is Array or payload.size() < 2 \
			or not payload[0] is String or not payload[1] is int:
		return
	var index: int = payload[1]
	if payload.size() == 2 and payload[0] in ["talk", "leave"]:
		conversation(peer, index, payload[0] == "talk")
		return
	if not Production.eligible(index):
		return
	var data := market()
	var id: String = Production.CUSTOMERS[index]
	var profile := Production.customer(data, id).duplicate(true)
	if payload[0] == "accept" and payload.size() == 3 and payload[2] is int:
		var order: Dictionary = profile.get("order", {})
		if not game.resident_messages.active().is_empty() or int(order.get("id", -1)) != payload[2] or bool(order.get("accepted", false)) \
				or now() > float(order.get("deadline", 0.0)):
			game.campaign.tell(peer, "This delivery offer is no longer open.", RESULT)
			return
		order.accepted = true
		profile.revision = int(profile.get("revision", 0)) + 1
		data.customers[id] = profile
		game.campaign.changed()
		game.campaign.tell(peer, "Delivery accepted. Meet %s before the deadline." % Residents.NAMES[index], RESULT)
		return
	if payload[0] != "sell" or payload.size() != 8:
		return
	for i in range(2, payload.size()):
		if not payload[i] is int:
			return
	var actor: Dictionary = game.campaign.actor(peer)
	var feet := customer_feet(index, true)
	if actor.is_empty() or actor.get("onboard", true) or not feet.is_finite() \
			or feet.distance_squared_to(actor.at) > REACH * REACH:
		game.campaign.tell(peer, "Move closer to the customer.", RESULT)
		return
	var product: int = payload[2]
	var count: int = payload[3]
	var price: int = payload[4]
	if product < 0 or product >= Production.GRADES.size() or count < 1 or count > 4 or price < 1 or price > 40:
		return
	if not game.resident_messages.sale_allowed(peer, index, product, count):
		game.campaign.tell(peer, "Complete the agreed sale at the meetup location.", RESULT)
		return
	var clock := now()
	var offer := Production.offer(index, product, clock, profile, game.campaign.skill_effect(peer, "local_trader"))
	var stock_key := Production.unit_key("pack", product)
	var order: Dictionary = profile.get("order", {})
	var meetup: Dictionary = game.resident_messages.active()
	var meetup_sale := int(meetup.get("index", -1)) == index
	var delivery := meetup_sale or order_matches(order, product, count, clock)
	var maximum := int(offer.price) + (2 if delivery else 0)
	var total := price * count
	if payload[5] != offer.day or payload[6] != int(profile.get("revision", 0)) or payload[7] != int(data.serial) \
			or count > int(data.inventory.get(stock_key, 0)) or count > offer.limit \
			or price > maximum or total > offer.budget:
		game.campaign.tell(peer, "Offer changed. Talk to the customer again.", RESULT)
		return
	Production.adjust(data.inventory, stock_key, -count)
	data.serial = int(data.serial) + 1
	var price_penalty := maxi(0, price - Production.PRICES[product] - 1)
	var quality_bonus := 5 if product == index % Production.GRADES.size() else -2
	profile.satisfaction = clampi(int(profile.get("satisfaction", 50)) + quality_bonus - price_penalty + (6 if delivery else 0), 0, 100)
	profile.bought = int(offer.count) + count
	profile.spent = int(offer.spent) + total
	profile.day = offer.day
	profile.revision = int(profile.get("revision", 0)) + 1
	profile.sales = int(profile.get("sales", 0)) + 1
	profile.loyalty = clampi(int(profile.get("loyalty", 0)) + (2 if delivery else 1) - int(price_penalty > 2), 0, 10)
	var history: Array = profile.get("history", [])
	history.push_front({"grade": product, "quantity": count, "total": total, "day": offer.day, "delivery": delivery})
	if history.size() > 6:
		history.pop_back()
	profile.history = history
	if meetup_sale:
		game.resident_messages.finish("completed")
	elif delivery:
		profile.erase("order")
	elif (order.is_empty() or clock > float(order.deadline)) and profile.sales % 2 == 0 and profile.satisfaction >= 40:
		profile.order = {"id": int(data.serial), "grade": index % Production.GRADES.size(),
			"quantity": randi_range(1, 2), "deadline": clock + Production.DAY * 1.5, "accepted": false}
	data.customers[id] = profile
	var ledger = game.campaign.ledger
	ledger.set_wallet_cents(ledger.wallet_cents() + total * 100)
	XP.award(game.campaign.progression_for(peer), "warehouse_sale", "warehouse:%d" % int(data.serial))
	game.campaign.changed()
	game.campaign.tell(peer, "Sold %d units to %s for $%d." % [count, Residents.NAMES[index], total], RESULT)
