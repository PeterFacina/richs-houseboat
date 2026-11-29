extends RefCounted

const Residents = preload("res://town_residents.gd")
const Stock = preload("res://warehouse_production.gd")
var phone: Control
var id := ""
var origin := "Contacts"
var known := {}
var last_message := 0
var signature := ""
var displayed_time := ""
var toast: PanelContainer
var toast_row: HBoxContainer
var timer := Timer.new()
var chime := AudioStreamPlayer.new()
const PORTRAITS: Array[Texture2D] = [
	preload("res://pedestrians/portraits/resident_00.png"),
	preload("res://pedestrians/portraits/resident_01.png"),
	preload("res://pedestrians/portraits/resident_02.png"),
	preload("res://pedestrians/portraits/resident_03.png"),
	preload("res://pedestrians/portraits/resident_04.png"),
	preload("res://pedestrians/portraits/resident_05.png"),
	preload("res://pedestrians/portraits/resident_06.png"),
	preload("res://pedestrians/portraits/resident_07.png"),
	preload("res://pedestrians/portraits/resident_08.png"),
	preload("res://pedestrians/portraits/resident_09.png"),
	preload("res://pedestrians/portraits/resident_10.png"),
	preload("res://pedestrians/portraits/resident_11.png"),
	preload("res://pedestrians/portraits/resident_12.png"),
	preload("res://pedestrians/portraits/resident_13.png"),
	preload("res://pedestrians/portraits/resident_14.png"),
	preload("res://pedestrians/portraits/resident_15.png"),
	preload("res://pedestrians/portraits/resident_16.png"),
	preload("res://pedestrians/portraits/resident_17.png"),
	preload("res://pedestrians/portraits/resident_18.png"),
	preload("res://pedestrians/portraits/resident_19.png"),
]


func setup(owner: Control) -> void:
	phone = owner
	toast = PanelContainer.new()
	phone.add_child(toast)
	toast.add_theme_stylebox_override("panel", phone.surface(Color("#182b40"), 12, 10))
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_left = -160
	toast.offset_right = 160
	toast.offset_top = -176
	toast.offset_bottom = -100
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_row = HBoxContainer.new()
	toast.add_child(toast_row)
	toast.hide()
	phone.add_child(timer)
	timer.one_shot = true
	timer.timeout.connect(toast.hide)
	phone.add_child(chime)
	chime.stream = preload("res://deep_river/marina_fuel/ding.wav")
	chime.volume_db = -18
	sync(false)


func contacts() -> Dictionary:
	return phone.game.resident_messages.phone_for(phone.game.campaign.crew.my_id()).get("contacts", {})


func unread(entry: Dictionary) -> int:
	var count := 0
	for message: Dictionary in entry.thread:
		if not message.outgoing and int(message.id) > int(entry.read):
			count += 1
	return count


func total_unread() -> int:
	var count := 0
	for entry: Dictionary in contacts().values():
		count += unread(entry)
	return count


func portrait(parent: Control, index: int) -> void:
	var picture := TextureRect.new()
	picture.texture = PORTRAITS[index]
	picture.custom_minimum_size = Vector2(38, 38)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)


func add_rows(parent: Control, query: String, source: String) -> int:
	var entries := contacts()
	var ids := entries.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return latest(entries[a]) > latest(entries[b]))
	var count := 0
	for key: String in ids:
		var entry: Dictionary = entries[key]
		var name: String = Residents.NAMES[int(entry.index)]
		if (source == "Messages" and entry.thread.is_empty()) or (not query.is_empty() and not name.to_lower().contains(query)):
			continue
		var row := HBoxContainer.new()
		phone.card(parent).add_child(row)
		portrait(row, int(entry.index))
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(stack)
		phone.label(stack, name, 15)
		var line: Label = phone.label(stack, "Deep River resident" if entry.thread.is_empty() else str(entry.thread.back().text), 12)
		line.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var unread_count := unread(entry)
		var open: Button = phone.button(row, str(unread_count) if unread_count > 0 else "", open_thread.bind(key, source))
		open.icon = phone.app_icon(1)
		open.tooltip_text = "Open " + name + "'s conversation"
		count += 1
	return count


static func latest(entry: Dictionary) -> int:
	return int(entry.thread.back().id) if not entry.thread.is_empty() else 0


func open_thread(key: String, source: String) -> void:
	id = key
	origin = source
	phone.show_screen("Resident thread")
	var entry: Dictionary = contacts().get(key, {})
	if not entry.is_empty() and unread(entry) > 0:
		action("read", key, latest(entry))


func action(verb: String, key: String, sequence: int) -> void:
	phone.game.campaign.request(phone.game.resident_messages.ACTION, [verb, key, sequence])


func add_thread_portrait(parent: Control) -> void:
	var entry: Dictionary = contacts().get(id, {})
	if not entry.is_empty():
		portrait(parent, int(entry.index))


func build_thread() -> void:
	var entry: Dictionary = contacts().get(id, {})
	if entry.is_empty():
		return
	displayed_time = countdown_stamp()
	phone.app_title.text = Residents.NAMES[int(entry.index)]

	if entry.thread.is_empty():
		phone.label(phone.body, "No messages yet.", 14)
	for message: Dictionary in entry.thread:
		var bubble: PanelContainer = phone.card(phone.body, Color("#285579") if message.outgoing else Color("#283744"))
		bubble.size_flags_horizontal = Control.SIZE_SHRINK_END if message.outgoing else Control.SIZE_SHRINK_BEGIN
		var group := VBoxContainer.new()
		bubble.add_child(group)
		var minute := int(message.minute)
		var text := "Day %d  ·  %02d:%02d" % [floori(minute / 1440.0) + 1, floori((minute % 1440) / 60.0), minute % 60]
		phone.label(group, text, 11)
		var line: Label = phone.label(group, str(message.text), 14)
		line.custom_minimum_size.x = 166
		var offer: Dictionary = message.get("offer", {})
		if not offer.is_empty():
			meetup_card(message, offer)


func countdown_stamp() -> String:
	var entry: Dictionary = contacts().get(id, {})
	var tags := PackedStringArray()
	var now: float = phone.game.resident_messages.clock()
	for message: Dictionary in entry.get("thread", []):
		var offer: Dictionary = message.get("offer", {})
		if offer.get("status") == "offered":
			tags.append(str(now >= float(offer.deadline)))
	var meetup: Dictionary = phone.game.resident_messages.own_meetup()
	if not meetup.is_empty():
		tags.append(str(ceili((float(meetup.deadline) - now) / 60.0)))
	return ",".join(tags)


func refresh_clock() -> void:
	if phone.opened and phone.screen == "Resident thread" and countdown_stamp() != displayed_time:
		phone.show_screen("Resident thread")


func meetup_card(message: Dictionary, offer: Dictionary) -> void:
	var group := VBoxContainer.new()
	phone.card(phone.body, Color("#24463f")).add_child(group)
	phone.label(group, "Meetup · %s" % offer.place, 15)
	var state: Dictionary = phone.game.resident_messages.own_meetup()
	var manager = phone.game.resident_messages
	var now: float = manager.clock()
	if offer.status == "offered" and now < float(offer.deadline):
		phone.label(group, "%d %s packages" % [offer.quantity, Stock.GRADES[int(offer.grade)]], 13)
		if manager.active().is_empty() and not manager.legacy_active():
			phone.button(group, "Accept meetup", action.bind("accept", id, int(message.id)))
		else:
			phone.label(group, "Finish the active delivery first.", 13)
		phone.button(group, "Decline", action.bind("decline", id, int(message.id)))
	elif offer.status == "accepted" and int(state.get("id", -1)) == int(message.id):
		var hours := maxi(0, ceili((float(state.deadline) - now) / 60.0))
		phone.label(group, "Marked on your map · %dh left" % hours, 13)
		phone.button(group, "Cancel meetup", action.bind("cancel", id, int(message.id)))
	else:
		phone.label(group, "Expired" if offer.status == "offered" else str(offer.status).capitalize(), 13)


func show_toast(entry: Dictionary, text: String, sound: bool) -> void:
	for child in toast_row.get_children():
		toast_row.remove_child(child)
		child.queue_free()
	portrait(toast_row, int(entry.index))
	var stack := VBoxContainer.new()
	toast_row.add_child(stack)
	phone.label(stack, Residents.NAMES[int(entry.index)], 16)
	var line: Label = phone.label(stack, text, 13)
	line.custom_minimum_size.x = 242
	toast.show()
	timer.start(4)
	if sound:
		chime.play()


func sync(alert := true) -> void:
	if phone == null:
		return
	var entries := contacts()
	var newest := {}
	var newest_contact := {}
	var discovered := {}
	var stamp := str(phone.game.resident_messages.own_meetup())
	for key: String in entries:
		var entry: Dictionary = entries[key]
		stamp += "%s:%d:%d:" % [key, entry.read, latest(entry)]
		for message: Dictionary in entry.thread:
			if not message.outgoing and int(message.id) > int(newest.get("id", last_message)):
				newest = message
				newest_contact = entry
		if not known.has(key):
			discovered = entry
		known[key] = true
	if not newest.is_empty():
		last_message = int(newest.id)
	if alert and not phone.do_not_disturb:
		if not newest.is_empty() and (not phone.opened or phone.screen != "Resident thread" or id != Stock.CUSTOMERS[int(newest_contact.index)]):
			show_toast(newest_contact, str(newest.text).left(100), true)
		elif not discovered.is_empty():
			show_toast(discovered, "New contact", false)
	if stamp != signature:
		signature = stamp
		if phone.opened and phone.screen in ["Home", "Messages", "Contacts", "Resident thread"]:
			phone.show_screen(phone.screen)
