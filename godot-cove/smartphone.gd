extends Control

const DESIGNS := ["Field", "Modern", "Minimalist"]
const KEYS := [KEY_U, KEY_O]
const COLORS := [Color("#213b36"), Color("#263457"), Color("#17191f")]
const ACCENTS := [Color("#aed58f"), Color("#a7c7ff"), Color("#dedee6")]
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
	panel = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_left = -327
	panel.offset_right = -18
	panel.offset_top = 12
	panel.offset_bottom = 422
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
	show_screen("Settings" if preview else "Home")
	panel.show()
	clock_timer.start()
	animate_to(-428.0)


func close_phone() -> void:
	opened = false
	preview = false
	clock_timer.stop()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = old_mouse
	animate_to(12.0)


func animate_to(top: float) -> void:
	if slide != null:
		slide.kill()
	slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.tween_property(panel, "offset_top", top, .24)
	slide.tween_property(panel, "offset_bottom", top + 410.0, .24)
	slide.chain().tween_callback(func():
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
	if sender != "You" and (not opened or screen != "Messages"):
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
	if body != null:
		panel.remove_child(body)
		body.queue_free()
	var style := StyleBoxFlat.new()
	style.bg_color = COLORS[appearance] if wallpaper == 0 else [Color(), Color("#123947"), Color("#432b44")][wallpaper]
	style.border_color = ACCENTS[appearance]
	style.set_border_width_all(2 if appearance == 1 else 1)
	style.set_corner_radius_all([8, 26, 3][appearance])
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	clock_label = Label.new()
	clock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(clock_label)
	update_clock()
	button(header, "Home", func(): show_screen("Home"))
	button(header, "Close", close_phone)
	label(body, page if page != "Home" else DESIGNS[appearance], 23)
	match page:
		"Home":
			var grid := GridContainer.new()
			grid.columns = 2
			body.add_child(grid)
			button(grid, "◉  Contacts", func(): show_screen("Contacts"))
			button(grid, "✉  Messages%s" % (" (%d)" % unread if unread > 0 else ""), func(): show_screen("Messages"))
			button(grid, "⌖  Map", func():
				close_phone()
				game.open_chart())
			button(grid, "▤  Jobs", func(): show_screen("Jobs"))
			button(grid, "◈  Skills", func():
				close_phone()
				game.skill_screen.toggle())
			button(grid, "▣  Camera", func():
				close_phone()
				game.campaign.crewplay.snapshot_requested = true)
			button(grid, "☀  Weather", func(): show_screen("Weather"))
			button(grid, "▦  Calendar", func(): show_screen("Calendar"))
			button(grid, "＄  Banking", func(): show_screen("Banking"))
			button(grid, "◉  Players", func(): show_screen("Players"))
			button(grid, "▧  Notes", func(): show_screen("Notes"))
			button(grid, "⚙  Settings", func(): show_screen("Settings"))
		"Contacts":
			label(body, "Shannon Lapping\nPublic Works · Acquaintance" if contact else "Talk to Shannon at Public Works to add a contact.")
			if contact:
				button(body, "Conversation", func(): show_screen("Messages"))
		"Messages":
			if unread > 0:
				unread = 0
				save_phone()
			var scroll := ScrollContainer.new()
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.custom_minimum_size = Vector2(260, 193)
			body.add_child(scroll)
			var thread := VBoxContainer.new()
			thread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(thread)
			if messages.is_empty():
				label(thread, "No messages")
			for message: Dictionary in messages:
				label(thread, "%s  %s" % [message.sender, message.time], 13)
				label(thread, str(message.text))
			scroll.set_deferred("scroll_vertical", 100000)
			job_actions()
		"Jobs":
			label(body, game.shannon_job.route_name if not game.shannon_job.route_name.is_empty() else "Public Works mowing")
			job_actions()
		"Weather":
			var names := preload("res://river_weather.gd").NAMES
			var weather: Dictionary = game.campaign.ledger.state.weather
			label(body, names[clampi(int(weather.get("kind", 0)), 0, names.size() - 1)])
		"Calendar":
			label(body, game.shannon_job.calendar.text)
		"Players":
			var roster: Dictionary = game.campaign.crew.people
			if roster.is_empty():
				label(body, "No active crew")
			for peer: Variant in roster:
				label(body, str(roster[peer].name))
		"Notes":
			var notes := TextEdit.new()
			notes.custom_minimum_size.y = 170
			notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			notes.text = str(profile.get_value("phone", "notes", ""))
			body.add_child(notes)
			button(body, "Save notes", func():
				profile.set_value("phone", "notes", notes.text)
				save_phone()
				show_screen("Home"))
		"Banking":
			label(body, "Campaign funds  $" + ("%0.2f" % (game.campaign.ledger.wallet_cents() / 100.0)))
		"Settings":
			choice("Design", DESIGNS, appearance, func(index: int):
				preview_design = index
				preview = true
				show_screen(screen))
			if preview:
				var preview_actions := HBoxContainer.new()
				body.add_child(preview_actions)
				button(preview_actions, "Preview home", func(): show_screen("Home"))
				button(preview_actions, "Apply design", func():
					design = preview_design
					preview = false
					save_phone()
					show_screen(screen))
			choice("Wallpaper", WALLPAPERS, wallpaper, func(index: int):
				wallpaper = index
				save_phone()
				show_screen(screen))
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


func label(parent: Control, title: String, size := 16) -> void:
	var item := Label.new()
	item.text = title
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", size)
	parent.add_child(item)


func choice(title: String, options: Array, selected: int, action: Callable) -> void:
	label(body, title)
	var option := OptionButton.new()
	for entry: String in options:
		option.add_item(entry)
	option.select(selected)
	option.item_selected.connect(action)
	body.add_child(option)
