extends Node3D
## Surveyed downtown footprints, with local X running from the grocery to the bank.

const Kit = preload("res://scenery.gd")
const Roads = preload("res://deep_river_roads.gd")
const FONT = preload("res://deep_river/BarlowCondensed-SemiBold.ttf")
const FOOTPRINTS := ["243973060", "243973056", "243973062", "1427195575"]
const ORIGIN := Vector2(18085.82, 13437.18)
const ALONG := Vector2(-.78, .62578)
const FRONT := Vector2(-.62578, -.78)
const EAST_ACCESS := Vector2(-48, 56.8)
const WEST_ACCESS := Vector2(72, 71.7)
const POST_ACCESS := Vector2(-62, 56.0)
const LOT := Rect2(-52, -4, 135, 70)
const POST := Rect2(-99, 17, 45, 37)

var ground: Callable
var asphalt: Material
var concrete: Material
var storefront := preload("res://deep_river_storefront_glazing.gd").new(Color("#d8dad5"))
var car_glass := Kit.paint(Color("#344d55"), .34)
var frames := Kit.paint(Color("#d8dad5"))
var metal := Kit.paint(Color("#414849"))
var stripes := Kit.paint(Color("#c7b990"))
var shrub := Kit.paint(Color("#52683c"))
var soil := Kit.paint(Color("#655c48"))
var patch := Kit.paint(Color("#464545"))
var curb := Kit.paint(Color("#a49e91"))
var solids := StaticBody3D.new()


static func local_point(point: Vector2) -> Vector2:
	var delta := point - ORIGIN
	return Vector2(delta.dot(ALONG), delta.dot(FRONT))


static func sidewalk_clearance(point: Vector2) -> float:
	var local := local_point(point)
	var clearance := 1.0
	for access: Vector2 in [EAST_ACCESS, WEST_ACCESS, POST_ACCESS]:
		if absf(local.y - access.y) < 9.0:
			clearance = minf(clearance, smoothstep(3.5, 4.7, absf(local.x - access.x)))
	return clearance


static func covers(point: Vector2) -> bool:
	var local := local_point(point)
	if sidewalk_clearance(point) < 1.0:
		return true
	return LOT.has_point(local) or POST.has_point(local) \
		or Rect2(-44, -32, 129, 34).has_point(local)


func build(elevation: Callable, asphalt_scan: Texture2D, concrete_scan: Texture2D,
		brick_scan: Texture2D, stone_scan: Texture2D) -> void:
	name = "DeepRiverRoadPlazaAndPostOffice"
	position = Vector3(ORIGIN.x, 0, ORIGIN.y)
	rotation.y = atan2(-ALONG.y, ALONG.x)
	ground = elevation
	add_child(solids)
	asphalt = finish(Color("#777471"), asphalt_scan)
	concrete = finish(Color("#bbb7ae"), concrete_scan)
	build_plaza(stone_scan)
	build_post_office(finish(Color("#9f5949"), brick_scan))


func finish(color: Color, scan: Texture2D) -> StandardMaterial3D:
	var material := Kit.paint(color)
	material.albedo_texture = scan
	material.texture_repeat = true
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * .55
	return material


func grade(point: Vector2) -> float:
	var world := ORIGIN + ALONG * point.x + FRONT * point.y
	return ground.call(world.x, world.y)


func block(at: Vector3, size: Vector3, material: Material, solid := false) -> MeshInstance3D:
	var mesh := Kit.box_at(self, at, size, material)
	if solid:
		Kit.collider(solids, at, size)
	return mesh


func strip(a: Vector2, b: Vector2, width: float, lift: float, material: Material,
		layers := 0, edge_lift := -1.0) -> void:
	var offset := (b - a).normalized().orthogonal() * width * .5
	paving(a - offset, a + offset, b - offset, b + offset, lift, material, layers, edge_lift)


# Small triangles follow the sampled terrain, including at driveway tie-ins.
func paving(a: Vector2, b: Vector2, c: Vector2, d: Vector2, lift: float,
		material: Material, layers: int, edge_lift := -1.0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := maxi(1, ceili(maxf(a.distance_to(b), c.distance_to(d))))
	var rows := maxi(1, ceili(maxf(a.distance_to(c), b.distance_to(d))))
	for row in rows + 1:
		var t := float(row) / rows
		var height := lift if edge_lift < 0.0 else lerpf(lift, edge_lift, t)
		for col in cols + 1:
			var point := a.lerp(b, float(col) / cols).lerp(c.lerp(d, float(col) / cols), t)
			surface.set_uv(point * .25)
			surface.add_vertex(Vector3(point.x, grade(point) + height, point.y))
	var stride := cols + 1
	var reverse := (b - a).cross(c - a) < 0.0
	for row in rows:
		for col in cols:
			var i := row * stride + col
			var indices := [i, i + 1, i + stride, i + 1, i + stride + 1, i + stride]
			if reverse:
				indices.reverse()
			for index: int in indices:
				surface.add_index(index)
	surface.generate_normals()
	var mesh := Kit.mesh_at(self, surface.commit(), Vector3.ZERO, material)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layers != 0:
		mesh.create_trimesh_collision()
		var body := mesh.get_child(0) as StaticBody3D
		body.collision_layer = layers


func build_plaza(stone_scan: Texture2D) -> void:
	var pale := Kit.paint(Color("#dad9d0"))
	var dark := Kit.paint(Color("#4b4c49"))
	var stone := finish(Color("#968c7c"), stone_scan)
	var red := Kit.paint(Color("#b92931"))
	var road_layers := Roads.ROAD_LAYER | 1
	paving(Vector2(-49, 1), Vector2(81, -4), Vector2(-52, 54), Vector2(83, 66),
		.075, asphalt, road_layers)
	# Driveway start edges meet the frontage edge of the lot mesh.
	for access: Vector2 in [EAST_ACCESS, WEST_ACCESS]:
		var left := access.x - 3.6
		var right := access.x + 3.6
		paving(Vector2(left, lot_front(left)), Vector2(right, lot_front(right)),
			access - Vector2(3.6, .32), access + Vector2(3.6, .32),
			.075, asphalt, road_layers, .047)
	strip(Vector2(-44, 2), Vector2(80, -2.7), 3.4, .16, concrete, 1)
	strip(Vector2(-39, 54), Vector2(65, 64), 2.6, .12, concrete, 1)
	strip(Vector2(-36, 52.7), Vector2(64, 62), 1.45, .14, soil, 1)
	strip(Vector2(-36, 51.9), Vector2(64, 61.2), .22, .19, curb, 1)
	for x in range(-38, -32):
		strip(Vector2(x, 15), Vector2(x + 2.7, 19), .10, .101, stripes)
	for x in range(-34, 66, 10):
		plant(Vector2(x, 56 + x * .093), .7)
	for x in [-28.0, 3.0, 33.0, 60.0]:
		lamp(Vector2(x, 29.0), 6.5, false)
	for x in [-32.0, 25.0, 63.0]:
		lamp(Vector2(x, 58 + x * .093), 4.4, true)
	# The landing is on the lot side of the mapped sidewalk.
	strip(Vector2(-38.4, 48), Vector2(-38.4, 54.75), 2.65, .088, concrete, 1, .13)
	rail(Vector2(-39.7, 48.3), Vector2(-39.7, 53.45))
	rail(Vector2(-37.1, 48.3), Vector2(-37.1, 53.45))
	for x in [-20.0, 18.0, 43.0]:
		strip(Vector2(x, 12), Vector2(x + 7, 17), .045, .081, patch)
	for z in [9.0, 24.0, 35.0, 48.0]:
		for span: Vector2 in [Vector2(-33, -7), Vector2(1, 30), Vector2(38, 68)]:
			stalls(Vector2(span.x, z), int((span.y - span.x) / 2.75), Vector2(0, -4.8))
	for point: Vector2 in [Vector2(-23, 7), Vector2(17, 22), Vector2(59, 34), Vector2(46, 46)]:
		parked_car(point)
	# The anchor and bank ends follow the stagger of the surveyed roof polygons.
	var y := grade(Vector2(-21, 0))
	block(Vector3(-22, y + 1.9, -14.75), Vector3(44, 10.4, 29.5), pale, true)
	block(Vector3(-22, y + 3.1, 1.4), Vector3(44, .48, 2.9), frames)
	block(Vector3(-22, y + 2.88, 2.82), Vector3(44, .28, .16), Kit.paint(Color("#8e9795")))
	panel("valu-mart", Vector3(-23, y + 5.4, .12), 16.0, 2.4, red)
	panel("PC", Vector3(-40, y + 4.8, .12), 2.8, 2.2, red)
	for x in range(-40, 0, 4):
		window(Vector3(x, y + 1.45, .06), 3.35, 2.2, x == -28 or x == -24)
	var shops := [
		["Pet Valu", 0.0, 12.0, "#354d68"], ["", 12.0, 11.0, "#d3a337"],
		["Northern Credit Union", 23.0, 13.0, "#315b7b"],
		["Pharmasave", 36.0, 20.0, "#a92a31"], ["Scotiabank", 56.0, 16.0, "#ba3037"],
		["", 72.0, 9.0, "#665e57"],
	]
	for shop: Array in shops:
		var start: float = shop[1]
		var width: float = shop[2]
		var x := start + width * .5
		var z := -start * .057
		var base := grade(Vector2(x, z))
		var roof := 4.45 if start < 36.0 else 5.15
		block(Vector3(x, base + roof * .5 - 1.5, z - 14), Vector3(width + .04, roof + 3, 28),
			dark if start < 56.0 else stone, true)
		block(Vector3(x, base + roof - .27, z), Vector3(width, .55, .42), frames)
		panel(shop[0], Vector3(x, base + 3.45, z + .22), width * .72, .88, Kit.paint(Color(shop[3])))
		var drain_x := start + .36
		var drain_base := grade(Vector2(drain_x, z))
		block(Vector3(drain_x, (base + roof + drain_base) * .5, z + .29),
			Vector3(.09, base + roof - drain_base - .14, .09), frames)
		block(Vector3(drain_x, drain_base + .14, z + .42), Vector3(.09, .09, .34), frames)
		for pane in 3:
			window(Vector3(start + width * (pane + .5) / 3.0, base + 1.48, z + .07),
				width / 3.0 - .43, 2.33, pane == 1)
	build_garden()


static func lot_front(x: float) -> float:
	return lerpf(54.0, 66.0, (x + 52.0) / 135.0)


func build_garden() -> void:
	var green := Kit.paint(Color("#365f52"))
	var bags := Kit.paint(Color("#cbc7ac"))
	var center := Vector2(-48, 11)
	var y := grade(center)
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			block(Vector3(center.x + side * 2.75, y + 1.05, center.y + end * 4),
				Vector3(.11, 2.4, .11), metal, true)
		var canopy := block(Vector3(center.x + side * 1.47, y + 2.58, center.y),
			Vector3(3.15, .12, 8.45), green)
		canopy.rotation.z = -side * .20
	for i in 4:
		var z := center.y - 3 + i * 2
		block(Vector3(center.x - 2, grade(Vector2(center.x - 2, z)) + .55, z),
			Vector3(1.1, 1.1, .8), metal, true)
		plant(Vector2(center.x - 2, z), .48, 1.02)
		block(Vector3(center.x + 4.1, grade(Vector2(center.x + 4.1, z)) + .28, z),
			Vector3(1.3, .55, .9), bags, true)


func build_post_office(brick: Material) -> void:
	var road_layers := Roads.ROAD_LAYER | 1
	var post_front := 38.0
	var y := grade(Vector2(-76, post_front))
	paving(Vector2(-94, 36), Vector2(-55, 43), Vector2(-99, 54), Vector2(-54, 53),
		.073, asphalt, road_layers)
	paving(Vector2(-65.5, 53.26), Vector2(-58.5, 53.1),
		POST_ACCESS - Vector2(3.5, .16), POST_ACCESS + Vector2(3.5, .16),
		.073, asphalt, road_layers, .048)
	stalls(Vector2(-91, 51), 7, Vector2(2.4, -4.4))
	for x in range(-68, -62):
		strip(Vector2(x, 45), Vector2(x + 2.5, 50), .11, .108, stripes)
	for x in [-68.0, -64.0, -60.0]:
		var z := 44.8
		block(Vector3(x, grade(Vector2(x, z)) + .36, z),
			Vector3(.1, .72, .1), Kit.paint(Color("#a4b959")))
	var foundation := Kit.paint(Color("#a6a49d"), .91)
	# The foundation and brick meet at y + .55. The wing shares the same course.
	block(Vector3(-77, y - 1.075, 27.4), Vector3(31, 3.25, 21.2), foundation, true)
	block(Vector3(-77, y + 2.27, 27.4), Vector3(31, 3.44, 21.2), brick, true)
	block(Vector3(-64.5, y - 1.075, 39), Vector3(6, 3.25, 2), foundation, true)
	block(Vector3(-64.5, y + 2.27, 39), Vector3(6, 3.44, 2), brick, true)
	block(Vector3(-77, y + 4.22, 28.1), Vector3(31.6, .6, 23.4), frames)
	for x in range(-92, -61):
		block(Vector3(x, y + 4.23, 39.82), Vector3(.033, .48, .035), concrete)
	for z in range(17, 40):
		block(Vector3(-92.82, y + 4.23, z), Vector3(.035, .48, .033), concrete)
	for x in [-88.0, -82.0, -76.0]:
		window(Vector3(x, y + 1.7, 38.04), 3.6, 2.15, false)
	for z in [26.0, 32.0]:
		window(Vector3(-92.54, y + 1.7, z), 4.0, 1.57, false, -PI / 2.0)
	window(Vector3(-69, y + 1.48, 38.05), 2.0, 2.62, true)
	panel("CANADA POST", Vector3(-64.5, y + 2.25, 40.08), 3.1, .68,
		Kit.paint(Color("#285585")))
	paving(Vector2(-93, 38), Vector2(-61.5, 38), Vector2(-93, 42.2), Vector2(-61.5, 43.2),
		.14, concrete, 1, .095)
	strip(Vector2(-95, 20), Vector2(-95, 41), 2.35, .14, concrete, 1)
	strip(Vector2(-95, 41), Vector2(-93, 41), 2.35, .14, concrete, 1)
	rail(Vector2(-66.3, 40.4), Vector2(-66.3, 44.4))
	rail(Vector2(-69.2, 40.4), Vector2(-69.2, 44.4))
	strip(Vector2(-93.23, 20), Vector2(-93.23, 38), 1.30, .12, soil, 1)
	for z in range(21, 39, 3):
		plant(Vector2(-93.65, z), .61)
	var tree := Vector2(-94, 29)
	var tree_y := grade(tree)
	block(Vector3(tree.x, tree_y + 1.6, tree.y), Vector3(.24, 3.2, .24), soil, true)
	plant(tree, 2.05, 3.5)
	var flag := Vector2(-62, 43)
	var flag_y := grade(flag)
	block(Vector3(flag.x, flag_y + 3.2, flag.y), Vector3(.08, 6.4, .08), metal)
	var red := Kit.paint(Color("#c8222b"))
	block(Vector3(flag.x + .79, flag_y + 5.93, flag.y), Vector3(1.58, .8, .043), red)
	var flag_center := Vector3(flag.x + .79, flag_y + 5.93, flag.y)
	block(flag_center, Vector3(.79, .8, .052), frames)
	var outline := PackedVector2Array([
		Vector2(0, .32), Vector2(.07, .16), Vector2(.14, .20), Vector2(.12, .03),
		Vector2(.23, .09), Vector2(.24, .02), Vector2(.32, .03), Vector2(.26, -.10),
		Vector2(.29, -.15), Vector2(.035, -.17), Vector2(.045, -.30),
		Vector2(-.045, -.30), Vector2(-.035, -.17), Vector2(-.29, -.15),
		Vector2(-.26, -.10), Vector2(-.32, .03), Vector2(-.24, .02), Vector2(-.23, .09),
		Vector2(-.12, .03), Vector2(-.14, .20), Vector2(-.07, .16),
	])
	var symbol := SurfaceTool.new()
	symbol.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in Geometry2D.triangulate_polygon(outline):
		var point := outline[index]
		symbol.add_vertex(Vector3(point.x, point.y, 0))
	symbol.generate_normals()
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var leaf_mesh := symbol.commit()
	for side in [-.03, .03]:
		Kit.mesh_at(self, leaf_mesh, flag_center + Vector3(0, 0, side), red)


func window(at: Vector3, width: float, height: float, door: bool, yaw := 0.0) -> void:
	storefront.add_opening(self, at, width, height, yaw, door)


func panel(title: String, at: Vector3, width: float, height: float, material: Material,
		ink := Color.WHITE) -> void:
	var board := block(at, Vector3(width, height, .12), material)
	if title.is_empty():
		return
	var label := Label3D.new()
	label.text = title
	label.font = FONT
	label.font_size = 52
	label.pixel_size = minf(height * .74 / FONT.get_height(52),
		width * .9 / FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 52).x)
	label.modulate = ink
	label.outline_size = 0
	label.position.z = .066
	board.add_child(label)


func stalls(start: Vector2, count: int, depth: Vector2) -> void:
	for i in count + 1:
		var at := start + Vector2(i * 2.75, 0)
		strip(at, at + depth, .13, .115, stripes)


func rail(a: Vector2, b: Vector2) -> void:
	var previous := Vector3.ZERO
	var count := ceili(a.distance_to(b) / 1.7)
	for i in count + 1:
		var point := a.lerp(b, float(i) / count)
		var top := Vector3(point.x, grade(point) + 1.08, point.y)
		block(top - Vector3.UP * .48, Vector3(.06, .96, .06), metal)
		if i > 0:
			Kit.beam(self, previous, top, .055, metal)
			Kit.beam(self, previous - Vector3.UP * .33, top - Vector3.UP * .33, .045, metal)
		previous = top


func lamp(at: Vector2, height: float, decorative: bool) -> void:
	var top := Vector3(at.x, grade(at) + height, at.y)
	var pole := .13 if decorative else .10
	block(top - Vector3.UP * height * .5, Vector3(pole, height, pole), metal, true)
	for side in [-1.0, 1.0]:
		var tip := top + Vector3(side * (.61 if decorative else 1.15), .21, 0)
		Kit.beam(self, top - Vector3.UP * .17, tip, .065, metal)
		block(tip, Vector3(.36, .15, .32), metal)
		block(tip - Vector3.UP * .085, Vector3(.31, .06, .25), frames)


func plant(at: Vector2, size: float, lift := 0.0) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 1.4
	mesh.radial_segments = 7
	mesh.rings = 4
	Kit.mesh_at(self, mesh, Vector3(at.x, grade(at) + size * .47 + lift, at.y), shrub)


func parked_car(at: Vector2) -> void:
	var base := Vector3(at.x, grade(at) + .075, at.y)
	var colors := ["#77909a", "#aaa8a0", "#925650", "#4d5865"]
	var paint := Kit.paint(Color(colors[posmod(int(at.x), colors.size())]), .46)
	block(base + Vector3.UP * .62, Vector3(1.82, .63, 4.3), paint, true)
	block(base + Vector3.UP * 1.02, Vector3(1.57, .44, 2.14), car_glass)
	block(base + Vector3.UP * 1.25, Vector3(1.52, .1, 1.78), paint)
	for x in [-.87, .87]:
		for z in [-1.38, 1.38]:
			block(base + Vector3(x, .27, z), Vector3(.21, .53, .53), metal)
