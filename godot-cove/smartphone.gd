extends Control

const DESIGNS := ["Classic", "Modern", "Minimalist"]
const KEYS := [KEY_U, KEY_O]
const COLORS := [Color("#152032"), Color("#15213c"), Color("#17191f")]
const ACCENTS := [Color("#61c6b4"), Color("#98baff"), Color("#dedee6")]
const WALLPAPERS := ["Design default", "Ottawa River", "Evening"]

var game: Node3D
var profile := ConfigFile.new()
var save_path: String
var contact := false
var messages: Array = []
var unread := 0
var design := 0
var wallpaper := 0
var key_index := 0
var do_not_disturb := false
var opened := false
var preview := false
var preview_design := 0
var old_mouse: Input.MouseMode
var slide: Tween
var body: VBoxContainer
var panel: PanelContainer
var clock_label: Label
var notice: Label
var notice_timer: Timer
var clock_timer: Timer
var screen := "Home"
var gallery_index := 0
var handset: Control
var glass: PanelContainer
var travel := 1.0
var navigation: Tween
var icons: Dictionary = {}
var font := SystemFont.new()
const PHONE_SIZE := Vector2(292, 504)
const WEATHER = preload("res://river_weather.gd")
const APP_NAMES := ["Contacts", "Messages", "Camera", "Weather", "Banking", "Calendar", "Notes"]
const APP_COLORS := ["#3f797e", "#248360", "#445477", "#426dc4", "#7762b2", "#a34958", "#a56a35"]
const ICON_PATHS := [
	'<circle cx="12" cy="8" r="3"/><path d="M5 20v-2a7 7 0 0 1 14 0v2"/>',
	'<path d="M3 5h18v12H10l-5 4v-4H3z"/><path d="M7 9h10m-10 4h6"/>',
	'<path d="M3 7h5l2-3h4l2 3h5v13H3z"/><circle cx="12" cy="13" r="3"/>',
	'<path d="M8 18h11a3 3 0 0 0 0-6h-1a5 5 0 0 0-9-2 4 4 0 1 0-1 8zM7 3v2M2 8h2m0-4 1 1"/>',
	'<path d="m3 9 9-5 9 5zm2 10h14M7 10v6m5-6v6m5-6v6"/>',
	'<rect x="4" y="6" width="16" height="14" rx="2"/><path d="M4 10h16M8 4v4m8-4v4m-8 6h3m2 0h3m-8 3h3"/>',
	'<path d="M5 3h14v18H5zm4 5h6m-6 4h6m-6 4h4"/>'
]


func setup(world: Node3D, identity: String) -> void:
	game = world
	save_path = "user://smartphone_%s.cfg" % identity.sha256_text()
	profile.load(save_path)
	do_not_disturb = bool(profile.get_value("phone", "do_not_disturb", false))
	contact = bool(profile.get_value("phone", "contact", false))
	messages = profile.get_value("phone", "messages", [])
	unread = clampi(int(profile.get_value("phone", "unread", 0)), 0, messages.size())
	design = clampi(int(profile.get_value("phone", "design", 0)), 0, DESIGNS.size() - 1)
	wallpaper = clampi(int(profile.get_value("phone", "wallpaper", 0)), 0, WALLPAPERS.size() - 1)
	key_index = clampi(int(profile.get_value("phone", "key", 0)), 0, KEYS.size() - 1)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans"])
	var phone_theme := Theme.new()
	phone_theme.default_font = font
	phone_theme.default_font_size = 15
	theme = phone_theme
	handset = Control.new()
	handset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(handset)
	panel = PanelContainer.new()
	handset.add_child(panel)
	panel.size = PHONE_SIZE
	panel.clip_contents = true
	resized.connect(update_placement)
	update_placement()
	notice = Label.new()
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(notice)
	notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	notice.offset_left = -450
	notice.offset_right = -18
	notice.hide()
	notice_timer = Timer.new()
	notice_timer.one_shot = true
	add_child(notice_timer)
	notice_timer.timeout.connect(notice.hide)
	clock_timer = Timer.new()
	clock_timer.wait_time = 1.0
	add_child(clock_timer)
	clock_timer.timeout.connect(update_clock)
	panel.hide()


func toggle_key() -> Key:
	return KEYS[key_index]


func save_phone() -> void:
	profile.set_value("phone", "contact", contact)
	profile.set_value("phone", "messages", messages)
	profile.set_value("phone", "unread", unread)
	profile.set_value("phone", "design", design)
	profile.set_value("phone", "wallpaper", wallpaper)
	profile.set_value("phone", "key", key_index)
	profile.set_value("phone", "do_not_disturb", do_not_disturb)
	var result := profile.save(save_path)
	if result != OK:
		push_warning("Could not save smartphone data (%s)." % error_string(result))


func show_phone(as_preview := false) -> void:
	old_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened = true
	preview = as_preview
	preview_design = design
	show_screen("Design Preview" if preview else "Home")
	panel.show()
	clock_timer.start()
	animate_to(0.0)


func close_phone() -> void:
	opened = false
	preview = false
	clock_timer.stop()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = old_mouse
	animate_to(1.0)


func update_placement() -> void:
	var fit := minf(1.0, minf((size.y - 28.0) / PHONE_SIZE.y, (size.x - 28.0) / PHONE_SIZE.x))
	fit = maxf(.12, fit)
	handset.scale = Vector2.ONE * fit
	handset.position = Vector2(size.x - PHONE_SIZE.x * fit - 14, lerpf(size.y - PHONE_SIZE.y * fit - 14, size.y + 12, travel))


func set_travel(value: float) -> void:
	travel = value
	update_placement()


func animate_to(target: float) -> void:
	if slide != null:
		slide.kill()
	slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.tween_method(set_travel, travel, target, .26)
	slide.tween_callback(func():
		if not opened:
			panel.hide())


func update_clock() -> void:
	var minute := posmod(floori(float(game.campaign.ledger.state.work_minutes)), 1440)
	clock_label.text = "%02d:%02d" % [floori(minute / 60.0), minute % 60]


func meet_shannon() -> void:
	if contact:
		return
	contact = true
	add_message("Shannon", "It's Shannon from Public Works. Save my number for mowing work.")


func mowing_offered(day: int, commercial: bool) -> void:
	var offer := "%d:%d" % [day, int(commercial)]
	if profile.get_value("phone", "last_offer", "") == offer:
		return
	profile.set_value("phone", "last_offer", offer)
	add_message("Shannon", "Commercial mowing route available ($60)." if commercial else "Today's mowing route is available ($20).")


func add_message(sender: String, content: String) -> void:
	var minute := posmod(floori(float(game.campaign.ledger.state.work_minutes)), 1440)
	messages.append({"sender": sender, "text": content, "time": "%02d:%02d" % [floori(minute / 60.0), minute % 60]})
	if messages.size() > 100:
		messages.pop_front()
	if sender != "You" and (not opened or screen != "Conversation"):
		unread = mini(unread + 1, messages.size())
		if not do_not_disturb:
			notice.text = "%s  •  New message" % sender
			notice.show()
			notice_timer.start(4.0)
	save_phone()
	if opened:
		show_screen(screen)


func show_screen(page: String) -> void:
	screen = page
	var appearance := preview_design if preview else design
	if navigation != null:
		navigation.kill()
	if is_instance_valid(glass):
		panel.remove_child(glass)
		glass.queue_free()
	var frame := surface(Color("#101219"), 35, 8)
	frame.border_color = [Color("#748593"), Color("#9dafd1"), Color("#545861")][appearance]
	frame.set_border_width_all(2)
	frame.shadow_color = Color(0, 0, 0, .5)
	frame.shadow_size = 7
	panel.add_theme_stylebox_override("panel", frame)
	glass = PanelContainer.new()
	panel.add_child(glass)
	glass.add_theme_stylebox_override("panel", surface(COLORS[appearance], 27, 10))
	var column := VBoxContainer.new()
	glass.add_child(column)
	column.add_theme_constant_override("separation", 5)

	var status := HBoxContainer.new()
	column.add_child(status)
	clock_label = label(status, "", 14)
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	update_clock()
	var sensor := PanelContainer.new()
	sensor.add_theme_stylebox_override("panel", surface(Color("#08090b"), 9, 3))
	status.add_child(sensor)
	var sensors := label(sensor, "━  ●", 11)
	sensors.autowrap_mode = TextServer.AUTOWRAP_OFF
	sensors.add_theme_color_override("font_color", Color("#8190ab"))
	var indicators := label(status, "▂▃▅  ▰", 13)
	indicators.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	indicators.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	scroll.add_child(body)
	if page != "Home":
		var title := HBoxContainer.new()
		body.add_child(title)
		button(title, "‹", func(): show_screen("Messages" if page == "Conversation" else "Home"))
		label(title, "Shannon Lapping" if page == "Conversation" else page, 22)
	match page:
		"Home":
			build_home(appearance)
		"Contacts":
			build_contacts()
		"Messages":
			if contact and not messages.is_empty():
				var recent: Dictionary = messages.back()
				var summary := "%s\n%s  ·  %s" % ["Shannon Lapping", recent.time, str(recent.text).left(27)]
				contact_row(summary, func(): show_screen("Conversation"))
				if unread > 0:
					label(body, "%d unread" % unread, 13)
			else:
				label(body, "No conversations yet")
		"Conversation":
			if unread > 0:
				unread = 0
				save_phone()
			for message: Dictionary in messages:
				var bubble := card(body, Color("#2b527f") if message.sender == "You" else Color("#293548"))
				var group := VBoxContainer.new()
				bubble.add_child(group)
				label(group, "%s   %s" % [message.sender, message.time], 12)
				label(group, str(message.text), 15)
			job_actions()
			scroll.set_deferred("scroll_vertical", 100000)
		"Camera":
			build_camera()
		"Weather":
			var weather: Dictionary = game.campaign.ledger.state.weather
			var kind := clampi(int(weather.get("kind", 0)), 0, WEATHER.NAMES.size() - 1)
			label(body, WEATHER.NAMES[kind], 27)
			var outlook := PackedStringArray()
			for next: int in WEATHER.NEXT[kind]:
				outlook.append(WEATHER.NAMES[next])
			label(card(body), "Possible next conditions\n" + ", ".join(outlook))
		"Calendar":
			label(card(body), game.shannon_job.calendar.text, 21)
			if game.shannon_job.phone_offer_available():
				label(card(body), "Today  ·  Public Works mowing offer")
		"Banking":
			label(body, "Campaign balance", 14)
			label(card(body), "$%.2f" % (game.campaign.ledger.wallet_cents() / 100.0), 30)
		"Notes":
			build_notes()
		"Design Preview":
			build_preview(appearance)
	var home := button(column, "", func(): show_screen("Home"))
	home.tooltip_text = "Home"
	home.flat = true
	home.custom_minimum_size = Vector2(94, 24)
	home.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var gesture := Panel.new()
	gesture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(gesture)
	gesture.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	gesture.offset_left = -29
	gesture.offset_right = 29
	gesture.offset_top = -2
	gesture.offset_bottom = 2
	gesture.add_theme_stylebox_override("panel", surface(ACCENTS[appearance], 3, 0))
	body.modulate.a = .72
	navigation = create_tween()
	navigation.tween_property(body, "modulate:a", 1.0, .14)


func build_home(appearance: int) -> void:
	var wall := PanelContainer.new()
	wall.add_theme_stylebox_override("panel", surface(Color("#0e1727"), 18, 8))
	wall.custom_minimum_size.y = 102
	body.add_child(wall)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture = game.river.day_sky
	image.modulate = [Color("#a7c6cb"), Color("#c5caff"), Color("#7b8593")][appearance]
	if wallpaper > 0:
		image.modulate = [Color.WHITE, Color("#86bfcc"), Color("#886a9c")][wallpaper]
	wall.add_child(image)
	var date := label(wall, "Deep River", 19)
	date.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	date.add_theme_color_override("font_shadow_color", Color.BLACK)
	date.add_theme_constant_override("shadow_offset_y", 2)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 7)
	body.add_child(grid)
	for index in APP_NAMES.size():
		var app: String = APP_NAMES[index]
		var tile := VBoxContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		var icon := button(tile, "", func(): show_screen(app))
		icon.tooltip_text = app
		icon.custom_minimum_size = Vector2(49, 48)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.icon = app_icon(index)
		var tile_color: Color = Color(APP_COLORS[index]) if appearance == 1 else COLORS[appearance].lightened(.19 if appearance == 0 else .08)
		icon.add_theme_stylebox_override("normal", surface(tile_color, [10, 15, 12][appearance], 6))
		var caption := label(tile, app, 11)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if app == "Messages" and unread > 0:
			var badge := PanelContainer.new()
			badge.position = Vector2(34, -3)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_stylebox_override("panel", surface(Color("#a62642"), 10, 3))
			icon.add_child(badge)
			label(badge, str(unread), 11)
	if preview:
		button(body, "Back to design preview", func(): show_screen("Design Preview"))


func app_icon(index: int) -> Texture2D:
	if not icons.has(index):
		var image := Image.new()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % ICON_PATHS[index])
		icons[index] = ImageTexture.create_from_image(image)
	return icons[index]


func build_contacts() -> void:
	if contact:
		contact_row("Shannon Lapping\nPublic Works · Acquaintance", func(): show_screen("Conversation"))
	else:
		label(body, "Talk to Shannon at Public Works to add her contact.")
	var roster: Dictionary = game.campaign.crew.people
	for peer: Variant in roster:
		if int(peer) != game.campaign.crew.my_id():
			label(card(body), "%s\nCrew member" % str(roster[peer].name))


func contact_row(text: String, action: Callable) -> void:
	var row := HBoxContainer.new()
	card(body).add_child(row)
	var avatar := PanelContainer.new()
	avatar.add_theme_stylebox_override("panel", surface(Color("#466587"), 20, 6))
	row.add_child(avatar)
	label(avatar, "SL", 15)
	var contact_button := button(row, text, action)
	contact_button.flat = true
	contact_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	contact_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	contact_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func build_camera() -> void:
	var gallery := "user://river_album"
	var photos := PackedStringArray()
	if DirAccess.dir_exists_absolute(gallery):
		for filename: String in DirAccess.get_files_at(gallery):
			if filename.begins_with("River ") and filename.ends_with(".png"):
				photos.append(filename)
	photos.reverse()
	if not photos.is_empty():
		gallery_index = clampi(gallery_index, 0, photos.size() - 1)
		var photo := Image.load_from_file(gallery.path_join(photos[gallery_index]))
		if photo != null and not photo.is_empty():
			photo.resize(256, maxi(1, roundi(256.0 * photo.get_height() / photo.get_width())), Image.INTERPOLATE_BILINEAR)
			var view := TextureRect.new()
			view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			view.custom_minimum_size.y = 150
			view.texture = ImageTexture.create_from_image(photo)
			body.add_child(view)
		var controls := HBoxContainer.new()
		body.add_child(controls)
		button(controls, "‹", func():
			gallery_index -= 1
			show_screen("Camera")).disabled = gallery_index == 0
		label(controls, "%d / %d" % [gallery_index + 1, photos.size()], 14).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button(controls, "›", func():
			gallery_index += 1
			show_screen("Camera")).disabled = gallery_index == photos.size() - 1
	else:
		label(body, "Your river album is empty.")
	button(body, "Take photo", func():
		gallery_index = 0
		close_phone()
		game.campaign.crewplay.snapshot_requested = true)

func build_notes() -> void:
	var notes := TextEdit.new()
	notes.custom_minimum_size.y = 215
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.text = str(profile.get_value("phone", "notes", ""))
	body.add_child(notes)
	button(body, "Save notes", func():
		profile.set_value("phone", "notes", notes.text)
		save_phone()
		show_screen("Home"))


func build_preview(appearance: int) -> void:
	choice("Design", DESIGNS, appearance, func(index: int):
		preview_design = index
		preview = true
		show_screen("Home"))
	button(body, "Preview home", func(): show_screen("Home"))
	button(body, "Apply design", func():
		design = preview_design
		save_phone()
		show_screen("Home"))
	choice("Wallpaper", WALLPAPERS, wallpaper, func(index: int):
		wallpaper = index
		save_phone()
		show_screen("Home"))
	choice("Open phone", ["U", "O"], key_index, func(index: int):
		key_index = index
		save_phone())
	var quiet := CheckButton.new()
	quiet.text = "Do Not Disturb"
	quiet.button_pressed = do_not_disturb
	quiet.toggled.connect(func(enabled: bool):
		do_not_disturb = enabled
		if enabled:
			notice.hide()
		save_phone())
	body.add_child(quiet)


func surface(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style


func card(parent: Control, color := Color("#263245")) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override("panel", surface(color, 12, 10))
	parent.add_child(result)
	return result

func job_actions() -> void:
	if not contact or not game.shannon_job.phone_offer_available():
		return
	var actions := HBoxContainer.new()
	body.add_child(actions)
	button(actions, "Accept route", func():
		if game.shannon_job.respond_to_phone_offer(true):
			add_message("You", "I'll take the route.")
		else:
			add_message("Shannon", "That route is no longer available."))
	button(actions, "Decline", func():
		if game.shannon_job.respond_to_phone_offer(false):
			add_message("You", "I'll pass for now."))


func button(parent: Control, title: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = title
	var appearance := preview_design if preview else design
	item.custom_minimum_size.y = [32, 39, 32][appearance]
	var tile := StyleBoxFlat.new()
	tile.bg_color = COLORS[appearance].lightened(.10)
	tile.set_corner_radius_all([5, 15, 0][appearance])
	tile.content_margin_left = 8
	tile.content_margin_right = 8
	item.add_theme_stylebox_override("normal", tile)
	item.add_theme_color_override("font_color", ACCENTS[appearance])
	item.pressed.connect(action)
	parent.add_child(item)
	return item


func label(parent: Control, title: String, size := 16) -> Label:
	var item := Label.new()
	item.text = title
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", size)
	parent.add_child(item)
	return item


func choice(title: String, options: Array, selected: int, action: Callable) -> void:
	label(body, title)
	var option := OptionButton.new()
	for entry: String in options:
		option.add_item(entry)
	option.select(selected)
	option.item_selected.connect(action)
	body.add_child(option)
