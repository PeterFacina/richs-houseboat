extends SceneTree

var failures := 0


func verify_badges(phone: Control, screenshots: String) -> void:
	var original: Vector2 = phone.size
	var saved_count: int = phone.unread
	for viewport in [Vector2(640, 360), original]:
		phone.size = viewport
		phone.update_placement()
		phone.unread = 1
		phone.show_screen("Home")
		await process_frame
		await process_frame
		var icon: Button
		for candidate in phone.body.find_children("*", "Button", true, false):
			if candidate.tooltip_text == "Messages":
				icon = candidate
				break
		var badge := icon.get_node_or_null("NotificationBadge") as Label
		check(badge != null and badge.visible and badge.text == "1", "The Messages tile shows its unread count")
		if badge == null:
			continue
		check(badge.size.is_equal_approx(Vector2(20, 20)), "Single-digit badge stays round at each phone scale")
		check(is_equal_approx(badge.position.x + badge.size.x, icon.size.x + 6.0) and badge.position.y == -6.0,
			"Badge straddles the top-right corner of the icon")
		check(badge.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and badge.vertical_alignment == VERTICAL_ALIGNMENT_CENTER,
			"Badge text is centered")
		phone.set_notification_badge(icon, 12)
		await process_frame
		check(badge.size.x > 20.0 and badge.size.y == 20.0, "Double-digit badge widens without growing taller")
		if not screenshots.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(screenshots.path_join("Badge-%d.png" % viewport.x))
		phone.set_notification_badge(icon, 0)
		check(not badge.visible, "A badge with no unread messages is hidden")
	phone.unread = saved_count
	phone.size = original
	phone.update_placement()


func _initialize() -> void:
	exercise.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func exercise() -> void:
	if not "houseboat-phone-" in OS.get_user_data_dir().to_lower():
		push_error("Use an isolated APPDATA directory containing houseboat-phone-.")
		quit(2)
		return
	var game = load("res://game_world.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var phone = game.phone
	check(phone.toggle_key() == KEY_U, "Wrong default phone binding")
	check(not phone.opened and not phone.contact, "Fresh phone should be closed and empty")
	game.cheats.phone_preview_requested.emit()
	check(phone.opened and phone.preview and not paused, "Cheat preview should open without pausing")
	var designs: OptionButton
	for child in phone.body.get_children():
		if child is OptionButton:
			designs = child
			break
	check(designs != null and designs.item_count == 3, "Three design options missing")
	if designs != null:
		designs.item_selected.emit(2)
		check(phone.preview_design == 2 and phone.design == 0, "Preview replaced the saved design")
	await create_timer(.3).timeout
	check(phone.screen == "Home" and phone.icons.has(0) and phone.icons.has(6), "Preview should show seven graphical app icons")
	check(phone.panel.get_child_count() == 1, "Switching pages should replace the previous screen")
	var screenshot_dir := OS.get_environment("HOUSEBOAT_PHONE_CAPTURES")
	if not screenshot_dir.is_empty() and DisplayServer.get_name() != "headless":
		for index in phone.DESIGNS.size():
			phone.preview_design = index
			phone.show_screen("Home")
			await create_timer(.24).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(screenshot_dir.path_join(phone.DESIGNS[index] + ".png"))
	var original_size: Vector2 = phone.size
	phone.size = Vector2(640, 360)
	phone.update_placement()
	check(phone.handset.scale.x < 1.0 and phone.handset.position.y >= 0.0, "Phone should fit a compact viewport")
	phone.size = original_size
	phone.update_placement()
	phone.show_screen("Contacts")
	var empty_results: VBoxContainer = phone.body.get_node("ContactResults")
	check(empty_results.get_child_count() == 1 and empty_results.get_child(0).get_child(0).get_child(0).text == "No contacts yet", "Missing empty Contacts state")
	phone.close_phone()
	await create_timer(.3).timeout
	check(not phone.panel.visible and phone.clock_timer.is_stopped(), "Closed phone still visible or ticking")

	var shannon = game.shannon_job
	shannon.interact()
	check(phone.contact and phone.unread == 2, "Talk should add Shannon and queue greeting and offer")
	check(phone.notice.visible and phone.messages.size() == 2, "Incoming message notification or thread missing")
	check(shannon.phone_offer_available(), "Host mowing offer should be available")
	game.campaign.crew.mode = "guest"
	check(not shannon.respond_to_phone_offer(true), "Guest must not accept the host's mowing offer")
	game.campaign.crew.mode = "solo"
	check(shannon.respond_to_phone_offer(false), "Host should be able to decline")
	shannon.interact()
	check(phone.messages.size() == 2, "Reoffering the same route should respect the message cooldown")
	check(shannon.respond_to_phone_offer(true), "Host should be able to accept a current offer")
	check(shannon.status == shannon.Status.CUTTING, "Acceptance should start the canonical mowing job")
	check(not shannon.respond_to_phone_offer(true), "Accepted offer should not start twice")

	shannon.status = shannon.Status.RETURNING
	shannon.interact()
	var payments: Array = phone.profile.get_value("phone", "mowing_payments", [])
	check(payments.size() == 1 and int(payments[0].amount) > 0, "Validated payment did not appear in Banking")
	shannon.interact()
	check(phone.profile.get_value("phone", "mowing_payments", []).size() == 1, "Mowing payment was recorded twice")
	phone.show_phone()
	await verify_badges(phone, screenshot_dir)
	phone.show_screen("Contacts")
	var search: LineEdit = phone.body.get_node("ContactSearch")
	var results: VBoxContainer = phone.body.get_node("ContactResults")
	search.text_changed.emit("Public Works")
	check(results.get_child(0).get_child(0) is HBoxContainer, "Occupation search missed Shannon")
	search.text_changed.emit("Unknown contact")
	check(results.get_child(0).get_child(0).get_child(0).text == "No matches", "Unmatched search did not show empty state")
	search.text_changed.emit("")
	var message_button: Button = results.get_child(0).get_child(0).get_child(2)
	message_button.pressed.emit()
	check(phone.screen == "Conversation" and phone.unread == 0, "Contact message button did not open the conversation")
	for page in phone.APP_NAMES:
		phone.show_screen(page)
		await process_frame
		await process_frame
		check(phone.app_title.size.x > 100 and phone.app_title.size.y < 45, "App title wrapped or collapsed: " + page)
		check(phone.app_back.size.y < 40, "App back button stretched: " + page)
		if page == "Banking":
			var amount: Label = phone.body.get_child(2).get_child(0).get_child(1)
			check(amount.size.x >= amount.get_minimum_size().x and amount.size.y < 36, "Payment amount wrapped")
		if not screenshot_dir.is_empty() and DisplayServer.get_name() != "headless":
			await create_timer(.16).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(screenshot_dir.path_join(page + ".png"))
	phone.show_screen("Messages")
	check(phone.unread == 0, "The opened contact conversation should remain read")
	phone.show_screen("Conversation")
	check(phone.unread == 0 and not paused, "Reading should clear unread without pausing")
	phone.show_screen("Camera")
	check(phone.screen == "Camera", "Camera page did not open")
	if DisplayServer.get_name() != "headless":
		await game.campaign.crewplay.take_picture()
		check(not DirAccess.get_files_at("user://river_album").is_empty(), "Camera did not write a river photo")
		phone.show_screen("Camera")
		var has_photo := false
		for child in phone.body.get_children():
			if child is TextureRect and child.texture != null:
				has_photo = true
		check(has_photo, "Camera did not display a saved photo")
	phone.close_phone()
	var existing = load("res://smartphone.tscn").instantiate()
	root.add_child(existing)
	existing.setup(game, game.campaign.crew.local_profile)
	check(existing.contact and existing.messages.size() == phone.messages.size() and existing.unread == 0, "Phone state did not reload")
	var other = load("res://smartphone.tscn").instantiate()
	root.add_child(other)
	other.setup(game, "different-phone-player")
	check(not other.contact and other.messages.is_empty(), "Phone data leaked across identities")
	existing.queue_free()
	other.queue_free()
	game.queue_free()
	await process_frame
	print("Smartphone preview, contact, notification, mowing acceptance and persistence checked.")
	quit(1 if failures else 0)
