extends RefCounted

const MenuTheme = preload("res://game_menu_theme.gd")
const NOTES_DIR := "res://release-notes"
const POPUP_SIZE := Vector2(704, 482)
const POPUP_GUTTER := Vector2(32, 32)
const DESCRIPTION_SIZE := 14


static func latest_release() -> Dictionary:
	var history := release_history()
	return history.front() if not history.is_empty() else {}


static func release_history() -> Array[Dictionary]:
	var releases: Array[Dictionary] = []
	for file_name in DirAccess.get_files_at(NOTES_DIR):
		if not file_name.ends_with(".json"):
			continue
		var file := FileAccess.open(NOTES_DIR.path_join(file_name), FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary and parsed.get("player_facing", false) and int(parsed.get("pr", 0)) > 0:
			releases.append(parsed)
	releases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("pr", 0)) > int(b.get("pr", 0)))
	return releases


static func version_text(release: Dictionary = {}) -> String:
	var data := release if not release.is_empty() else latest_release()
	var number := int(data.get("pr", 0))
	return "Game PR #%d" % number if number > 0 else "Game PR #—"


static func show_popup(parent: Node, on_back: Callable) -> bool:
	var releases := release_history()
	if releases.is_empty():
		return false
	var overlay := Control.new()
	overlay.name = "GameReleasePopup"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(overlay)
	var shade := ColorRect.new()
	shade.color = MenuTheme.SCRIM
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var frame := PanelContainer.new()
	var panel_style := MenuTheme.box(MenuTheme.CREAM, MenuTheme.SAND, 15, 24)
	panel_style.content_margin_top = 14
	panel_style.content_margin_bottom = 14
	frame.add_theme_stylebox_override("panel", panel_style)
	center.add_child(frame)
	var resize_frame := func():
		frame.custom_minimum_size = (center.size - POPUP_GUTTER).clamp(Vector2.ZERO, POPUP_SIZE)
	center.resized.connect(resize_frame)
	resize_frame.call()

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	frame.add_child(content)
	var eyebrow := MenuTheme.text("RICH’S HOUSEBOAT  ·  %s" % version_text(releases.front()), 15, MenuTheme.ORANGE, true)
	eyebrow.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(eyebrow)
	var title := MenuTheme.text("What’s Been Added?", 34, MenuTheme.NAVY, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title)
	content.add_child(entry_divider())

	var history := ScrollContainer.new()
	history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	history.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	history.add_theme_constant_override("scrollbar_h_separation", 10)
	content.add_child(history)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_theme_constant_override("separation", 8)
	history.add_child(entries)

	var description_font := SystemFont.new()
	description_font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "sans-serif"])
	for entry in releases:
		if entries.get_child_count() > 0:
			entries.add_child(entry_divider())
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 3)
		entries.add_child(section)
		section.add_child(MenuTheme.text(version_text(entry), 16, MenuTheme.ORANGE, true))
		for item in entry.get("bullets", []):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			section.add_child(row)
			var marker := MenuTheme.text("•", DESCRIPTION_SIZE, MenuTheme.MUTED)
			marker.add_theme_font_override("font", description_font)
			marker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(marker)
			var line := MenuTheme.text(str(item), DESCRIPTION_SIZE)
			line.add_theme_font_override("font", description_font)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(line)

	var button := MenuTheme.button("Back", &"MainAction", "back", 50)
	content.add_child(button)
	button.pressed.connect(func():
		overlay.queue_free()
		on_back.call())
	button.call_deferred("grab_focus")
	return true


static func entry_divider() -> HSeparator:
	var divider := HSeparator.new()
	divider.theme = MenuTheme.get_theme()
	return divider
