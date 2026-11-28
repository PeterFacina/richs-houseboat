extends SceneTree

const MANIFEST := "res://deep_river/regions/deep_river.json"
const RIVER := "res://deep_river/river.json"
const HIGHWAY := [13, 15, 44, 2, 8, 7, 3]

class RegionMap extends Control:
	const MINIMUM := Vector2(12000, 9200)
	const MAXIMUM := Vector2(22176, 17248)
	var manifest: Dictionary
	var river: Dictionary
	var font: Font

	func project(point: Vector2) -> Vector2:
		return Vector2(50.0 + (point.x - MINIMUM.x) / (MAXIMUM.x - MINIMUM.x) * 1500.0,
			100.0 + (point.y - MINIMUM.y) / (MAXIMUM.y - MINIMUM.y) * 850.0)

	func line_from_source(source: Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for raw: Array in source:
			result.append(project(Vector2(float(raw[0]), float(raw[1]))))
		return result

	func text(at: Vector2, value: String, size := 20, color := Color("17211b")) -> void:
		draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, Vector2(1600, 1000)), Color("e5eadc"))
		var far_water := PackedVector2Array([Vector2(0, 0), Vector2(1600, 0), Vector2(1600, 420),
			Vector2(1330, 465), Vector2(1080, 460), Vector2(820, 395), Vector2(610, 300), Vector2(390, 160), Vector2(0, 85)])
		draw_colored_polygon(far_water, Color("8bc5df"))
		var channel := PackedVector2Array([Vector2(370, 30), Vector2(500, 155), Vector2(675, 270), Vector2(875, 350),
			Vector2(1100, 395), Vector2(1350, 390), Vector2(1600, 350)])
		draw_polyline(channel, Color("73b9d8"), 205.0, true)
		var apron := Rect2(50, 100, 1500, 850)
		for x in range(50, 1550, 28):
			draw_line(Vector2(x, 100), Vector2(mini(x + 15, 1550), 100), Color("d9822b"), 5)
			draw_line(Vector2(x, 950), Vector2(mini(x + 15, 1550), 950), Color("d9822b"), 5)
		for y in range(100, 950, 28):
			draw_line(Vector2(50, y), Vector2(50, mini(y + 15, 950)), Color("d9822b"), 5)
			draw_line(Vector2(1550, y), Vector2(1550, mini(y + 15, 950)), Color("d9822b"), 5)
		var highway := PackedVector2Array()
		for index: int in HIGHWAY:
			highway.append_array(line_from_source(river.streets[index]))
		draw_polyline(highway, Color("606a60"), 13.0, true)
		draw_polyline(highway, Color("f2cc62"), 4.0, true)
		var boundary := line_from_source(manifest.playable_boundary.polygon_xz)
		draw_colored_polygon(boundary, Color(0.42, 0.65, 0.35, 0.24))
		boundary.append(boundary[0])
		draw_polyline(boundary, Color("174ea6"), 9.0, true)
		text(Vector2(70, 58), "Deep River · final playable region", 34)
		text(Vector2(72, 88), "Screenshot-reconciled boundary in unchanged source-world metres", 19, Color("44534a"))
		place(Vector2(18104.1069, 12665.1974), "Deep River Marina", Vector2(-205, -18))
		place(Vector2(18622, 13194), "Lamure Beach", Vector2(18, -18))
		place(Vector2(18100, 13700), "Town + residential", Vector2(18, 30))
		place(Vector2(18800, 14500), "Golf course + forest", Vector2(18, 30))
		for gateway: Dictionary in manifest.gateways:
			var raw: Array = gateway.position_xz
			var at := project(Vector2(float(raw[0]), float(raw[1])))
			draw_circle(at, 14.0, Color("3b3320"))
			draw_circle(at, 9.0, Color("ffd24a"))
			var destination := str(gateway.destination_region).replace("_", " ").capitalize()
			text(at + Vector2(20, -17), "%s → %s" % [str(gateway.mode).capitalize(), destination], 19)
		text(Vector2(65, 938), "Physical terrain apron · collision support and distant scenery", 18, Color("9a521b"))
		draw_rect(Rect2(1105, 815, 430, 112), Color(0.97, 0.97, 0.95, 0.94))
		draw_line(Vector2(1135, 850), Vector2(1210, 850), Color("174ea6"), 8)
		text(Vector2(1230, 858), "Playable boundary", 18)
		for x in range(1135, 1210, 22):
			draw_line(Vector2(x, 894), Vector2(mini(x + 12, 1210), 894), Color("d9822b"), 5)
		text(Vector2(1230, 902), "Terrain/scenery apron", 18)

	func place(source: Vector2, label: String, offset: Vector2) -> void:
		var at := project(source)
		draw_circle(at, 7.0, Color("233129"))
		text(at + offset, label, 20)


func _initialize() -> void:
	call_deferred("capture")


func capture() -> void:
	var output := "res://../docs/evidence/pr-162-deep-river-region.png"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1600, 1000)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.transparent_bg = false
	root.add_child(viewport)
	var map := RegionMap.new()
	map.size = Vector2(1600, 1000)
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
