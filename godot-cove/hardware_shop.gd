extends CanvasLayer

const ThemeKit = preload("res://game_menu_theme.gd")
const Site = preload("res://deep_river_hardware.gd")
const Warehouse = preload("res://warehouse_property.gd")
const Production = preload("res://warehouse_production.gd")
const ACTION := "hardware_purchase"
const RESULT := -42
const MATERIAL_BUNDLES := {"wood": ["Timber bundle", 10, 10], "parts": ["Hardware pack", 10, 5]}
const CATALOG := {
	"can": ["Lawn & garden", "A reusable watering can for garden maintenance.", 1],
	"soil": ["Lawn & garden", "A bag of potting soil for planters.", 99],
	"feed": ["Lawn & garden", "Plant feed for garden maintenance.", 99],
	"crate": ["Storage", "A sturdy utility crate. Place it from the warehouse catalog.", 20],
	"rack": ["Storage", "A steel storage rack. Place it from the warehouse catalog.", 20],
	"bench": ["Workshop", "A worktable with a timber top. Place it from the warehouse catalog.", 20],
	"wood": ["Building supplies", "Ten timber units for existing construction projects.", 999],
	"parts": ["Building supplies", "Five general parts for existing work orders.", 999],
}

var game: Node
var panel := Control.new()
var products: VBoxContainer
var category: OptionButton
var summary: Label
var status: Label
var checkout: Button
var reset: Button
var add_buttons := {}
var remove_buttons := {}
var confirmation := ConfirmationDialog.new()
var cart := {}
var pending := false
var displayed_wallet := -1
var displayed_open := false
var old_mouse := Input.MOUSE_MODE_CAPTURED


static func is_open(minutes: float) -> bool:
	return fposmod(minutes, 1440.0) >= 360.0


static func product_name(id: String) -> String:
	if MATERIAL_BUNDLES.has(id):
		return str(MATERIAL_BUNDLES[id][0])
	return str(Warehouse.GOODS[id].name) if Warehouse.GOODS.has(id) else str(Production.SUPPLIES[id][0])


static func cost(id: String) -> int:
	if MATERIAL_BUNDLES.has(id):
		return int(MATERIAL_BUNDLES[id][1])
	return int(Warehouse.GOODS[id].cost) if Warehouse.GOODS.has(id) else int(Production.SUPPLIES[id][1])


func setup(world: Node) -> void:
	game = world
	var site: Node3D = game.river.hardware
	for id: String in site.display_labels:
		site.display_labels[id].text = "%s  $%d" % [product_name(id), cost(id)]
	game.campaign.crew.hardware_checked_out.connect(play_checkout)
	layer = 10
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.theme = ThemeKit.get_theme()
	var shade := ColorRect.new()
	shade.color = Color("#14202bbb")
	panel.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeKit.box(ThemeKit.CREAM, Color("#a92f36"), 13, 18))
	card.custom_minimum_size = Vector2(770, 475)
	center.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	card.add_child(stack)
	var bar := HBoxContainer.new()
	stack.add_child(bar)
	var heading := ThemeKit.text("HOME HARDWARE", 34, Color("#a92f36"), true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(heading)
	var close_button := ThemeKit.button("Close", &"Button", "back")
	close_button.pressed.connect(close)
	bar.add_child(close_button)
	stack.add_child(ThemeKit.text("Building Centre  ·  " + Site.HOURS, 17, ThemeKit.NAVY, true))
	category = OptionButton.new()
	for entry in ["All departments", "Lawn & garden", "Storage", "Workshop", "Building supplies"]:
		category.add_item(entry)
	category.item_selected.connect(func(_index: int): rebuild_products())
	stack.add_child(category)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	stack.add_child(split)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(490, 288)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	products = VBoxContainer.new()
	products.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(products)
	var aside := VBoxContainer.new()
	aside.custom_minimum_size.x = 205
	split.add_child(aside)
	aside.add_child(ThemeKit.text("Your cart", 23, ThemeKit.NAVY, true))
	summary = ThemeKit.text("", 16, ThemeKit.NAVY)
	summary.custom_minimum_size.x = 205
	summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	aside.add_child(summary)
	reset = ThemeKit.button("Clear cart")
	reset.pressed.connect(clear_cart)
	aside.add_child(reset)
	checkout = ThemeKit.button("Review purchase", &"MainAction")
	checkout.pressed.connect(review)
	aside.add_child(checkout)
	status = ThemeKit.text("", 16, ThemeKit.NAVY)
	stack.add_child(status)
	confirmation.title = "Confirm purchase"
	confirmation.ok_button_text = "Buy items"
	ThemeKit.style_confirmation(confirmation)
	confirmation.confirmed.connect(submit)
	panel.add_child(confirmation)
	panel.hide()


func rebuild_products() -> void:
	add_buttons.clear()
	remove_buttons.clear()
	for item in products.get_children():
		products.remove_child(item)
		item.queue_free()
	for id: String in CATALOG:
		if category.selected > 0 and CATALOG[id][0] != category.get_item_text(category.selected):
			continue
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 72
		products.add_child(row)
		var portrait := ProductIcon.new()
		portrait.kind = id
		row.add_child(portrait)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		details.add_child(ThemeKit.text("%s  ·  $%d" % [product_name(id), cost(id)], 19, ThemeKit.NAVY, true))
		var caption := ThemeKit.text(CATALOG[id][1], 15, ThemeKit.NAVY)
		caption.custom_minimum_size.x = 240
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(caption)
		var quantity := SpinBox.new()
		quantity.min_value = 1.0
		quantity.max_value = minf(20.0, CATALOG[id][2])
		quantity.custom_minimum_size.x = 63
		row.add_child(quantity)
		var actions := VBoxContainer.new()
		row.add_child(actions)
		var add := ThemeKit.button("Add", &"Button", "", 32)
		add.pressed.connect(add_items.bind(id, quantity))
		actions.add_child(add)
		add_buttons[id] = add
		var remove := ThemeKit.button("Remove", &"Button", "", 32)
		remove.tooltip_text = "Remove the selected quantity from your cart."
		remove.pressed.connect(remove_items.bind(id, quantity))
		actions.add_child(remove)
		remove_buttons[id] = remove
	refresh()


func add_items(id: String, quantity: SpinBox) -> void:
	if pending:
		return
	if not add_quantity(id, int(quantity.value)):
		status.text = "That item is already at its limit."
	else:
		status.text = ""
	refresh()


func add_quantity(id: String, quantity: int) -> bool:
	if pending:
		return false
	var limit := quantity_limit(id)
	var current := int(cart.get(id, 0))
	if current >= limit:
		return false
	cart[id] = mini(limit, current + quantity)
	return true


func remove_items(id: String, quantity: SpinBox) -> void:
	if pending or not cart.has(id):
		return
	var remaining := int(cart[id]) - int(quantity.value)
	if remaining > 0:
		cart[id] = remaining
	else:
		cart.erase(id)
	status.text = ""
	refresh()


func clear_cart() -> void:
	if pending:
		return
	cart.clear()
	status.text = ""
	refresh()


func inventory() -> Dictionary:
	return game.campaign.ledger.state.warehouse_trade.inventory


func quantity_limit(id: String) -> int:
	if MATERIAL_BUNDLES.has(id):
		var current := int(game.campaign.ledger.state.get(id, 0))
		return clampi(floori(float(int(CATALOG[id][2]) - current) / int(MATERIAL_BUNDLES[id][2])), 0, 20)
	return clampi(int(CATALOG[id][2]) - int(inventory().get(id, 0)), 0, 20)


func total() -> int:
	var cents := 0
	for id: String in cart:
		cents += cost(id) * 100 * int(cart[id])
	return cents


func refresh() -> void:
	var lines := PackedStringArray()
	for id: String in cart:
		lines.append("%d × %s" % [cart[id], product_name(id)])
	if lines.is_empty():
		lines.append("Your cart is empty.")
	var wallet: int = game.campaign.ledger.wallet_cents()
	summary.text = "\n".join(lines) + "\n\nTotal  $%.2f\nAvailable  $%.2f" % [total() / 100.0, wallet / 100.0]
	displayed_wallet = wallet
	displayed_open = open_now()
	for id: String in add_buttons:
		add_buttons[id].disabled = pending
		remove_buttons[id].disabled = pending or not cart.has(id)
	reset.disabled = pending or cart.is_empty()
	checkout.disabled = pending or cart.is_empty() or total() > wallet or not displayed_open


func advance() -> void:
	if not panel.visible:
		return
	if not eligible(game.player.global_position):
		close()
	elif displayed_open != open_now() or displayed_wallet != game.campaign.ledger.wallet_cents():
		if not open_now():
			confirmation.hide()
			status.text = "The store has closed. Come back during opening hours."
		refresh()


func open_now() -> bool:
	return is_open(float(game.campaign.ledger.state.work_minutes))


func eligible(at: Vector3) -> bool:
	var local: Vector3 = game.river.hardware.to_local(at)
	return absf(local.x - Site.CHECKOUT.x) < 3.5 and local.z > -29.95 and local.z < -24.65 and absf(local.y) < 1.0


func focused() -> bool:
	var at: Vector3 = game.player.global_position
	var site: Node3D = game.river.hardware
	var lane: int = site.cashier_lane(at)
	return game.hands_available() and eligible(at) and game.campaign.aiming(
		site.to_global(Site.CASHIER_POSITIONS[lane] + Vector3.UP * 1.57), 6.0, .64)


func cashier_name(at: Vector3) -> String:
	return Site.CASHIER_NAMES[game.river.hardware.cashier_lane(at)]


func play_checkout(lane: int, minute: float) -> void:
	game.river.hardware.play_checkout(lane, minute)


func shelf_focus() -> String:
	if not game.hands_available():
		return ""
	var site: Node3D = game.river.hardware
	var eye: Camera3D = game.eye
	var local: Vector3 = site.to_local(eye.global_position)
	if absf(local.x) > 5.0 or local.z < -8.0 or local.z > 14.0 or local.y > 3.0 or local.y < 0.0:
		return ""
	var best := .91
	var focused_id := ""
	for entry: Array in Site.DISPLAYS:
		var center: Vector3 = entry[0]
		var face: int = entry[1]
		if (local.x - center.x) * face < .55:
			continue
		var point: Vector3 = site.to_global(center + Vector3(face * .57, .10, 0.0))
		var dot := eye.global_position.direction_to(point).dot(-eye.global_basis.z)
		if dot > best and game.campaign.aiming(point, 2.35, .91):
			best = dot
			focused_id = entry[2]
	return focused_id


func employee_focus() -> Node3D:
	if not game.hands_available() or not open_now():
		return null
	for employee: Node3D in game.river.hardware.employees:
		if employee.visible and game.campaign.aiming(employee.avatar.global_position + Vector3.UP * 1.42, 2.4, .91):
			return employee
	return null


func hint() -> String:
	var id := shelf_focus()
	if not id.is_empty():
		if not open_now():
			return "Home Hardware is closed"
		return "%s  Add %s ($%d)  ·  %d in cart" % [
			game.properties.interact_key(), product_name(id), cost(id), cart.get(id, 0)]
	var employee := employee_focus()
	if employee != null:
		return "%s  Talk to %s" % [game.properties.interact_key(), employee.display_name]
	if not focused():
		return ""
	return "%s  Shop with %s" % [game.properties.interact_key(), cashier_name(game.player.global_position)] if open_now() else "Home Hardware is closed"


func interact() -> bool:
	var id := shelf_focus()
	if not id.is_empty():
		if not open_now():
			report("Closed. " + Site.HOURS + ".")
		elif pending:
			game.notify_angling("Waiting for checkout.", 2.0)
		elif add_quantity(id, 1):
			game.notify_angling("%s added · %d in cart" % [product_name(id), cart[id]], 2.0)
		else:
			game.notify_angling("That item is already at its limit.", 2.0)
		return true
	var employee := employee_focus()
	if employee != null:
		game.notify_angling("%s: %s" % [employee.display_name, employee.dialogue], 5.0)
		return true
	if not focused():
		return false
	if not open_now():
		report("Closed. " + Site.HOURS + ".")
		return true
	old_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pending = false
	status.text = "%s: Hi there! What can I get for you?" % cashier_name(game.player.global_position)
	panel.show()
	rebuild_products()
	category.grab_focus()
	return true


func close() -> void:
	confirmation.hide()
	panel.hide()
	Input.mouse_mode = old_mouse


func review() -> void:
	refresh()
	if checkout.disabled:
		return
	confirmation.dialog_text = "Buy the items in your cart for $%.2f?" % (total() / 100.0)
	confirmation.popup_centered()
	confirmation.get_cancel_button().grab_focus()


func submit() -> void:
	if pending or cart.is_empty():
		return
	pending = true
	refresh()
	game.campaign.request(ACTION, cart.duplicate())


func report(message: String) -> void:
	pending = false
	if message.begins_with("Purchased"):
		cart.clear()
	if panel.visible:
		status.text = message
		refresh()
	else:
		game.notify_angling(message, 3.5)


func perform(peer: int, request: Variant) -> void:
	var campaign = game.campaign
	if campaign.crew.is_guest():
		return
	var person: Dictionary = campaign.actor(peer)
	if person.is_empty() or person.get("onboard", true) or not eligible(person.at) or game.marina_cars.drivers.has(peer):
		campaign.tell(peer, "Go to the checkout counter to purchase.", RESULT)
		return
	if not open_now():
		campaign.tell(peer, "The store is closed.", RESULT)
		return
	if not request is Dictionary or request.is_empty() or request.size() > CATALOG.size():
		campaign.tell(peer, "The cart is empty or invalid.", RESULT)
		return
	var stock := inventory()
	var cents := 0
	for id: Variant in request:
		var quantity: Variant = request[id]
		if not id is String or not CATALOG.has(id) or not quantity is int or quantity < 1 or quantity > 20:
			campaign.tell(peer, "The cart contains an invalid item or quantity.", RESULT)
			return
		if quantity > quantity_limit(id):
			campaign.tell(peer, "A shared inventory limit changed. Review your cart.", RESULT)
			return
		cents += cost(id) * 100 * quantity
	var available: int = campaign.ledger.wallet_cents()
	if available < cents:
		campaign.tell(peer, "Available funds changed. Review your cart.", RESULT)
		return
	for id: String in request:
		if MATERIAL_BUNDLES.has(id):
			campaign.ledger.state[id] = int(campaign.ledger.state.get(id, 0)) + int(request[id]) * int(MATERIAL_BUNDLES[id][2])
		else:
			Production.adjust(stock, id, int(request[id]))
	campaign.ledger.set_wallet_cents(available - cents)
	campaign.changed()
	var lane: int = game.river.hardware.cashier_lane(person.at)
	var minute: float = campaign.ledger.state.work_minutes
	play_checkout(lane, minute)
	if campaign.crew.mode == "host":
		campaign.crew.hardware_checkout.rpc(lane, minute)
	campaign.tell(peer, "Purchased items for $%.2f.\n%s: You’re all set. Thanks for stopping in!" %
		[cents / 100.0, Site.CASHIER_NAMES[lane]], RESULT)


class ProductIcon extends Control:
	var kind := ""

	func _init() -> void:
		custom_minimum_size = Vector2(56, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(2, 6, 48, 48), Color("#dfdfd3"))
		var wood := Color("#ad895f")
		var metal := Color("#4a5a58")
		match kind:
			"can":
				draw_rect(Rect2(13, 23, 23, 18), Color("#438074"))
				draw_arc(Vector2(19, 24), 8, PI, TAU, 14, metal, 2.5, true)
				draw_line(Vector2(32, 32), Vector2(45, 20), metal, 4.0, true)
			"feed", "soil":
				draw_colored_polygon(PackedVector2Array([Vector2(15, 16), Vector2(36, 16), Vector2(40, 44), Vector2(12, 44)]), wood)
				draw_rect(Rect2(17, 25, 18, 11), Color("#658159") if kind == "feed" else Color("#69513c"))
			"wood":
				for i in 3:
					draw_rect(Rect2(10 + i * 4, 36 - i * 6, 31, 4), wood.lightened(i * .10))
			"parts":
				for i in 3:
					draw_circle(Vector2(16 + i * 11, 32 - i * 3), 5.0, metal, false, 2.5, true)
			"crate":
				draw_rect(Rect2(12, 22, 29, 19), wood)
				for y in [27, 32, 37]:
					draw_line(Vector2(13, y), Vector2(40, y), metal, .8)
			"bench", "rack":
				for x in [12, 40]:
					draw_rect(Rect2(x, 17, 3, 28), metal)
				for y in ([19, 29, 39] if kind == "rack" else [24]):
					draw_rect(Rect2(11, y, 33, 4), wood)
