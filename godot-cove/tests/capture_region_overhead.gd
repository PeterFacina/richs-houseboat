extends SceneTree

const MANIFEST := "res://deep_river/regions/deep_river.json"
const RIVER := "res://deep_river/river.json"
const HIGHWAY := [13, 15, 44, 2, 8, 7, 3]
const OUTPUT_SIZE := Vector2i(1200, 1600)

class RegionMap extends Control:
	const MINIMUM := Vector2(12000, 9200)
	const MAXIMUM := Vector2(22176, 17248)
	const MAP_RECT := Rect2(50, 170, 1100, 870)
	var manifest: Dictionary
	var river: Dictionary
	var font: Font

	func project(point: Vector2) -> Vector2:
		return MAP_RECT.position + Vector2((point.x - MINIMUM.x) / (MAXIMUM.x - MINIMUM.x) * MAP_RECT.size.x,
			(point.y - MINIMUM.y) / (MAXIMUM.y - MINIMUM.y) * MAP_RECT.size.y)

	func old_map(point: Vector2) -> Vector2:
		return MAP_RECT.position + Vector2((point.x - 50.0) / 1500.0 * MAP_RECT.size.x,
			(point.y - 100.0) / 850.0 * MAP_RECT.size.y)

	func line_from_source(source: Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for raw: Array in source:
			result.append(project(Vector2(float(raw[0]), float(raw[1]))))
		return result

	func text(at: Vector2, value: String, size := 24, color := Color("17211b")) -> void:
		draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, Vector2(OUTPUT_SIZE)), Color("e5eadc"))
		var far_water := PackedVector2Array()
		for point in [Vector2(0, 0), Vector2(1600, 0), Vector2(1600, 420), Vector2(1330, 465),
			Vector2(1080, 460), Vector2(820, 395), Vector2(610, 300), Vector2(390, 160), Vector2(0, 85)]:
			far_water.append(old_map(point))
		draw_colored_polygon(far_water, Color("8bc5df"))
		var channel := PackedVector2Array()
		for point in [Vector2(370, 30), Vector2(500, 155), Vector2(675, 270), Vector2(875, 350),
			Vector2(1100, 395), Vector2(1350, 390), Vector2(1600, 350)]:
			channel.append(old_map(point))
		draw_polyline(channel, Color("73b9d8"), 150.0, true)
		dashed_rect(MAP_RECT, Color("d9822b"))
		var highway := PackedVector2Array()
		for index: int in HIGHWAY:
			highway.append_array(line_from_source(river.streets[index]))
		draw_polyline(highway, Color("606a60"), 13.0, true)
		draw_polyline(highway, Color("f2cc62"), 4.0, true)
		var boundary := line_from_source(manifest.playable_boundary.polygon_xz)
		draw_colored_polygon(boundary, Color(0.42, 0.65, 0.35, 0.24))
		boundary.append(boundary[0])
		draw_polyline(boundary, Color("174ea6"), 9.0, true)
		text(Vector2(58, 64), "Deep River", 46)
		text(Vector2(58, 110), "Final playable region", 35, Color("294337"))
		text(Vector2(60, 145), "Screenshot boundary · source-world metres", 22, Color("52665b"))
		place(Vector2(18104.1069, 12665.1974), "Marina", Vector2(-112, -20))
		place(Vector2(18622, 13194), "Lamure Beach", Vector2(18, -15))
		place(Vector2(18100, 13700), "Town", Vector2(18, 30))
		place(Vector2(18800, 14500), "Golf + forest", Vector2(18, 30))
		var gateway_number := 1
		for gateway: Dictionary in manifest.gateways:
			var raw: Array = gateway.position_xz
			var at := project(Vector2(float(raw[0]), float(raw[1])))
			draw_circle(at, 18.0, Color("3b3320"))
			draw_circle(at, 13.0, Color("ffd24a"))
			text(at + Vector2(-7, 9), str(gateway_number), 23, Color("241d0b"))
			gateway_number += 1
		text(Vector2(62, 1028), "Orange dashed line: physical terrain/scenery apron", 20, Color("9a521b"))
		detail_panel(Rect2(50, 1100, 1100, 205), "ROAD GATEWAYS", [manifest.gateways[0], manifest.gateways[1]], 1)
		detail_panel(Rect2(50, 1330, 1100, 205), "RIVER GATEWAYS", [manifest.gateways[2], manifest.gateways[3]], 3)
		text(Vector2(55, 1575), "Yellow marker = working Yes/No travel prompt · two-way regional loading", 21, Color("52665b"))

	func dashed_rect(rect: Rect2, color: Color) -> void:
		for x in range(int(rect.position.x), int(rect.end.x), 28):
			draw_line(Vector2(x, rect.position.y), Vector2(mini(x + 15, int(rect.end.x)), rect.position.y), color, 5)
			draw_line(Vector2(x, rect.end.y), Vector2(mini(x + 15, int(rect.end.x)), rect.end.y), color, 5)
		for y in range(int(rect.position.y), int(rect.end.y), 28):
			draw_line(Vector2(rect.position.x, y), Vector2(rect.position.x, mini(y + 15, int(rect.end.y))), color, 5)
			draw_line(Vector2(rect.end.x, y), Vector2(rect.end.x, mini(y + 15, int(rect.end.y))), color, 5)

	func detail_panel(rect: Rect2, heading: String, gateways: Array, first_number: int) -> void:
		draw_rect(rect, Color("f8f8f4"))
		text(rect.position + Vector2(24, 38), heading, 25, Color("294337"))
		for index in gateways.size():
			var gateway: Dictionary = gateways[index]
			var x := rect.position.x + 28.0 + index * 540.0
			var y := rect.position.y + 86.0
			draw_circle(Vector2(x + 17, y - 8), 18.0, Color("3b3320"))
			draw_circle(Vector2(x + 17, y - 8), 13.0, Color("ffd24a"))
			text(Vector2(x + 10, y), str(first_number + index), 23, Color("241d0b"))
			var destination := str(gateway.destination_region).replace("_", " ").capitalize()
			text(Vector2(x + 52, y), "To %s" % destination, 25)
			var raw: Array = gateway.position_xz
			text(Vector2(x + 52, y + 34), "%.0f, %.0f m" % [float(raw[0]), float(raw[1])], 20, Color("52665b"))
			text(Vector2(x + 52, y + 68), "Playable destination · return route", 19, Color("2f6b45"))

	func place(source: Vector2, label: String, offset: Vector2) -> void:
		var at := project(source)
		draw_circle(at, 7.0, Color("233129"))
		text(at + offset, label, 21)


func _initialize() -> void:
	call_deferred("capture")


func capture() -> void:
	var output := "res://../docs/evidence/pr-162-deep-river-region-mobile.png"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	var viewport := SubViewport.new()
	viewport.size = OUTPUT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.transparent_bg = false
	root.add_child(viewport)
	var map := RegionMap.new()
	map.size = Vector2(OUTPUT_SIZE)
	map.manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	map.river = JSON.parse_string(FileAccess.get_file_as_string(RIVER))
	map.font = ThemeDB.fallback_font
	viewport.add_child(map)
	map.queue_redraw()
	await process_frame
	await process_frame
	var image := viewport.get_texture().get_image()
	var absolute := ProjectSettings.globalize_path(output)
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var error := image.save_png(absolute)
	if error != OK:
		push_error("REGION_MAP_CAPTURE FAIL png=%s" % error)
		quit(1)
		return
	print("REGION_MAP_CAPTURE PASS path=", absolute, " size=", image.get_width(), "x", image.get_height())
	quit(0)
