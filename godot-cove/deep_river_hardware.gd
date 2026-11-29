extends Node3D

const Kit = preload("res://scenery.gd")
const Glazing = preload("res://deep_river_storefront_glazing.gd")
const Avatar = preload("res://crew_avatar.gd")
const Employee = preload("res://store_employee.gd")
const Road = preload("res://deep_river_roads.gd")
const LocalSound = preload("res://local_world_sound.gd")
const FONT = preload("res://deep_river/BarlowCondensed-SemiBold.ttf")
const FOOTPRINTS := ["504846991", "504846989", "ms-1271"]
const ORIGIN := Vector2(16902.824, 13367.318)
const ALONG := Vector2(.8195, .5731)
const INWARD := Vector2(-.5731, .8195)
const LOT := Rect2(-19, -74, 85, 30)
const YARD := Rect2(15, -44, 53, 130)
const CHECKOUT := Vector3(5.7, 0, -24.76)
const CASHIER_NAMES := ["Morgan", "Alex"]
const CASHIER_POSITIONS := [CHECKOUT, Vector3(4.18, 0, CHECKOUT.z)]
# Local shelf center, facing direction, and catalogue product.
const DISPLAYS := [
	[Vector3(2.9, 1.10, -4.09), -1, "can"],
	[Vector3(2.9, 1.10, -2.74), -1, "soil"],
	[Vector3(2.9, 1.10, -1.39), -1, "feed"],
	[Vector3(-2.9, 1.10, 7.56), 1, "wood"],
	[Vector3(-2.9, 1.10, 8.91), 1, "parts"],
	[Vector3(2.9, 1.10, 7.56), -1, "crate"],
	[Vector3(2.9, 1.10, 8.91), -1, "rack"],
	[Vector3(2.9, 1.10, 10.26), -1, "bench"],
]
const HOURS := "Daily 6:00 AM–12:00 AM"
const Idle = preload("res://character_idle.gd")
const DOOR_Z := -30.1
const DRIVEWAYS := [-12, 26]

var storefront := Glazing.new(Color("#a5aaa8"))
var ground: Callable
var solids := StaticBody3D.new()
var doors: Array[StaticBody3D] = []
var door_open := 0.0
var notice: Label3D
var last_open := true
var shade := Kit.paint(Color("#747b7d"), .54, .34)
var siding := Kit.paint(Color("#adb3b5"), .61, .29)
var red := Kit.paint(Color("#ae292e"), .57)
var timber := Kit.paint(Color("#b48853"))
var pale_wood := Kit.paint(Color("#cdb583"))
var steel := Kit.paint(Color("#384348"), .55, .32)
var yellow := Kit.paint(Color("#dfb234"))
var cream := Kit.paint(Color("#e7e3d9"), .56)
var strip := Kit.paint(Color("#e2e7dd"))
var asphalt: Material
var concrete: Material
var gravel: Material
var gps: Vector3
var cashiers: Array[Avatar] = []
var checkout_starts := PackedFloat64Array([-INF, -INF])
var display_labels: Dictionary = {}
var employees: Array[Employee] = []
var door_sound: AudioStreamPlayer3D
var vent: AudioStreamPlayer3D
var register_sounds: Array[AudioStreamPlayer3D] = []
var confirmation_sounds: Array[AudioStreamPlayer3D] = []
var payment_pending: Array[bool] = [false, false]
var tin := CylinderMesh.new()


static func world_point(point: Vector2) -> Vector2:
	return ORIGIN + ALONG * point.x + INWARD * point.y


static func local_point(point: Vector2) -> Vector2:
	var delta := point - ORIGIN
	return Vector2(delta.dot(ALONG), delta.dot(INWARD))


static func covers(point: Vector2) -> bool:
	var local := local_point(point)
	return LOT.grow(1.0).has_point(local) or YARD.grow(1.0).has_point(local) or Rect2(-10, -44, 21, 75).has_point(local)


static func sidewalk_clearance(point: Vector2) -> float:
	var local := local_point(point)
	if local.y < -82.0 or local.y > -69.0:
		return 1.0
	return smoothstep(4.0, 6.2, minf(absf(local.x + 12), absf(local.x - 26)))


func build(elevation: Callable, asphalt_scan: Texture2D, concrete_scan: Texture2D, gravel_scan: Texture2D) -> void:
	name = "HomeHardwareBuildingCentre"
	ground = elevation
	var floor_height := -INF
	for x in [-10, 0, 10]:
		for z in [-30, 0, 30]:
			var at := world_point(Vector2(x, z))
			floor_height = maxf(floor_height, float(ground.call(at.x, at.y)))
	position = Vector3(ORIGIN.x, floor_height + .06, ORIGIN.y)
	rotation.y = -atan2(ALONG.y, ALONG.x)
	add_child(solids)
	asphalt = finish(Color("#777675"), asphalt_scan)
	concrete = finish(Color("#c4c1b5"), concrete_scan)
	gravel = finish(Color("#a7a193"), gravel_scan)
	tin.height = .28
	tin.top_radius = .13
	tin.bottom_radius = .127
	tin.radial_segments = 8
	strip.emission_enabled = true
	strip.emission = Color("#e2e7dd")
	build_land()
	build_store()
	build_interior()
	build_yard()
	build_employees()
	build_sound()


func finish(color: Color, scan: Texture2D) -> StandardMaterial3D:
	var material := Kit.paint(color)
	material.albedo_texture = scan
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * .5
	return material


func grade(at: Vector2) -> float:
	var point := world_point(at)
	return float(ground.call(point.x, point.y)) - position.y


func pavement(area: Rect2, finish_material: Material, lift: float, layers: int, ramp_height := NAN, ramp_across := false) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := maxi(1, ceili(area.size.x / 2.0))
	var rows := maxi(1, ceili(area.size.y / 2.0))
	for z in rows + 1:
		for x in cols + 1:
			var fraction := float(z) / rows
			var point := area.position + area.size * Vector2(float(x) / cols, fraction)
			var level := grade(point) + lift
			if is_finite(ramp_height):
				var progress := float(x) / cols if ramp_across else fraction
				level = lerpf(level, ramp_height, smoothstep(0.0, 1.0, progress))
			surface.add_vertex(Vector3(point.x, level, point.y))
	var stride := cols + 1
	for z in rows:
		for x in cols:
			var i := z * stride + x
			for vertex: int in [i, i + 1, i + stride, i + 1, i + stride + 1, i + stride]:
				surface.add_index(vertex)
	surface.generate_normals()
	var mesh := Kit.mesh_at(self, surface.commit(), Vector3.ZERO, finish_material)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layers:
		mesh.create_trimesh_collision()
		(mesh.get_child(0) as StaticBody3D).collision_layer = layers


func box(at: Vector3, size: Vector3, material: Material, solid := false) -> MeshInstance3D:
	var mesh := Kit.box_at(self, at, size, material)
	mesh.visibility_range_end = 430.0
	if solid:
		Kit.collider(solids, at, size)
	return mesh


func label_at(words: String, at: Vector3, size: int, pixels: float, color := Color.WHITE, inward := false) -> Label3D:
	var sign := Label3D.new()
	sign.text = words
	sign.font = FONT
	sign.font_size = size
	sign.pixel_size = pixels
	sign.modulate = color
	sign.outline_size = 0
	sign.rotation.y = 0.0 if inward else PI
	sign.visibility_range_end = 190.0
	add_child(sign)
	sign.position = at
	return sign


func at_grade(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, grade(Vector2(x, z)) + lift, z)


func build_land() -> void:
	var layers := Road.ROAD_LAYER | 1
	pavement(LOT, asphalt, .038, layers)
	for access: int in DRIVEWAYS:
		pavement(Rect2(access - 4, -75.0, 8, 1), asphalt, .039, layers)
	pavement(Rect2(-9.7, -44, 19.4, 13.9), concrete, .045, layers, .012)
	pavement(Rect2(10, -44, 5, 70), asphalt, .044, layers)
	pavement(YARD, gravel, .043, layers)
	var paint := Kit.paint(Color("#dfd1a6"))
	for x in range(-18, 66, 3):
		if absf(x) <= 3 or absf(x - 26) <= 5 or absf(x - 55) <= 3:
			continue
		pavement(Rect2(x, -51, .095, 6.3), paint, .062, 0)
	for x in [-18, 15, 55]:
		box(at_grade(x, -58, .26), Vector3(.65, .5, .7), yellow)
		box(at_grade(x, -58, 4.25), Vector3(.14, 8.4, .14), steel)
		box(at_grade(x, -58, 8.45), Vector3(1.15, .19, .32), strip)
	box(at_grade(-17.4, -70, 2.75), Vector3(.24, 5.5, .28), steel)
	box(at_grade(-17.4, -70, 4.65), Vector3(3.5, 2.25, .25), red)
	label_at("HOME HARDWARE\nBUILDING CENTRE", at_grade(-17.4, -70.15, 4.65), 64, .0047)
	var green := Kit.paint(Color("#526b45"))
	for x in [-18, 61, 64]:
		box(at_grade(x, -72, .24), Vector3(1.6, .43, .73), green)
	gps = to_global(at_grade(0, -54, .12))


func build_store() -> void:
	box(Vector3(0, -.36, 0), Vector3(19.4, .72, 60.2), concrete, true)
	var finish_floor := Kit.paint(Color("#a5a091"), .47)
	box(Vector3(0, .004, 0), Vector3(19.18, .009, 59.95), finish_floor)
	var seam := Kit.paint(Color("#8c8a80"))
	for z in range(-27, 30, 3):
		box(Vector3(0, .009, z), Vector3(18.9, .002, .018), seam)
	for x in [-8, -4, 0, 4, 8]:
		box(Vector3(x, .009, 0), Vector3(.018, .002, 59.75), seam)
	box(Vector3(0, 6.05, 0), Vector3(19.7, .31, 60.45), shade, true)
	for side in [-1, 1]:
		box(Vector3(9.55 * side, 3, 0), Vector3(.28, 6.0, 60.2), siding, true)
		for z in range(-28, 30, 2):
			box(Vector3(9.73 * side, 3, z), Vector3(.10, 5.87, .042), shade)
	box(Vector3(0, 3, 29.95), Vector3(19.4, 6, .23), siding, true)
	box(Vector3(0, 4.84, DOOR_Z), Vector3(19.4, 2.27, .26), siding, true)
	for side in [-1, 1]:
		box(Vector3(7.3 * side, 1.85, DOOR_Z), Vector3(4.8, 3.7, .26), siding, true)
		box(Vector3(3.4 * side, .29, DOOR_Z), Vector3(3.0, .58, .28), shade, true)
		box(Vector3(3.4 * side, 3.19, DOOR_Z), Vector3(3.0, .9, .29), siding, true)
		storefront.add_opening(self, Vector3(3.4 * side, 1.66, DOOR_Z - .10), 2.95, 2.20, PI)
		Kit.collider(solids, Vector3(3.4 * side, 1.66, DOOR_Z), Vector3(3.0, 2.22, .14))
		box(Vector3(3.6 * side, .52, DOOR_Z - 1.14), Vector3(.18, 1.04, .18), yellow, true)
		var door := StaticBody3D.new()
		add_child(door)
		doors.append(door)
		door.position = Vector3(side, 1.29, DOOR_Z)
		storefront.add_opening(door, Vector3.ZERO, 2.0, 2.58, PI, true)
		Kit.collider(door, Vector3.ZERO, Vector3(1.985, 2.59, .15))
	box(Vector3(0, 3.15, DOOR_Z), Vector3(4.05, 1.13, .27), shade, true)
	box(Vector3(0, 5.60, DOOR_Z - .30), Vector3(7.5, 3.32, .34), shade)
	box(Vector3(0, 5.66, DOOR_Z - .52), Vector3(7, 2.15, .11), red)
	box(Vector3(0, 3.93, DOOR_Z - .24), Vector3(19.5, .55, .37), red)
	label_at("HOME HARDWARE", Vector3(0, 5.94, DOOR_Z - .60), 85, .009)
	label_at("BUILDING CENTRE", Vector3(0, 5.28, DOOR_Z - .60), 64, .0068, Color("#f9d375"))
	label_at("PAINT  •  FLOORING", Vector3(7.25, 3.93, DOOR_Z - .48), 58, .004)
	label_at("KITCHEN  •  BATH", Vector3(-7.25, 3.93, DOOR_Z - .48), 58, .004)
	notice = label_at("", Vector3(-2.92, 1.56, DOOR_Z - .23), 52, .0024, Color("#fff2b8"))


func build_interior() -> void:
	for z in range(-25, 27, 5):
		for x in [-6.1, -2.1, 2.1, 6.1]:
			box(Vector3(x, 5.50, z), Vector3(.15, .078, 3.65), strip)
		box(Vector3(0, 5.74, z), Vector3(19.0, .14, .18), shade)
	for z in [-21.0, -4.0, 13.0, 24.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 5.1, z)
		light.light_energy = 1.38
		light.omni_range = 15.0
		add_child(light)
	var sections := ["PAINT", "TOOLS & FASTENERS", "PLUMBING & ELECTRICAL", "LAWN & GARDEN", "BUILDING SUPPLIES", "SEASONAL"]
	var colors := [Color("#bb573d"), Color("#cb9948"), Color("#51778d"), Color("#537047"), Color("#a0694c"), Color("#9a494a")]
	for section in sections.size():
		var z := -15.0 + floori(section / 2.0) * 13.0
		var x := -4.3 if section % 2 == 0 else 4.3
		var accent := Kit.paint(colors[section])
		box(Vector3(x, 3.7, z - 5.1), Vector3(4.8, .53, .10), accent)
		label_at(sections[section], Vector3(x, 3.7, z - 5.19), 56, .005)
		for lane in [-1, 1]:
			shelf(x + lane * 1.40, z, section, accent)
	box(Vector3(5.65, .48, -25.65), Vector3(4.0, .96, .91), red, true)
	box(Vector3(5.65, 1.00, -25.65), Vector3(4.08, .10, .99), cream)
	for lane in CASHIER_POSITIONS.size():
		var register_x: float = CASHIER_POSITIONS[lane].x + .58
		box(Vector3(register_x, 1.13, -25.51), Vector3(.46, .16, .40), steel)
		box(Vector3(register_x, 1.39, -25.72), Vector3(.41, .26, .071), shade)
		box(Vector3(register_x - .35, 1.08, -25.42), Vector3(.20, .06, .18), steel)
		box(Vector3(register_x - .36, 1.061, -25.78), Vector3(.34, .022, .34), steel)
		box(Vector3(register_x - .36, 1.074, -25.78), Vector3(.24, .006, .24), shade)
		var payment_face := box(Vector3(register_x + .04, 1.397, -25.764), Vector3(.34, .19, .013), steel)
		payment_face.visibility_range_end = 45.0
		box(Vector3(register_x + .04, 1.39, -25.773), Vector3(.26, .035, .006), strip)
		var cashier := Avatar.new()
		add_child(cashier)
		cashier.setup(CASHIER_NAMES[lane], lane, Color("#a42e38"), true, true)
		cashier.apply_sample({"at": to_global(CASHIER_POSITIONS[lane]), "yaw": global_rotation.y,
			"onboard": false}, self, 0.0, 0.0, global_position)
		cashier.hide()
		cashiers.append(cashier)
	label_at("CHECKOUT", Vector3(5.7, 3.15, -25.63), 72, .006)
	box(Vector3(-6.15, .51, -24.25), Vector3(4.25, 1.02, 1.15), timber, true)
	box(Vector3(-6.15, 1.08, -24.25), Vector3(4.33, .12, 1.23), cream)
	label_at("CUSTOMER SERVICE", Vector3(-6.15, 3.36, -24.3), 58, .005)
	for i in 3:
		var x := -6.85 + i * 1.0
		box(Vector3(x, .57, -28.0), Vector3(.72, .34, .89), steel)
		box(Vector3(x, .73, -27.57), Vector3(.72, .055, .06), red)
		for side in [-1, 1]:
			box(Vector3(x + side * .29, .18, -28.0), Vector3(.08, .34, .62), steel)
		box(Vector3(x, .31, -28), Vector3(.67, .055, .75), steel)
	for i in 4:
		box(Vector3(-2.0, .14 + i * .11, -27.95), Vector3(.56, .10, .39), red)


func shelf(x: float, z: float, section: int, accent: Material) -> void:
	var first := get_child_count()
	box(Vector3(x, 1.06, z), Vector3(.12, 2.12, 8.1), shade)
	Kit.collider(solids, Vector3(x, 1.06, z), Vector3(1.02, 2.12, 8.1))
	for side in [-1, 1]:
		box(Vector3(x, 1.095, z + side * 4.04), Vector3(.93, 2.05, .071), steel)
		box(Vector3(x, 1.41, z + side * 4.09), Vector3(.76, .38, .041), accent)
	for height in [.18, .64, 1.10, 1.56, 2.02]:
		box(Vector3(x, height, z), Vector3(1.08, .062, 8.14), cream)
		for bay in range(6):
			var at := z - 3.44 + bay * 1.35
			for face in [-1, 1]:
				var center := Vector3(x + face * .30, height + .15, at)
				var display := ""
				if is_equal_approx(height, 1.10):
					for entry: Array in DISPLAYS:
						var at_display: Vector3 = entry[0]
						if is_equal_approx(x, at_display.x) and is_equal_approx(at, at_display.z) and face == entry[1]:
							display = entry[2]
							break
				if not display.is_empty():
					build_product(display, center, face)
					continue
				var material := accent if (bay + face) % 3 else pale_wood
				if section == 0 or section == 3 and bay % 2 == 0:
					for offset in [-.16, .16]:
						Kit.mesh_at(self, tin, center + Vector3(0, 0, offset), material)
						box(center + Vector3(0, .141, offset), Vector3(.22, .019, .22), shade)
				elif section == 2 and bay % 2 == 0:
					for offset in [-.14, .14]:
						var fitting := Kit.mesh_at(self, tin, center + Vector3(0, -.044, offset), cream)
						fitting.scale = Vector3(.54, .85, .54)
						fitting.rotation.z = PI * .5
				elif section == 1 and bay % 2 == 0:
					box(center + Vector3(0, -.07, 0), Vector3(.26, .078, .52), steel)
					for tool_offset in [-.17, 0.0, .17]:
						box(center + Vector3(0, -.022, tool_offset), Vector3(.055, .036, .145), accent)
						box(center + Vector3(face * .10, -.018, tool_offset), Vector3(.08, .042, .077), shade)
				elif section == 4 or section == 3:
					for level in [0.0, .065, .13]:
						box(center + Vector3(0, -.10 + level, 0), Vector3(.37, .048, .61), material)
					box(center + Vector3(face * .188, -.054, 0), Vector3(.015, .092, .24), cream)
				else:
					box(center, Vector3(.28, .22 + .035 * (bay % 3), .53), material)
					box(center + Vector3(face * .145, .048, 0), Vector3(.014, .064, .32), cream)

	batch_shelf_meshes(first)


func batch_shelf_meshes(first: int) -> void:
	var by_material := {}
	for index in range(first, get_child_count()):
		var prop := get_child(index) as MeshInstance3D
		if prop == null or not prop.mesh is BoxMesh:
			continue
		var material := prop.material_override
		if not by_material.has(material):
			by_material[material] = []
		by_material[material].append(prop)
	for material: Material in by_material:
		var props: Array = by_material[material]
		if props.size() < 3:
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = BoxMesh.new()
		batch.mesh.size = Vector3.ONE
		batch.instance_count = props.size()
		for index in props.size():
			var prop: MeshInstance3D = props[index]
			var pose := prop.transform
			pose.basis = pose.basis.scaled_local(prop.mesh.size)
			batch.set_instance_transform(index, pose)
			remove_child(prop)
			prop.queue_free()
		var display := MultiMeshInstance3D.new()
		display.multimesh = batch
		display.material_override = material
		display.visibility_range_end = 430.0
		add_child(display)


func build_product(id: String, center: Vector3, face: int) -> void:
	var tag_at := Vector3(center.x + face * .27, center.y - .14, center.z)
	box(tag_at, Vector3(.018, .09, .59), steel)
	var tag := label_at("", tag_at + Vector3(face * .012, 0.0, 0.0), 32, .0018)
	tag.rotation.y = face * PI * .5
	tag.visibility_range_end = 12.0
	display_labels[id] = tag
	for offset: float in [-.17, .17]:
		var at := center + Vector3(0.0, 0.0, offset)
		match id:
			"can":
				Kit.mesh_at(self, tin, at, red)
				var spout := box(at + Vector3(face * .13, .06, 0), Vector3(.25, .045, .048), red)
				spout.rotation.z = face * .38
				box(at + Vector3(0, .16, 0), Vector3(.16, .045, .085), steel)
			"soil", "feed":
				box(at, Vector3(.29, .24, .28), timber if id == "soil" else yellow)
				box(at + Vector3(face * .147, .04, 0), Vector3(.012, .105, .20), cream)
			"wood":
				for level in 3:
					box(at + Vector3(0, -.10 + level * .075, 0), Vector3(.38, .05, .29), pale_wood)
			"parts":
				box(at, Vector3(.29, .16, .28), steel)
				box(at + Vector3(0, .082, 0), Vector3(.29, .022, .28), yellow)
			_:
				box(at, Vector3(.27, .19, .29), timber if id == "crate" else steel)
				box(at + Vector3(face * .139, .035, 0), Vector3(.012, .07, .22), cream)


func build_employees() -> void:
	add_employee("Jamie", 2, [Vector3(-2.12, 0, -3.8), Vector3(-2.12, 0, -7.0)],
		Vector3.LEFT, "stock", "Lawn and garden supplies are across the aisle. Pick what you need and take it to checkout.")
	add_employee("Sam", 3, [Vector3(-7.5, 0, 2.0), Vector3(-7.5, 0, -2.0)],
		Vector3.FORWARD, "sweep", "The centre aisle is clear. Morgan and Alex can ring you through at the front.")
	add_employee("Taylor", 4, [at_grade(40.0, 27.0, .10), at_grade(40.0, 32.0, .10)],
		Vector3.RIGHT, "yard", "Keep the loading lane clear. Timber bundles can be ordered at the shelf inside.")


func add_employee(display_name: String, appearance: int, route: Array[Vector3], facing: Vector3, work: String, dialogue: String) -> void:
	var employee := Employee.new()
	add_child(employee)
	employee.setup(display_name, appearance, route, facing, work, dialogue)
	employees.append(employee)


func build_sound() -> void:
	door_sound = LocalSound.emitter(self, Vector3(0, 2.6, DOOR_Z), LocalSound.DOOR, 12.0, -7.0)
	vent = LocalSound.emitter(self, Vector3(0, 4.6, -12), LocalSound.VENT, 35.0, -34.0, &"Ambience", true)
	for counter: Vector3 in CASHIER_POSITIONS:
		register_sounds.append(LocalSound.emitter(self, counter + Vector3(.2, 1.10, -.81), LocalSound.SCAN, 10.0, -9.0))
		confirmation_sounds.append(LocalSound.emitter(self, counter + Vector3(.44, 1.21, -.83), LocalSound.PAYMENT, 10.0, -10.0))


func build_yard() -> void:
	for x in [16.0, 67.0]:
		for z in range(-37, 87, 5):
			if x == 16.0 and z < 0:
				continue
			box(at_grade(x, z, 1.0), Vector3(.09, 2, .09), steel, true)
			box(at_grade(x, z + 2.5, 1.22), Vector3(.065, .055, 4.9), shade)
			box(at_grade(x, z + 2.5, .42), Vector3(.065, .055, 4.9), shade)
	for x in range(19, 68, 4):
		if x >= 20 and x <= 34:
			continue
		box(at_grade(x, -43.8, .95), Vector3(.09, 1.9, .09), steel, true)
		box(at_grade(x + 1.8, -43.8, 1.14), Vector3(3.8, .07, .07), steel)
	label_at("LUMBER YARD", at_grade(44, -43.83, 2.26), 60, .007)
	for center: Vector2 in [Vector2(45.0, -33.0), Vector2(46.0, 66.0)]:
		var depth := 15.5 if center.y < 0 else 32.0
		var base := -INF
		for x in [-8.8, 0.0, 8.8]:
			for z in [-depth * .5, 0.0, depth * .5]:
				base = maxf(base, grade(center + Vector2(x, z)))
		base += .10
		pavement(Rect2(center.x - 11.1, center.y - depth * .5, 2.3, depth), gravel,
			.068, Road.ROAD_LAYER | 1, base, true)
		box(Vector3(center.x, base - .15, center.y), Vector3(17.6, .30, depth), concrete, true)
		box(Vector3(center.x, base + 4.52, center.y), Vector3(18.1, .23, depth + .5), shade, true)
		box(Vector3(center.x + 8.65, base + 2.18, center.y), Vector3(.22, 4.36, depth), siding, true)
		for side in [-1, 1]:
			box(Vector3(center.x, base + 2.18, center.y + side * depth * .5), Vector3(17.5, 4.36, .19), siding, true)
		for bay in range(4):
			var z := center.y - depth * .42 + bay * depth * .25
			box(Vector3(center.x - 8.63, base + 2.17, z), Vector3(.19, 4.34, .19), steel, true)
			for x in [2.03, 6.77]:
				for offset in [-1.20, 1.20]:
					box(Vector3(center.x + x, base + 1.06, z + offset), Vector3(.075, 2.12, .075), steel, true)
			for level in 3:
				var shelf_y := base + .12 + level * .58
				box(Vector3(center.x + 4.4, shelf_y, z), Vector3(4.90, .082, 2.55), steel)
				wood_bundle(Vector3(center.x + 4.4, shelf_y + .10, z - .58), 4.58, timber if bay % 2 == 0 else pale_wood)
				wood_bundle(Vector3(center.x + 4.4, shelf_y + .10, z + .65), 4.58, pale_wood if bay % 2 == 0 else timber)
	# Staging pallets stay on the storage side of the drive-through.
	for z in [11.0, 24.0, 37.0]:
		var at := at_grade(62.0, z, .08)
		for x in [-.47, 0.0, .47]:
			box(at + Vector3(x, 0, 0), Vector3(.105, .13, .91), timber)
		for slat in 6:
			box(at + Vector3(0, .085, -.40 + slat * .16), Vector3(1.10, .045, .115), pale_wood)
		box(at + Vector3(0, .29, 0), Vector3(.95, .34, .71), timber, true)
		box(at + Vector3(0, .29, -.36), Vector3(.25, .16, .016), cream)
	label_at("LOADING / PICKUP", at_grade(62, 38, 2.70), 60, .0055)
	for z in [-1, 12, 25, 38]:
		for x in [49, 57]:
			wood_bundle(at_grade(x, z, .15), 4.8, timber if z % 2 == 0 else pale_wood)
	var lift := at_grade(57, 46, .38)
	box(lift, Vector3(1.51, .71, 2.1), yellow, true)
	for side in [-1, 1]:
		box(lift + Vector3(.7 * side, .97, .28), Vector3(.09, 1.40, .10), steel)
		box(lift + Vector3(.46 * side, .26, -1.71), Vector3(.14, .10, 1.63), steel)
	box(lift + Vector3(0, 1.66, .27), Vector3(1.55, .10, 1.2), steel)
	box(lift + Vector3(0, .59, .23), Vector3(.48, .10, .43), steel)
	box(lift + Vector3(0, .75, .43), Vector3(.46, .37, .09), steel)
	var wheel := CylinderMesh.new()
	wheel.height = .18
	wheel.top_radius = .32
	wheel.bottom_radius = .32
	wheel.radial_segments = 12
	for x in [-.78, .78]:
		for z in [-.67, .63]:
			var tyre := Kit.mesh_at(self, wheel, lift + Vector3(x, -.04, z), steel)
			tyre.rotation.z = PI * .5
	for x in [-.53, .53]:
		box(lift + Vector3(x, .93, -.95), Vector3(.115, 1.72, .10), steel)


func wood_bundle(at: Vector3, length: float, material: Material) -> void:
	box(at + Vector3.UP * .17, Vector3(length, .34, 1.24), material, true)
	for layer in [0.08, .16, .24, .32]:
		box(at + Vector3(0, layer, .626), Vector3(length, .016, .019), pale_wood)
	for strap in [-.34, .34]:
		box(at + Vector3(strap * length, .343, 0), Vector3(.071, .015, 1.25), steel)
		box(at + Vector3(strap * length, -.018, 0), Vector3(.15, .11, 1.28), timber)


func cashier_lane(at: Vector3) -> int:
	var x := to_local(at).x
	return 0 if absf(x - CHECKOUT.x) <= absf(x - CASHIER_POSITIONS[1].x) else 1


func play_checkout(lane: int, minute: float) -> void:
	if lane >= 0 and lane < checkout_starts.size():
		checkout_starts[lane] = minute
		payment_pending[lane] = true
		register_sounds[lane].play()


func advance(delta: float, player_at: Vector3, open: bool, minute := 0.0, peers: Array = []) -> void:
	var local := to_local(player_at)
	var approach := absf(local.x) < 4.2 and absf(local.z - DOOR_Z) < 3.5
	var inside := local.z > DOOR_Z
	var target := 1.0 if approach and (open or inside) else 0.0
	var next := move_toward(door_open, target, delta * 2.5)
	if next != door_open:
		if is_zero_approx(door_open) and open:
			door_sound.play()
		door_open = next
		for i in 2:
			doors[i].position.x = (float(i) * 2.0 - 1.0) * (1.0 + 2.05 * door_open)
	if open != last_open or notice.text.is_empty():
		last_open = open
		notice.text = ("OPEN\n" if open else "CLOSED\n") + HOURS.to_upper()
	var inside_store := absf(local.x) < 10.0 and local.z > DOOR_Z and local.z < 30.0 and local.y < 5.6 and local.y > -.2
	var gain := .0 if not open else (1.0 if inside_store else .08)
	vent.volume_db = lerpf(vent.volume_db, -26.0 + linear_to_db(maxf(gain, .001)), 1.0 - exp(-delta * 5.0))
	if open and local.length_squared() < 45.0 * 45.0:
		if not vent.playing:
			vent.play()
	elif vent.playing and (vent.volume_db < -52.0 or local.length_squared() >= 45.0 * 45.0):
		vent.stop()
	for employee in employees:
		employee.advance(delta, player_at, open, peers)
	for lane in cashiers.size():
		var cashier := cashiers[lane]
		cashier.visible = open
		if not open or player_at.distance_squared_to(global_position) > 85.0 * 85.0:
			continue
		# Drive idle and transaction poses from the shared game clock.
		var cycle := minute + lane * 6.0
		var gesture := Idle.SHIFT + posmod(floori(cycle / 9.0), 3)
		var age := fposmod(cycle, 9.0)
		var elapsed := minute - checkout_starts[lane]
		if payment_pending[lane] and elapsed >= .63:
			payment_pending[lane] = false
			if elapsed < 1.2:
				confirmation_sounds[lane].play()
		var checkout := smoothstep(0.0, .28, elapsed) * (1.0 - smoothstep(.68, 1.2, elapsed))
		var animation := {"idle": Vector3(gesture, age, 1 - lane * 2), "pitch": -.38 * checkout}
		if checkout > 0.0:
			var scan := sin(clampf((elapsed - .08) / .55, 0.0, 1.0) * PI)
			var payment := sin(clampf((elapsed - .55) / .62, 0.0, 1.0) * PI)
			animation.merge({"tool": "checkout", "reach": checkout, "scan": scan,
				"payment": payment, "idle": Vector3.ZERO}, true)
		cashier.apply_sample({"at": to_global(CASHIER_POSITIONS[lane]), "yaw": global_rotation.y,
			"onboard": false, "animation": animation}, self, delta, minute, player_at)
