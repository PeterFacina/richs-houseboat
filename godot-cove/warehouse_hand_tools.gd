extends RefCounted

const Kit = preload("res://scenery.gd")
const Hands = preload("res://river_hands.gd")
const DURATION := .85


static func build(parent: Node3D, tool: String) -> Node3D:
	var model := Node3D.new()
	parent.add_child(model)
	if tool == "can":
		var enamel := Kit.paint(Color("#438777"), .45, .2)
		var dark := Kit.paint(Color("#234d46"), .6)
		cylinder(model, Vector3(0, -.09, 0), .105, .12, .17, enamel)
		cylinder(model, Vector3(0, .002, 0), .038, .044, .018, dark)
		cylinder(model, Vector3(.13, -.055, 0), .017, .034, .17, enamel, -1.12)
		cylinder(model, Vector3(.21, -.016, 0), .041, .027, .035, dark, -1.12)
		var handle := TorusMesh.new()
		handle.inner_radius = .046
		handle.outer_radius = .059
		handle.rings = 12
		handle.ring_segments = 6
		var grip := Kit.mesh_at(model, handle, Vector3(-.098, .017, 0), enamel)
		grip.rotation.x = PI * .5
	else:
		var paper := Kit.paint(Color("#d4b381"))
		var green := Kit.paint(Color("#587338"))
		Kit.box_at(model, Vector3(0, -.025, 0), Vector3(.14, .19, .075), paper)
		Kit.box_at(model, Vector3(0, .074, 0), Vector3(.15, .012, .055), green)
		Kit.box_at(model, Vector3(0, -.025, .038), Vector3(.103, .09, .005), green)
		Kit.box_at(model, Vector3(0, -.025, -.038), Vector3(.103, .09, .005), green)
	model.hide()
	return model


static func cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float,
		material: Material, angle := 0.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	Kit.mesh_at(parent, mesh, at, material).rotation.z = angle


static func placement_effect(parent: Node3D, at: Vector3, action: String) -> void:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.amount = 18 if action == "water" else 10
	particles.lifetime = .46
	particles.explosiveness = .36
	particles.direction = Vector3.DOWN if action in ["water", "feed"] else Vector3.UP
	particles.spread = 25.0
	particles.initial_velocity_min = .24
	particles.initial_velocity_max = .85
	particles.gravity = Vector3.DOWN * 2.1
	var fleck := BoxMesh.new()
	fleck.size = Vector3(.012, .024, .012)
	fleck.material = Kit.paint(Color("#82cce7") if action == "water" else Color("#c3ae76"), .43)
	particles.mesh = fleck
	parent.add_child(particles)
	particles.position = at
	particles.emitting = true
	particles.finished.connect(particles.queue_free)

static func pour_sound(water: bool) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 16000
	var frames := 6000
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 314 if water else 817
	var filtered := 0.0
	for frame in frames:
		var time := float(frame) / clip.mix_rate
		filtered = lerpf(filtered, noise.randf_range(-1, 1), .26 if water else .62)
		var pulse := .55 + .45 * sin(time * TAU * (24.0 if water else 13.0))
		var envelope := sin(float(frame) / frames * PI)
		samples.encode_s16(frame * 2, int(filtered * pulse * envelope * 18000.0))
	clip.data = samples
	return clip
