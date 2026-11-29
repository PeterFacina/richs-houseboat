extends CanvasLayer

const Warehouse = preload("res://warehouse_property.gd")
const ThemeKit = preload("res://game_menu_theme.gd")
const FloorOverlay = preload("res://property_floor_overlay.gd")
const ACTION := "warehouse"
const RESULT := -40
const PLANT_REACH := 2.8
const PHYSICAL_ACTIONS := {"plant": "seed", "prepare": "feed", "water": "can", "feed": "feed", "reap": "", "pack": ""}
var equipped_tools := {}
const GRID_COLOR := Color("#25373e")
const EMPTY_COLOR := Color("#344950")
const READY_COLOR := Color("#537b53")
const SELECT_COLOR := Color("#83623d")
const BLOCKED_COLOR := Color("#8b5146")

var game: Node
var property: Node3D
var sites := {}
var title: Label
var grid: GridContainer
var move: Button
var moving := ""
var aiming := false
var aim_help: Label
var reticle := ColorRect.new()
var resume_aim: Button
var hud_before_build := true
var panel := PanelContainer.new()
var wallet: Label
var description: Label
var status: Label
var stock_label: Label
var cells: Array[Button] = []
var catalog := OptionButton.new()
var purchase: Button
var rotate: Button
var place: Button
var remove: Button
var removal_dialog := ConfirmationDialog.new()
var pending_removal_id := ""
var pending_removal: Dictionary = {}
var batch: Button
var sell: Button
const Production = preload("res://warehouse_production.gd")
const XP = preload("res://progression.gd")
var supplies: OptionButton
var buy_supply: Button
var condition_text: Label
var last_visual_minute := -1
const CARE_SOUND = preload("res://deep_river/marina_fuel/click.wav")
const ACTION_EFFECT = preload("res://warehouse_action_effect.tscn")
const PlantTools = preload("res://warehouse_hand_tools.gd")
var tool_view: Node3D
var tool_hands: Array[Node3D] = []
var tool_sleeves: Array[Node3D] = []
var tool_models := {}
var action_age := 1.0
var active_action := ""
var held_tool := ""
var equip_weight := 0.0
var action_cooldowns := {}
var focus_marker: MeshInstance3D
var tool_sounds := {}
var production_sound := AudioStreamPlayer.new()
const COMPLETE_SOUND = preload("res://deep_river/marina_fuel/ding.wav")
var layout_area: VBoxContainer
var selection := Vector2i(-1, -1)
var turned := false
var previous_mouse := Input.MOUSE_MODE_CAPTURED
var known_state: Dictionary
var last_minute := -1
var build_prompt: Label


func setup(game_world: Node) -> void:
	game = game_world
	game.campaign.crew.member_left.connect(func(peer: int):
		equipped_tools.erase(peer)
		action_cooldowns.erase(peer))
	game.campaign.crew.stopped.connect(func():
		equipped_tools.clear()
		action_cooldowns.clear()
		if game.Backpack.WAREHOUSE_GEAR.has(game.backpack.equipped):
			game.equip_gear(game.Backpack.NONE))
	game.campaign.crew.warehouse_acted.connect(show_plant_action)
	tool_view = Node3D.new()
	game.eye.add_child(tool_view)
	tool_view.hide()
	for tool: String in ["can", "feed", "seed", "packet"]:
		tool_models[tool] = PlantTools.build(tool_view, tool)
		if tool in ["can", "feed"]:
			tool_sounds[tool] = PlantTools.pour_sound(tool == "can")
	for side: float in [-1.0, 1.0]:
		tool_hands.append(PlantTools.Hands.build(tool_view, side, false, "hold"))
		tool_sleeves.append(PlantTools.sleeve(tool_view))
	layer = 8
	focus_marker = PlantTools.target_marker()
	game.add_child(focus_marker)
	focus_marker.hide()
	add_child(production_sound)
	production_sound.volume_db = -12.0
	add_child(panel)
	panel.hide()
	build_panel()
	build_prompt = ThemeKit.text("", 16, ThemeKit.PAPER, true)
	add_child(build_prompt)
	build_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_prompt.add_theme_color_override("font_shadow_color", Color.BLACK)
	build_prompt.add_theme_constant_override("shadow_offset_y", 2)
	build_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	build_prompt.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	build_prompt.offset_right = -24
	build_prompt.offset_top = -48
	build_prompt.hide()
	aim_help = ThemeKit.text("", 17, ThemeKit.PAPER, true)
	add_child(aim_help)
	aim_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_help.add_theme_stylebox_override("normal", ThemeKit.box(ThemeKit.NAVY, ThemeKit.GOLD, 8, 12))
	aim_help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	aim_help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	aim_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	aim_help.offset_bottom = -33
	add_child(reticle)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.color = ThemeKit.PAPER
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -2
	reticle.offset_top = -2
	reticle.offset_right = 2
	reticle.offset_bottom = 2
	reticle.hide()
	aim_help.hide()


func register_site(site: Node3D) -> void:
	if site.property_id.is_empty() or sites.has(site.property_id):
		return
	sites[site.property_id] = site
	site.overlay = FloorOverlay.new()
	site.add_child(site.overlay)
	site.overlay.setup(site, site.grid_size, Warehouse.CELL)
	site.sync(state_for(site))


func build_panel() -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_right = -16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.theme = ThemeKit.get_theme()
	panel.add_theme_stylebox_override("panel", ThemeKit.box(ThemeKit.CREAM, ThemeKit.GOLD, 14, 20))
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 8)
	panel.add_child(contents)
	var header := HBoxContainer.new()
	contents.add_child(header)
	title = ThemeKit.text("", 25, ThemeKit.NAVY, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(action_button("Close [Esc]", close))
	wallet = ThemeKit.text("", 16, ThemeKit.MUTED)
	contents.add_child(wallet)
	resume_aim = action_button("Resume aiming [Tab]", func(): set_aiming(true); refresh(), &"MainAction")
	contents.add_child(resume_aim)
	description = ThemeKit.text("", 16)
	contents.add_child(description)
	purchase = action_button("Buy warehouse", func(): request("buy"), &"MainAction")
	contents.add_child(purchase)
	layout_area = VBoxContainer.new()
	layout_area.add_theme_constant_override("separation", 8)
	contents.add_child(layout_area)

	var tools_bar := HBoxContainer.new()
	layout_area.add_child(tools_bar)
	catalog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for type: String in Warehouse.GOODS:
		var item: Dictionary = Warehouse.GOODS[type]
		catalog.add_item("%s  /  $%d" % [item.name, item.cost])
		catalog.set_item_metadata(catalog.item_count - 1, type)
	catalog.item_selected.connect(func(_index: int): refresh())
	tools_bar.add_child(catalog)
	rotate = action_button("Rotate 90°", func(): turned = not turned; refresh())
	tools_bar.add_child(rotate)
	place = action_button("Buy & place", place_selected, &"MainAction")
	tools_bar.add_child(place)

	layout_area.add_child(ThemeKit.text("Back wall", 13, ThemeKit.MUTED, true))
	grid = GridContainer.new()
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	layout_area.add_child(grid)
	layout_area.add_child(ThemeKit.text("Front wall", 13, ThemeKit.MUTED, true))
	var bottom := HBoxContainer.new()
	layout_area.add_child(bottom)
	batch = action_button("", operate_batch, &"MainAction")
	bottom.add_child(batch)
	move = action_button("Move", start_move)
	bottom.add_child(move)
	remove = action_button("Remove", ask_to_remove)
	bottom.add_child(remove)
	removal_dialog.title = "Remove equipment"
	removal_dialog.ok_button_text = "Remove"
	ThemeKit.style_confirmation(removal_dialog)
	removal_dialog.confirmed.connect(confirm_removal)
	panel.add_child(removal_dialog)
	stock_label = ThemeKit.text("", 15, ThemeKit.MUTED)
	stock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(stock_label)
	sell = action_button("Sell stock", func(): request("sell", int(state().get("stock", 0))))
	bottom.add_child(sell)
	build_production_controls()
	status = ThemeKit.text("", 15, ThemeKit.MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 520
	contents.add_child(status)


func build_production_controls() -> void:
	var shop := HBoxContainer.new()
	layout_area.add_child(shop)
	supplies = OptionButton.new()
	supplies.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id: String in Production.SUPPLIES:
		var entry: Array = Production.SUPPLIES[id]
		supplies.add_item("%s  /  $%d" % [entry[0], entry[1]])
		supplies.set_item_metadata(supplies.item_count - 1, id)
	shop.add_child(supplies)
	buy_supply = action_button("Buy supply", func(): request("supply", supplies.get_selected_metadata()))
	shop.add_child(buy_supply)
	supplies.item_selected.connect(func(_index: int): refresh())
	condition_text = ThemeKit.text("", 15, ThemeKit.NAVY, true)
	layout_area.add_child(condition_text)


func refresh_production() -> void:
	var inventory: Dictionary = game.campaign.ledger.state.warehouse_trade.inventory
	var supply: String = supplies.get_selected_metadata()
	buy_supply.disabled = available_money() < int(Production.SUPPLIES[supply][1]) * 100 or int(inventory.get(supply, 0)) >= (1 if supply == "can" else 99)
	condition_text.text = "Supplies    Seeds %d   ·   Soil %d   ·   Watering can %d   ·   Fertilizer %d" % [
		inventory.get("seed", 0), inventory.get("soil", 0), inventory.get("can", 0), inventory.get("feed", 0)]


func build_grid(size: Vector2i) -> void:
	for button in cells:
		grid.remove_child(button)
		button.queue_free()
	cells.clear()
	grid.columns = size.x
	for z in size.y:
		for x in size.x:
			var tile := Vector2i(x, z)
			var button := Button.new()
			button.custom_minimum_size = Vector2(34, 32)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", 12)
			button.add_theme_color_override("font_color", ThemeKit.PAPER)
			button.add_theme_color_override("font_hover_color", ThemeKit.PAPER)
			button.add_theme_color_override("font_pressed_color", ThemeKit.PAPER)
			button.add_theme_color_override("font_focus_color", ThemeKit.PAPER)
			button.add_theme_stylebox_override("focus", ThemeKit.focus_box(4))
			button.pressed.connect(select_tile.bind(tile))
			cells.append(button)
			grid.add_child(button)


func action_button(text: String, callback: Callable, style: StringName = &"Button") -> Button:
	var button := ThemeKit.button(text, style, "", 38)
	button.pressed.connect(callback)
	return button


func state() -> Dictionary:
	if property == null:
		return {}
	return state_for(property)


func state_for(site: Node3D) -> Dictionary:
	return game.campaign.ledger.state.get("properties", {}).get(site.property_id, {})


func items() -> Dictionary:
	return state().get("items", {})


func catalog_type() -> String:
	return catalog.get_item_metadata(catalog.selected)


func selected_item() -> String:
	return Warehouse.item_at(items(), selection)


func available_money() -> int:
	return game.campaign.ledger.wallet_cents()


func can_use() -> bool:
	return not game.aboard() and game.hands_available()


func nearby_site() -> Node3D:
	if can_use():
		var at: Vector3 = game.player.global_position
		for site: Node3D in sites.values():
			var owned := bool(state_for(site).get("owned", false))
			if (owned and site.inside(at)) or (not owned and site.at_sale_post(at)):
				return site
	return null


func hint() -> String:
	var site := nearby_site()
	if site == null:
		return ""
	var target := focused_plant(site)
	if not target.is_empty():
		return target.prompt
	return "" if state_for(site).get("owned", false) else "%s  View listing   ·   %s" % [interact_key(), site.property_name]


func interact() -> bool:
	if game.menu_blocks_play():
		return false
	var site := nearby_site()
	if site == null:
		return false
	var target := focused_plant(site)
	if not target.is_empty():
		if action_age >= PlantTools.DURATION and not target.action.is_empty():
			game.campaign.request(ACTION, [site.property_id, "physical_" + target.action, target.id])
		elif target.action.is_empty() and not target.reason.is_empty():
			game.notify_angling(target.reason, 2.1)
		return true
	if state_for(site).get("owned", false):
		return false
	open_property(site, false)
	return true


func owned_indoor_site() -> Node3D:
	var site := nearby_site()
	if site != null and state_for(site).get("owned", false) and site.inside(game.player.global_position):
		return site
	return null


func toggle_build() -> bool:
	if panel.visible:
		if property.overlay.visible:
			close()
			return true
		return false
	if game.menu_blocks_play():
		return false
	var site := owned_indoor_site()
	if site == null:
		return false
	open_property(site, true)
	return true


func open_property(site: Node3D, building: bool) -> void:
	build_prompt.hide()
	property = site
	title.text = property.property_name
	build_grid(property.grid_size)
	moving = ""
	game.release_line()
	game.sonar_overlay.hide()
	previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	selection = Vector2i(-1, -1)
	turned = false
	status.text = ""
	panel.show()
	if building:
		hud_before_build = game.hud.visible
		game.hud.hide()
		property.overlay.enter()
		set_aiming(true)
	refresh()


func close() -> void:
	if panel.visible:
		if property.overlay.visible:
			game.hud.visible = hud_before_build
		removal_dialog.hide()
		pending_removal_id = ""
		pending_removal.clear()
		catalog.get_popup().hide()
		set_aiming(false)
		panel.hide()
		property.overlay.leave()
		property = null
		Input.mouse_mode = previous_mouse


func select_tile(tile: Vector2i) -> void:
	selection = tile
	refresh()


func request(operation: String, value: Variant = null) -> void:
	if property != null:
		game.campaign.request(ACTION, [property.property_id, operation, value])


func set_aiming(enabled: bool) -> void:
	aiming = enabled and property != null and property.overlay.visible
	panel.modulate.a = 0.0 if aiming else 1.0
	aim_help.visible = aiming
	reticle.visible = aiming
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if aiming else Input.MOUSE_MODE_VISIBLE


func build_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"build_mode", false, true) and toggle_build():
		get_viewport().set_input_as_handled()
		return
	if removal_dialog.visible:
		return
	if aiming and event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_X:
			update_aim()
			if not place.disabled:
				place_selected()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			turned = not turned
			refresh()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y and property.overlay.visible:
		set_aiming(not aiming)
		refresh()
		if not aiming:
			catalog.grab_focus()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB \
			and property.overlay.visible and not catalog.get_popup().visible:
		set_aiming(not aiming)
		refresh()
	elif not aiming:
		return
	elif event is InputEventMouseMotion:
		game.yaw -= event.relative.x * game.mouse_sensitivity
		game.pitch = clampf(game.pitch - event.relative.y * game.mouse_sensitivity, -1.38, 1.38)
		game.update_view()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		turned = not turned
		refresh()
	elif event is InputEventMouseButton and event.pressed:
		update_aim()
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if not place.disabled:
					place_selected()
			MOUSE_BUTTON_RIGHT:
				if not selected_item().is_empty():
					set_aiming(false)
					refresh()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if moving.is_empty():
					var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
					catalog.select(posmod(catalog.selected + step, catalog.item_count))
					refresh()
	get_viewport().set_input_as_handled()


func update_aim() -> void:
	var center := get_viewport().get_visible_rect().size * .5
	var tile: Vector2i = property.overlay.tile_under(center, property.grid_size, Warehouse.CELL)
	if not Rect2i(Vector2i.ZERO, property.grid_size).has_point(tile):
		tile = Vector2i(-1, -1)
	if tile != selection:
		select_tile(tile)


func start_move() -> void:
	if not moving.is_empty():
		moving = ""
	else:
		moving = selected_item()
		turned = bool(items()[moving].turned)
		selection = Vector2i(-1, -1)
	refresh()


func place_selected() -> void:
	if moving.is_empty():
		request("place", [catalog_type(), selection.x, selection.y, turned])
	else:
		var source := moving
		moving = ""
		request("move", [source, selection.x, selection.y, turned])
		refresh()


func play_production_feedback(complete: bool) -> void:
	production_sound.stream = COMPLETE_SOUND if complete else CARE_SOUND
	production_sound.play()


static func animate_transfer(effect: Node3D, message: String, take: bool) -> void:
	var model := "WateringCan" if message == "Plant watered." else ("Feed" if message == "Plant fertilized." else "Packet")
	(effect.get_node(model) as Node3D).show()
	var travel := Vector3(-.36, -.23, 0)
	if take:
		travel = Vector3(.45, .24, 0)
	var animation := effect.create_tween()
	animation.set_parallel()
	animation.tween_property(effect, "position", effect.position + travel, .40)
	animation.tween_property(effect, "rotation:z", .75 if not take else -.28, .40)
	animation.chain().tween_property(effect, "scale", Vector3.ONE * .01, .18)
	animation.chain().tween_callback(effect.queue_free)


func report(message: String) -> void:
	if panel.visible:
		status.text = message
		refresh()
	else:
		game.notify_angling(message, 3.5)


func _process(delta: float) -> void:
	build_prompt.visible = game.play_input() and owned_indoor_site() != null
	if build_prompt.visible:
		var key: String = game.pause_menu.build_binding_label()
		build_prompt.text = "[%s] Build Mode" % key
	update_tool_view(delta)
	update_focus_marker()
	var current: Dictionary = game.campaign.ledger.state.get("properties", {})
	var minute := floori(game.campaign.ledger.state.work_minutes)
	var changed := current != known_state
	if changed or minute != last_visual_minute:
		last_visual_minute = minute
		for site: Node3D in sites.values():
			if current.has(site.property_id) or known_state.has(site.property_id):
				site.sync(state_for(site), float(game.campaign.ledger.state.work_minutes))
		if changed:
			known_state = current.duplicate(true)
	if not panel.visible:
		return
	var inside: bool = property.inside(game.player.global_position)
	var owned := bool(state().get("owned", false))
	if not can_use() or (property.overlay.visible and (not inside or not owned)) \
			or (not inside and not property.at_sale_post(game.player.global_position)):
		close()
	elif minute != last_minute or changed:
		last_minute = minute
		refresh()
	if aiming:
		update_aim()


func refresh() -> void:
	var owned: bool = state().get("owned", false)
	var inside: bool = property.inside(game.player.global_position)
	wallet.text = "Wallet  /  $%.2f available" % (available_money() / 100.0)
	purchase.visible = not owned
	purchase.text = "Buy warehouse  /  $%d" % property.price
	purchase.disabled = available_money() < property.price * 100
	layout_area.visible = owned and inside
	resume_aim.visible = layout_area.visible
	if not owned:
		description.text = "%d × %d build tiles for furniture, storage and production." % [grid.columns, property.grid_size.y]
		return
	if not inside:
		description.text = "Purchase complete. Press %s inside to enter Build Mode." % game.pause_menu.build_binding_label()
		return
	var props := items()
	if not props.has(moving):
		moving = ""
	var type: String = props[moving].type if not moving.is_empty() else catalog_type()
	var selected := selected_item()
	var item: Dictionary = props.get(selected, {})
	description.text = "Select a destination on the floor grid. Tab returns to aiming." if not moving.is_empty() else \
		(Warehouse.GOODS[type].description if item.is_empty() else Warehouse.GOODS[item.type].name)
	var area := Rect2i(selection, Warehouse.footprint(type, turned))
	var can_place := placement_clear(props, area, property.grid_size, moving) and \
		clear_of_player(property, area, game.player.global_position)
	var prepaid := int(game.campaign.ledger.state.warehouse_trade.inventory.get(type, 0)) > 0
	place.text = "Place item" if not moving.is_empty() else ("Place from stock" if prepaid else "Buy & place")
	place.disabled = not can_place or (moving.is_empty() and not prepaid and available_money() < int(Warehouse.GOODS[type].cost) * 100)
	catalog.disabled = not moving.is_empty()
	move.visible = not moving.is_empty() or not item.is_empty()
	move.text = "Cancel move" if not moving.is_empty() else "Move"
	var marker := Warehouse.tile_bounds(item) if not item.is_empty() and moving.is_empty() else area
	property.overlay.mark(marker, can_place or (not item.is_empty() and moving.is_empty()), Warehouse.CELL)
	property.overlay.show_occupied(props)
	property.overlay.preview(type if item.is_empty() or not moving.is_empty() else "", area, turned, can_place)
	if aiming:
		var item_label: String = str(Warehouse.GOODS[type].name)
		if moving.is_empty():
			item_label += "  ·  In stock" if prepaid else "  $%d" % Warehouse.GOODS[type].cost
		var controller := not Input.get_connected_joypads().is_empty()
		var tools := "X Place   ·   RB Rotate   ·   Y Catalog" if controller else "Click Place   ·   R Rotate   ·   Scroll Select   ·   Tab Catalog"
		if not item.is_empty() and moving.is_empty():
			item_label = str(Warehouse.GOODS[item.type].name)
			tools = "Y Manage" if controller else "Right-click Manage   ·   Tab Catalog"
		aim_help.text = "%s   |   %s   ·   [%s] Exit" % [item_label, tools, game.pause_menu.build_binding_label()]
	var stock := int(state().get("stock", 0))
	var capacity := Warehouse.capacity(props)
	var timer := float(item.get("ready_at", 0))
	var clock := float(game.campaign.ledger.state.work_minutes)
	var is_pot: bool = item.get("type") == "pot"
	batch.visible = is_pot and timer > 0 and moving.is_empty()
	if is_pot:
		batch.text = "Start batch  /  $%d" % Warehouse.BATCH_COST
		batch.disabled = available_money() < Warehouse.BATCH_COST * 100
		if timer > 0:
			batch.text = "Harvest batch" if timer <= clock else "Growing  /  %d game min" % ceili(timer - clock)
			batch.disabled = timer > clock or stock + Warehouse.BATCH_YIELD > capacity
	remove.visible = not item.is_empty() and moving.is_empty()
	refresh_production()
	remove.disabled = item.has("plant") or timer > 0 or (item.get("type") == "rack" and stock > capacity - 6)
	remove.tooltip_text = "Remove without a refund."
	stock_label.text = "Legacy stock  %d / %d" % [stock, capacity]
	stock_label.visible = stock > 0 or timer > 0
	sell.visible = stock > 0
	sell.text = "Sell stock  /  $%d" % (stock * Warehouse.SALE_PRICE) if stock > 0 else "Sell stock"
	sell.disabled = stock == 0

	if aiming:
		return
	for i in cells.size():
		var tile := Vector2i(i % grid.columns, i / grid.columns)
		var id := Warehouse.item_at(props, tile)
		var tile_item: Dictionary = props.get(id, {})
		var is_selected := (id != "" and id == selected) or (selected == "" and area.has_point(tile))
		var color := EMPTY_COLOR if (tile.x + tile.y) % 2 == 0 else GRID_COLOR
		var finish := float(tile_item.get("ready_at", 0))
		if not tile_item.is_empty():
			color = READY_COLOR if finish > 0 and finish <= clock else Color("#49636a")
		if is_selected:
			color = SELECT_COLOR if can_place or not selected.is_empty() and moving.is_empty() else BLOCKED_COLOR
		var button := cells[i]
		button.text = ""
		button.tooltip_text = "Tile %d, %d" % [tile.x + 1, tile.y + 1]
		if not tile_item.is_empty():
			button.tooltip_text = Warehouse.GOODS[tile_item.type].name
			if tile == Warehouse.tile_bounds(tile_item).position:
				button.text = Warehouse.GOODS[tile_item.type].short
				if finish > 0:
					button.text = "Ready" if finish <= clock else "Grow"
				elif tile_item.has("plant"):
					button.text = "Ready" if Production.stage(Production.condition(tile_item.plant, clock).growth) == 5 else "Grow"
		var rim := ThemeKit.GOLD if is_selected else color.lightened(.17)
		button.add_theme_stylebox_override("normal", ThemeKit.box(color, rim, 4, 2))
		button.add_theme_stylebox_override("hover", ThemeKit.box(color.lightened(.19), rim, 4, 2))
		button.add_theme_stylebox_override("pressed", ThemeKit.box(color.darkened(.12), rim, 4, 2))


func ask_to_remove() -> void:
	var id := selected_item()
	var item: Dictionary = items().get(id, {})
	if item.is_empty() or remove.disabled:
		return
	pending_removal_id = id
	pending_removal = item.duplicate(true)
	removal_dialog.dialog_text = "Remove %s? You will not receive a refund." % Warehouse.GOODS[item.type].name
	removal_dialog.popup_centered()
	removal_dialog.get_cancel_button().grab_focus()


func confirm_removal() -> void:
	var id := pending_removal_id
	var item := pending_removal
	pending_removal_id = ""
	pending_removal = {}
	if property != null and not item.is_empty() and items().get(id, {}) == item:
		request("remove", id)


func operate_batch() -> void:
	var id := selected_item()
	var item: Dictionary = items().get(id, {})
	if float(item.get("ready_at", 0)) > 0:
		request("harvest", id)


static func placement_clear(props: Dictionary, area: Rect2i, grid_size: Vector2i, ignore := "") -> bool:
	if not Rect2i(Vector2i.ZERO, grid_size).encloses(area):
		return false
	for key: String in props:
		if key != ignore and area.intersects(Warehouse.tile_bounds(props[key])):
			return false
	return true


static func clear_of_player(site: Node3D, area: Rect2i, player_at: Vector3) -> bool:
	return player_at.distance_squared_to(site.to_global(site.tile_center(area))) >= 2.4 * 2.4


func perform(peer: int, arguments: Variant) -> void:
	if game.campaign.crew.is_guest():
		return
	if not arguments is Array or arguments.size() != 3 or not arguments[0] is String or not arguments[1] is String:
		return
	var action: String = arguments[1]
	var value: Variant = arguments[2]
	if action == "equip_tool":
		var inventory: Dictionary = game.campaign.ledger.state.warehouse_trade.inventory
		if value is String and value in ["can", "feed", "seed"] and int(inventory.get(value, 0)) > 0:
			equipped_tools[peer] = value
		else:
			equipped_tools.erase(peer)
		return
	var site: Node3D = sites.get(arguments[0])
	if site == null:
		return
	var campaign = game.campaign
	var person: Dictionary = campaign.actor(peer)
	if person.is_empty() or person.get("onboard", true):
		return
	var current := state_for(site).duplicate(true)
	var balance := available_money()
	if action == "buy":
		if current.get("owned", false) or not site.at_sale_post(person.at) or balance < site.price * 100:
			return
		commit(site, peer, {"owned": true, "items": {}, "stock": 0}, -site.price, "Warehouse purchased.")
		return
	if not current.get("owned", false) or not site.inside(person.at):
		return
	var props: Dictionary = current.items
	var stock := int(current.stock)
	var clock := float(campaign.ledger.state.work_minutes)
	if action.begins_with("physical_"):
		if peer == campaign.crew.my_id() and (not can_use() or game.menu_blocks_play()):
			return
		if game.marina_cars.drivers.has(peer) or not campaign.amenities.seat_kind(peer).is_empty() or game.helicopter.seats.has(peer):
			return
		action = action.trim_prefix("physical_")
		if action not in PHYSICAL_ACTIONS or not value is String or not current.items.has(value):
			return
		var item: Dictionary = current.items[value]
		var expected := "packer" if action == "pack" else "pot"
		if item.type != expected or item.has("ready_at") or not plant_in_reach(site, value, item, person, peer):
			campaign.tell(peer, "Move closer and face the equipment.", RESULT)
			return
		if equipped_tools.get(peer, "") != PHYSICAL_ACTIONS[action]:
			campaign.tell(peer, "Equip the matching item to interact.", RESULT)
			return
		if Time.get_ticks_msec() < int(action_cooldowns.get(peer, 0)):
			return
		var inventory: Dictionary = campaign.ledger.state.warehouse_trade.inventory
		var target := interaction_for(item, inventory, equipped_tools.get(peer, ""), clock)
		if target.action != action:
			campaign.tell(peer, target.reason if not target.reason.is_empty() else "The equipment state changed.", RESULT)
			return
		var payload: Variant = [value, target.grade] if action == "pack" else value
		production_action(site, peer, current, action, payload, clock)
		return
	match action:
		"supply":
			production_action(site, peer, current, action, value, clock)
		"place", "move":
			if not value is Array or value.size() != 4 or not value[0] is String \
					or not value[1] is int or not value[2] is int or not value[3] is bool:
				return
			var source: String = value[0] if action == "move" else ""
			if (action == "move" and not props.has(source)) or (action == "place" and not Warehouse.GOODS.has(value[0])):
				return
			if not Rect2i(Vector2i.ZERO, site.grid_size).has_point(Vector2i(value[1], value[2])):
				return
			var type: String = props[source].type if action == "move" else value[0]
			var area := Rect2i(Vector2i(value[1], value[2]), Warehouse.footprint(type, value[3]))
			var inventory: Dictionary = campaign.ledger.state.warehouse_trade.inventory
			var prepaid := action == "place" and int(inventory.get(type, 0)) > 0
			var cost: int = Warehouse.GOODS[type].cost if action == "place" and not prepaid else 0
			if balance < cost * 100 or not placement_clear(props, area, site.grid_size, source):
				return
			var players: Array = campaign.crew.people.keys()
			if not players.has(campaign.crew.my_id()):
				players.append(campaign.crew.my_id())
			for player_id: int in players:
				var player_pose: Dictionary = campaign.actor(player_id)
				if not player_pose.is_empty() and not clear_of_player(site, area, player_pose.at):
					campaign.tell(peer, "Move clear of the selected tiles first.", RESULT)
					return
			var id := "%d,%d" % [value[1], value[2]]
			Production.settle_plants(props, clock)
			var stored: Dictionary = props.get(source, {"type": type})
			stored.merge({"x": value[1], "z": value[2], "turned": value[3]}, true)
			props.erase(source)
			props[id] = stored
			if prepaid:
				Production.adjust(inventory, type, -1)
			Production.settle_plants(props, clock)
			commit(site, peer, current, -cost, "%s placed." % Warehouse.GOODS[type].name)
		"remove", "harvest":
			if not value is String or not props.has(value):
				return
			var item: Dictionary = props[value]
			var finish := float(item.get("ready_at", 0))
			match action:
				"remove":
					if finish > 0 or item.has("plant") or (item.type == "rack" and stock > Warehouse.capacity(props) - 6):
						return
					Production.settle_plants(props, clock)
					props.erase(value)
					Production.settle_plants(props, clock)
					commit(site, peer, current, 0, "Item removed.")
				"harvest":
					if item.type != "pot" or finish <= 0 or finish > float(campaign.ledger.state.work_minutes) \
							or stock + Warehouse.BATCH_YIELD > Warehouse.capacity(props):
						return
					item.erase("ready_at")
					current.stock = stock + Warehouse.BATCH_YIELD
					commit(site, peer, current, 0, "Harvest moved to warehouse stock.")
		"sell":
			if not value is int or value != stock or stock <= 0:
				return
			current.stock = 0
			commit(site, peer, current, stock * Warehouse.SALE_PRICE, "Sold %d units to the local wholesaler." % stock)


func production_action(site: Node3D, peer: int, current: Dictionary, action: String, value: Variant, clock: float) -> void:
	var market: Dictionary = game.campaign.ledger.state.warehouse_trade
	var inventory: Dictionary = market.inventory
	if action == "supply":
		if not value is String or not Production.SUPPLIES.has(value):
			return
		var entry: Array = Production.SUPPLIES[value]
		if available_money() < int(entry[1]) * 100 or int(inventory.get(value, 0)) >= (1 if value == "can" else 99):
			return
		Production.adjust(inventory, value, 1)
		commit(site, peer, current, -int(entry[1]), "%s added to crew supplies." % entry[0])
		return
	if action == "pack":
		if not value is Array or value.size() != 2 or not value[0] is String or not value[1] is int:
			return
		var grade: int = value[1]
		if grade < 0 or grade >= Production.GRADES.size() or current.items.get(value[0], {}).get("type") != "packer":
			return
		var raw := Production.unit_key("raw", grade)
		if int(inventory.get(raw, 0)) < 1:
			return
		Production.adjust(inventory, raw, -1)
		Production.adjust(inventory, Production.unit_key("pack", grade), 1)
		commit(site, peer, current, 0, "Packaged one %s unit." % Production.GRADES[grade])
		broadcast_plant_action(peer, site, action, current.items[value[0]])
		return
	if not value is String or not current.items.has(value):
		return
	var item: Dictionary = current.items[value]
	if item.type != "pot" or item.has("ready_at"):
		return
	if action == "prepare":
		if item.has("plant") or item.get("prepared", false) or int(inventory.get("feed", 0)) < 1:
			return
		Production.adjust(inventory, "feed", -1)
		item.prepared = true
		commit(site, peer, current, 0, "Planter prepared.")
		broadcast_plant_action(peer, site, action, item)
		return
	if action == "plant":
		if not item.get("prepared", false) or item.has("plant") or int(inventory.get("seed", 0)) < 1 or int(inventory.get("soil", 0)) < 1:
			return
		Production.adjust(inventory, "seed", -1)
		Production.adjust(inventory, "soil", -1)
		item.plant = Production.plant(clock)
		item.plant.lit = Production.lit(current.items, item)
		commit(site, peer, current, 0, "Seed planted.")
		broadcast_plant_action(peer, site, action, item)
		return
	if not item.has("plant"):
		return
	var plant := Production.condition(item.plant, clock)
	match action:
		"water":
			if int(inventory.get("can", 0)) < 1 or plant.water >= 90.0:
				return
			plant.water = 100.0
			item.plant = plant
			commit(site, peer, current, 0, "Plant watered.")
			broadcast_plant_action(peer, site, action, item)
		"feed":
			if int(inventory.get("feed", 0)) < 1 or plant.feed >= 90.0:
				return
			Production.adjust(inventory, "feed", -1)
			plant.feed = 100.0
			item.plant = plant
			commit(site, peer, current, 0, "Plant fertilized.")
			broadcast_plant_action(peer, site, action, item)
		"reap":
			if Production.stage(plant.growth) < 5:
				return
			var health: float = float(plant.health) + game.campaign.skill_effect(peer, "plant_care")
			var grade := 2 if health >= 92.0 else (1 if health >= 68.0 else 0)
			var yield_count := 3 if health >= 60.0 else 2
			item.erase("plant")
			item.prepared = true
			Production.adjust(inventory, Production.unit_key("raw", grade), yield_count)
			market.serial = int(market.serial) + 1
			XP.award(game.campaign.progression_for(peer), "warehouse_harvest", "warehouse:%d" % int(market.serial))
			commit(site, peer, current, 0, "Harvested %d %s units." % [yield_count, Production.GRADES[grade]])
			broadcast_plant_action(peer, site, action, item)


func commit(site: Node3D, peer: int, current: Dictionary, cash: int, message: String) -> void:
	var campaign = game.campaign
	campaign.ledger.state.properties[site.property_id] = current
	campaign.ledger.set_wallet_cents(available_money() + cash * 100)
	campaign.changed()
	campaign.tell(peer, message, RESULT)

func interact_key() -> String:
	return "X / E" if not Input.get_connected_joypads().is_empty() else "E"


func focused_plant(site: Node3D) -> Dictionary:
	var state_here := state_for(site)
	if not state_here.get("owned", false) or panel.visible or not game.hands_available() or game.fishing != game.Fishing.READY:
		return {}
	var origin: Vector3 = game.eye.global_position
	var end: Vector3 = origin - game.eye.global_basis.z * (PLANT_REACH + 1.25)
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [game.player.get_rid()]
	query.collide_with_areas = true
	var hit := site.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Node = hit.collider
	if collider is Area3D and collider.collision_layer == Warehouse.PLANT_TARGET_LAYER:
		collider = collider.get_parent()
	if not site.furnishings.is_ancestor_of(collider) or not collider.has_meta("warehouse_item"):
		return {}
	var id: String = collider.get_meta("warehouse_item")
	var item: Dictionary = state_here.items.get(id, {})
	if item.get("type") not in ["pot", "packer"] or item.has("ready_at"):
		return {}
	var inventory: Dictionary = game.campaign.ledger.state.warehouse_trade.inventory
	var tool: String = game.Backpack.WAREHOUSE_GEAR.get(game.backpack.equipped, "")
	var result := interaction_for(item, inventory, tool, float(game.campaign.ledger.state.work_minutes))
	var contact: Vector3 = hit.position
	if origin.distance_to(contact) > PLANT_REACH:
		result.action = ""
		result.reason = "Move closer to interact"
		result.prompt = "Move closer to interact"
	result.id = id
	result.marker = collider.global_position
	return result


func interaction_for(item: Dictionary, inventory: Dictionary, tool: String, clock: float) -> Dictionary:
	var label := ""
	var action := ""
	var reason := ""
	var grade := -1
	if item.type == "packer":
		label = "Packaging station"
		for candidate in range(Production.GRADES.size() - 1, -1, -1):
			if int(inventory.get(Production.unit_key("raw", candidate), 0)) > 0:
				grade = candidate
				break
		if not tool.is_empty():
			reason = "Stow the held item to package"
		elif grade < 0:
			reason = "Harvest stock to package"
		else:
			action = "pack"
			label += "  ·  %s stock" % Production.GRADES[grade]
	elif not item.has("plant"):
		if not item.get("prepared", false):
			label = "Empty planter"
			if int(inventory.get("feed", 0)) < 1:
				reason = "Buy fertilizer to prepare this planter"
			elif tool != "feed":
				reason = "Equip fertilizer to prepare this planter"
			else:
				action = "prepare"
		else:
			label = "Prepared planter"
			if int(inventory.get("seed", 0)) < 1 or int(inventory.get("soil", 0)) < 1:
				reason = "Planting needs seeds and potting soil"
			elif tool != "seed":
				reason = "Equip seeds to plant"
			else:
				action = "plant"
	else:
		var condition := Production.condition(item.plant, clock)
		var stage := Production.stage(condition.growth)
		label = "%s  ·  Water %d%%  ·  Nutrients %d%%" % [Production.STAGES[stage], condition.water, condition.feed]
		match tool:
			"can":
				if condition.water < 90.0: action = "water"
				else: reason = "Water level is sufficient"
			"feed":
				if int(inventory.get("feed", 0)) < 1: reason = "Buy fertilizer to feed this plant"
				elif condition.feed < 90.0: action = "feed"
				else: reason = "Nutrient level is sufficient"
			"seed":
				reason = "This planter already has a plant"
			"":
				if stage == 5: action = "reap"
				else: reason = "Equip a watering can or fertilizer"
		if stage == 5 and not tool.is_empty() and action.is_empty():
			reason += "  ·  Stow the item to harvest"
	var verbs := {"prepare": "Prepare", "plant": "Plant seed", "water": "Water",
		"feed": "Fertilize", "reap": "Harvest", "pack": "Package"}
	var detail := "%s %s" % [interact_key(), verbs[action]] if not action.is_empty() else reason
	return {"action": action, "reason": reason, "grade": grade, "prompt": label + "  ·  " + detail}


func update_focus_marker() -> void:
	var site := nearby_site() if game.play_input() else null
	var target := focused_plant(site) if site != null else {}
	focus_marker.visible = not target.is_empty()
	if focus_marker.visible:
		focus_marker.global_position = target.marker + Vector3.UP * .035
		focus_marker.scale = Vector3(2.5, 1, 1.15) if state_for(site).items[target.id].type == "packer" else Vector3.ONE


func plant_in_reach(site: Node3D, id: String, item: Dictionary, person: Dictionary, peer: int) -> bool:
	var at: Vector3 = person.at
	var origin := at + Vector3.UP * (1.58 - clampf(float(person.get("eye_drop", 0.0)), 0.0, 1.0))
	if peer == game.campaign.crew.my_id():
		origin = game.eye.global_position
	var target: Vector3 = site.to_global(site.tile_center(Warehouse.tile_bounds(item)) + Vector3.UP * (.82 if item.type == "packer" else .32))
	if origin.distance_to(target) > PLANT_REACH + .25:
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	if peer == game.campaign.crew.my_id():
		query.exclude = [game.player.get_rid()]
	var hit := site.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider: Node = hit.collider
	return site.furnishings.is_ancestor_of(collider) and collider.get_meta("warehouse_item", "") == id


func broadcast_plant_action(peer: int, site: Node3D, action: String, item: Dictionary) -> void:
	action_cooldowns[peer] = Time.get_ticks_msec() + roundi(PlantTools.DURATION * 1000.0)
	var at: Vector3 = site.tile_center(Warehouse.tile_bounds(item)) + Vector3.UP * (.98 if action == "pack" else .65)
	show_plant_action(peer, site.property_id, action, at)
	var crew = game.campaign.crew
	if crew.mode == "host":
		crew.warehouse_action.rpc(peer, site.property_id, action, at)


func show_plant_action(peer: int, site_id: String, action: String, at: Vector3) -> void:
	var site: Node3D = sites.get(site_id)
	if site == null or game.player.global_position.distance_to(site.to_global(at)) > 18.0:
		return
	if peer == game.campaign.crew.my_id():
		action_age = 0.0
		active_action = action
	get_tree().create_timer(.24).timeout.connect(play_action_effect.bind(site, action, at))


func play_action_effect(site: Node3D, action: String, at: Vector3) -> void:
	if not is_instance_valid(site):
		return
	PlantTools.placement_effect(site, at, action)
	if action == "pack":
		for entry: Dictionary in site.rendered_items.values():
			var station: Node3D = entry.node
			if Vector2(station.position.x - at.x, station.position.z - at.z).length_squared() > .02:
				continue
			var ram := station.get_node_or_null("PackerRam") as Node3D
			if ram != null:
				var press := ram.create_tween()
				press.tween_property(ram, "position:y", 1.05, .13).set_trans(Tween.TRANS_QUAD)
				press.tween_property(ram, "position:y", 1.20, .20).set_trans(Tween.TRANS_QUAD)
			break
	var sound := AudioStreamPlayer3D.new()
	sound.stream = tool_sounds.can if action == "water" else (tool_sounds.feed if action in ["prepare", "feed"] else (COMPLETE_SOUND if action in ["reap", "pack"] else CARE_SOUND))
	sound.max_distance = 15.0
	sound.volume_db = -9.0
	site.add_child(sound)
	sound.position = at
	sound.finished.connect(sound.queue_free)
	sound.play()


func update_tool_view(delta: float) -> void:
	action_age = minf(action_age + delta, PlantTools.DURATION)
	var playing := action_age < PlantTools.DURATION
	var phase := action_age / PlantTools.DURATION
	var tool: String = game.Backpack.WAREHOUSE_GEAR.get(game.backpack.equipped, "")
	if playing:
		tool = {"prepare": "feed", "plant": "seed", "water": "can", "feed": "feed", "pack": "packet"}.get(active_action, "")
	var showing := not tool.is_empty() or playing
	if showing and held_tool != tool:
		held_tool = tool
		equip_weight = .58 if playing else 0.0
	equip_weight = move_toward(equip_weight, float(showing), delta * 6.0)
	if equip_weight == 0.0:
		held_tool = ""
	tool_view.visible = equip_weight > 0.0 and can_use() and not game.menu_blocks_play()
	if not tool_view.visible:
		return
	for name: String in tool_models:
		tool_models[name].visible = name == held_tool
	var gesture := active_action if playing else ""
	var pose := PlantTools.action_pose(held_tool, gesture, phase)
	var blend := smoothstep(0.0, 1.0, equip_weight)
	var velocity: Vector3 = game.player.velocity
	var stride := minf(Vector2(velocity.x, velocity.z).length() * .004, .023)
	var sway := Vector3(sin(game.clock * 8.0) * stride, cos(game.clock * 16.0) * stride * .65, 0)
	var desired: Vector3 = pose.position
	tool_view.position = desired + Vector3.DOWN * (.33 * (1.0 - blend)) + sway
	tool_view.rotation = pose.rotation
	PlantTools.pose_hands(tool_hands, held_tool, gesture, phase)
	for index in 2:
		var side := float(index * 2 - 1)
		var elbow := tool_view.transform.affine_inverse() * Vector3(.42 * side, -.56, -.26)
		PlantTools.fit_sleeve(tool_sleeves[index], tool_hands[index], elbow)


func has_tool_pose() -> bool:
	return is_instance_valid(tool_view) and (tool_view.visible or action_age < PlantTools.DURATION)


func hand_packet() -> Dictionary:
	if not tool_view.visible:
		return {}
	var tool := held_tool
	var result := {"hand_mode": 1, "warehouse_tool": tool, "tool_pose": tool_view.transform}
	for i in 2:
		var key := "left" if i == 0 else "right"
		result["hand_" + key] = tool_view.transform * tool_hands[i].transform
		result["hand_" + key + "_visible"] = true
		result["hand_" + key + "_pose"] = tool_hands[i].get("current_pose")
	return result
