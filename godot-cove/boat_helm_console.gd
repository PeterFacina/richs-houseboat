extends Node3D

const Kit = preload("res://scenery.gd")
const Tools = preload("res://crew_tools.gd")

var trim := Kit.paint(Color("#253332"), .64)
var metal := Kit.paint(Color("#b5bfbc"), .38, .49)
var accent := Kit.paint(Color("#b79355"), .43, .38)
var grip := Kit.paint(Color("#242b29"), .47)
var speed_needle: Node3D
var rpm_needle: Node3D
var fuel_needle: Node3D
var voltage_needle: Node3D
var ignition_key: Node3D
var throttle_lever: Node3D
var gauge_faces: Array[StandardMaterial3D] = []
var status_lights: Dictionary = {}
var indicator_states: Dictionary = {}
var skiff_helm := false
var fish_finder_mount: Node3D
var fish_finder_glass: MeshInstance3D


func build(boat: Node3D, lever_pose: Transform3D) -> void:
	skiff_helm = boat.uses_battery()
	var fascia := Kit.paint(Color("#31505a") if skiff_helm else Color("#37423d"), .52)
	var inset := Kit.paint(Color("#132327") if skiff_helm else Color("#202724"), .44)
	var edge := Kit.paint(Color("#d8ded8") if skiff_helm else Color("#bd9c68"), .38, .44)
	Kit.box_at(self, Vector3(0, 0, -.005), Vector3(.664, .292, .085), trim)
	Kit.box_at(self, Vector3(0, .003, .043), Vector3(.642, .274, .022), fascia)
	Kit.box_at(self, Vector3(0, .004, .056), Vector3(.614, .244, .012), inset)
	if skiff_helm:
		Kit.box_at(self, Vector3(0, .132, .041), Vector3(.638, .022, .042), edge)
		Kit.box_at(self, Vector3(0, -.133, .041), Vector3(.638, .018, .040), trim)
		# Compact silver bezels and a broad, even four-dial instrument row.
		build_gauge("km/h", "0", "30", Vector3(-.194, .030, .068), .050, "speed")
		build_gauge("RPM", "0", "6", Vector3(-.064, .030, .068), .050, "rpm")
		build_gauge("CHG", "E", "F", Vector3(.066, .030, .068), .050, "fuel")
		build_gauge("VOLTS", "10", "16", Vector3(.196, .030, .068), .050, "voltage")
	else:
		# Warm wood brow and two primary dials with smaller service gauges below.
		Kit.box_at(self, Vector3(0, .132, .041), Vector3(.638, .024, .045), edge)
		Kit.box_at(self, Vector3(0, -.133, .041), Vector3(.638, .018, .040), accent)
		Kit.box_at(self, Vector3(0, .055, .068), Vector3(.574, .012, .008), accent)
		build_gauge("km/h", "0", "30", Vector3(-.145, .040, .068), .062, "speed")
		build_gauge("RPM", "0", "6", Vector3(.015, .040, .068), .062, "rpm")
		build_gauge("FUEL", "E", "F", Vector3(.166, .069, .068), .043, "fuel")
		build_gauge("VOLTS", "10", "16", Vector3(.166, -.039, .068), .043, "voltage")

	build_switch_bank(edge, inset)
	ignition_key = build_ignition_key(self, Vector3(.275, -.094, .072), edge, accent, grip)
	var quadrant := Node3D.new()
	quadrant.name = "ThrottleQuadrant"
	boat.add_child(quadrant)
	quadrant.transform = lever_pose
	Kit.box_at(quadrant, Vector3(.050, -.032, .008), Vector3(.142, .123, .252), trim)
	Kit.box_at(quadrant, Vector3(.050, .030, .140), Vector3(.125, .018, .014), accent)
	throttle_lever = Node3D.new()
	throttle_lever.name = "ThrottleLever"
	quadrant.add_child(throttle_lever)
	Tools.tube(throttle_lever, Vector3.ZERO, Vector3(0, .19, 0), .018, .015, metal)
	Kit.box_at(throttle_lever, Vector3(0, .192, 0), Vector3(.086, .046, .060), grip)
	Kit.box_at(throttle_lever, Vector3(-.018, .218, .005), Vector3(.026, .009, .028), accent)
	Kit.box_at(throttle_lever, Vector3(.032, .18, .0), Vector3(.020, .024, .024), metal)


func build_switch_bank(edge: Material, dark: Material) -> void:
	# Guarded marine rocker switches and indicator lamps; existing gameplay actions
	# operate the pump and anchor, while these lamps mirror their live state.
	for index in 3:
		var x := -.150 + float(index) * .094
		Kit.box_at(self, Vector3(x, -.100, .065), Vector3(.060, .045, .014), edge)
		Kit.box_at(self, Vector3(x, -.101, .074), Vector3(.048, .032, .010), dark)
		Kit.box_at(self, Vector3(x, -.101, .082), Vector3(.023, .018, .010), grip)
		var lamp_mat := Kit.paint(Color("#242b29"), .32, .4)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color.BLACK
		lamp_mat.emission_energy_multiplier = 0.0
		var lamp := Kit.box_at(self, Vector3(x, -.065, .076), Vector3(.018, .011, .008), lamp_mat)
		lamp.name = ["PumpIndicator", "AnchorIndicator", "EngineIndicator"][index]
		status_lights[["pump", "anchor", "engine"][index]] = lamp_mat
		var caption := face(["PUMP", "ANCH", "RUN"][index], Vector3(x - .022, -.137, .069), .00035, Color("#d1d8cb"))
		caption.font_size = 13
	# Two guarded breakers beside the ignition switch.
	for index in 2:
		var x := .174 + float(index) * .044
		Kit.box_at(self, Vector3(x, -.095, .071), Vector3(.023, .039, .017), edge)
		Kit.box_at(self, Vector3(x, -.094, .083), Vector3(.009, .026, .009), grip)


static func build_ignition_key(panel: Node3D, at: Vector3, bezel: Material, brass: Material, handle: Material) -> Node3D:
	Tools.tube(panel, at - Vector3(0, 0, .027), at - Vector3(0, 0, .008), .029, .027, bezel)
	var key := Node3D.new()
	key.name = "IgnitionKey"
	panel.add_child(key)
	key.position = at
	Kit.box_at(key, Vector3(0, .006, .004), Vector3(.012, .015, .034), brass)
	Kit.box_at(key, Vector3(0, .015, .025), Vector3(.050, .029, .017), handle)
	Kit.box_at(key, Vector3(0, .024, .034), Vector3(.037, .006, .005), brass)
	return key


static func aims_at_key(key: Node3D, origin: Vector3, forward: Vector3) -> bool:
	var offset := key.global_position - origin
	var distance := offset.dot(forward)
	return distance > 0.0 and distance < 1.8 and (offset - forward * distance).length_squared() < .0025


func face(value: String, at: Vector3, pixel: float, ink: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = at
	label.pixel_size = pixel
	label.font_size = 36
	label.outline_size = 0
	label.modulate = ink
	add_child(label)
	return label


func build_gauge(title: String, low: String, high: String, at: Vector3, radius: float, kind: String) -> void:
	var root := Node3D.new()
	root.name = "%sGauge" % kind.capitalize()
	root.position = at
	add_child(root)
	var cup := CylinderMesh.new()
	cup.top_radius = radius + .006
	cup.bottom_radius = radius + .006
	cup.height = .022
	cup.radial_segments = 24
	Kit.mesh_at(root, cup, Vector3(0, 0, -.004), trim).rotation.x = PI * .5
	Tools.tube(root, Vector3(0, 0, .008), Vector3(0, 0, .016), radius + .002, radius + .002, metal)
	var bezel := CylinderMesh.new()
	bezel.top_radius = radius
	bezel.bottom_radius = radius
	bezel.height = .008
	bezel.radial_segments = 24
	var dial_material := Kit.paint(Color("#101918") if not skiff_helm else Color("#17211f"), .42, .1)
	gauge_faces.append(dial_material)
	Kit.mesh_at(root, bezel, Vector3(0, 0, .018), dial_material).rotation.x = PI * .5
	var major_transforms: Array[Transform3D] = []
	var minor_transforms: Array[Transform3D] = []
	var tick_mesh := BoxMesh.new()
	tick_mesh.size = Vector3(.0022, .010, .002)
	for tick in 11:
		var angle := lerpf(-2.35, 2.35, float(tick) / 10.0)
		var outer_radius := radius * (.81 if tick % 2 == 0 else .75)
		var center := Vector3(cos(angle) * (outer_radius + radius * .035),
			sin(angle) * (outer_radius + radius * .035), .024)
		var tick_basis := Basis(Vector3.FORWARD, angle - PI * .5)
		var tick_transform := Transform3D(tick_basis, center)
		if tick % 2 == 0:
			major_transforms.append(tick_transform)
		else:
			minor_transforms.append(tick_transform)
	add_tick_instances(root, tick_mesh, major_transforms, accent, "MajorTicks")
	add_tick_instances(root, tick_mesh, minor_transforms, metal, "MinorTicks")
	var needle := Node3D.new()
	needle.name = "Needle"
	root.add_child(needle)
	var needle_mat := Kit.paint(Color("#e8c578"), .30, .4)
	Tools.tube(needle, Vector3(0, -.005, .029), Vector3(0, radius * .64, .029), .0024, .0012, needle_mat)
	var hub := CylinderMesh.new()
	hub.top_radius = .005
	hub.bottom_radius = .005
	hub.height = .004
	Kit.mesh_at(needle, hub, Vector3(0, 0, .030), metal).rotation.x = PI * .5
	var heading := face(title, Vector3(-radius * .52, -.004, .028), .00048, Color("#e5e9df"))
	heading.font_size = 13
	for index in 2:
		var text := low if index == 0 else high
		var angle := -2.25 if index == 0 else 2.25
		var point := Vector3(cos(angle), sin(angle), .029) * radius * .77
		var marking := face(text, Vector3(point.x - .006, point.y - .005, point.z), .00042, Color("#d2d9d0"))
		marking.font_size = 13
	var middle_values := ["10", "20"] if kind == "speed" else ( ["2", "4"] if kind == "rpm" else (["12", "14"] if kind == "voltage" else ["1/2"]) )
	var positions := [.333, .667] if kind != "fuel" else [.5]
	for index in positions.size():
		var fraction: float = positions[index]
		var angle := lerpf(-2.35, 2.35, fraction)
		var point := at + Vector3(cos(angle), sin(angle), 0) * radius * .47
		var marking := face(middle_values[index], Vector3(point.x - .007, point.y - .004, at.z + .030), .00038, Color("#cbd3ca"))
		marking.font_size = 11
	match kind:
		"speed": speed_needle = needle
		"rpm": rpm_needle = needle
		"fuel": fuel_needle = needle
		"voltage": voltage_needle = needle


func add_tick_instances(parent: Node3D, mesh: Mesh, transforms: Array[Transform3D], material: Material, node_name: String) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	parent.add_child(instance)


func attach_fish_finder(texture: Texture2D) -> void:
	if is_instance_valid(fish_finder_mount):
		return
	fish_finder_mount = Node3D.new()
	fish_finder_mount.name = "HelmFishFinder"
	add_child(fish_finder_mount)
	fish_finder_mount.position = Vector3(.258, .112, .046)
	var housing := Kit.paint(Color("#101819"), .54)
	Kit.box_at(fish_finder_mount, Vector3(0, .015, 0), Vector3(.105, .070, .034), trim)
	Kit.box_at(fish_finder_mount, Vector3(0, .015, .019), Vector3(.092, .056, .009), housing)
	var glass := QuadMesh.new()
	glass.size = Vector2(.083, .047)
	var active := StandardMaterial3D.new()
	active.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	active.albedo_texture = texture
	fish_finder_glass = Kit.mesh_at(fish_finder_mount, glass, Vector3(0, .016, .025), active)


func update_instruments(speed: float, throttle: float, rpm: float, powered: bool,
		fuel_fraction: float = 1.0, charge_fraction: float = 1.0, voltage: float = 12.6,
		anchor_deployed: bool = false, pump_on: bool = false) -> void:
	if not is_instance_valid(throttle_lever):
		return
	throttle_lever.rotation.x = -throttle * 1.02
	speed_needle.rotation.z = gauge_rotation(absf(speed) * 3.6 / 30.0)
	rpm_needle.rotation.z = gauge_rotation(rpm / 6000.0)
	fuel_needle.rotation.z = gauge_rotation(charge_fraction if skiff_helm else fuel_fraction)
	voltage_needle.rotation.z = gauge_rotation((voltage - 10.0) / 6.0)
	for gauge_face: StandardMaterial3D in gauge_faces:
		gauge_face.emission_enabled = powered
		gauge_face.emission = Color("#75a27f") if powered else Color.BLACK
		gauge_face.emission_energy_multiplier = .12 if powered else 0.0
	set_indicator("engine", powered)
	set_indicator("anchor", anchor_deployed)
	set_indicator("pump", pump_on)


func gauge_rotation(value: float) -> float:
	# Dials are drawn at these angles while the needle mesh points up the face.
	return lerpf(-2.35, 2.35, clampf(value, 0.0, 1.0)) - PI * .5


func set_indicator(name: String, active: bool) -> void:
	if bool(indicator_states.get(name, false)) == active:
		return
	indicator_states[name] = active
	var material: StandardMaterial3D = status_lights.get(name)
	if material == null:
		return
	var color := Color.BLACK
	if active:
		match name:
			"pump": color = Color("#71d1b0")
			"anchor": color = Color("#f0b84e")
			"engine": color = Color("#73ca79")
	material.emission = color
	material.emission_energy_multiplier = .8 if active else 0.0
