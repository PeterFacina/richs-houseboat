extends RefCounted

const Kit = preload("res://scenery.gd")
const Hands = preload("res://river_hands.gd")
const DURATION := .95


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
		cylinder(model, Vector3(0, -.163, 0), .113, .112, .022, dark)
		cylinder(model, Vector3(.226, -.009, 0), .039, .039, .013, Kit.paint(Color("#91a9a0"), .4, .6), -1.12)
		var handle := TorusMesh.new()
		handle.inner_radius = .046
		handle.outer_radius = .059
		handle.rings = 12
		handle.ring_segments = 6
		var grip := Kit.mesh_at(model, handle, Vector3(-.098, .017, 0), enamel)
		grip.rotation.x = PI * .5
	else:
		var small := tool in ["seed", "packet"]
		var paper := Kit.paint(Color("#d6c19b") if small else Color("#d4b381"))
		var green := Kit.paint(Color("#587338"))
		Kit.box_at(model, Vector3(0, -.025, 0), Vector3(.14, .19, .075), paper)
		Kit.box_at(model, Vector3(0, .074, 0), Vector3(.15, .012, .055), green)
		Kit.box_at(model, Vector3(0, -.025, .038), Vector3(.103, .09, .005), green)
		Kit.box_at(model, Vector3(0, -.025, -.038), Vector3(.103, .09, .005), green)
		for z in [-.041, .041]:
			for line in range(3):
				Kit.box_at(model, Vector3(0, -.017 - .011 * line, z), Vector3(.057 - .009 * line, .004, .002), paper)
		if small:
			model.scale = Vector3(.61, .60, .26) if tool == "seed" else Vector3(.80, .50, .63)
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
	particles.direction = Vector3.DOWN if action in ["water", "feed", "plant", "prepare"] else Vector3.UP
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

static func target_marker() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = .468
	ring.outer_radius = .490
	ring.rings = 24
	ring.ring_segments = 5
	node.mesh = ring
	var material := Kit.paint(Color(.76, .89, .68, .62))
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func action_pose(tool: String, action: String, phase: float) -> Dictionary:
	var reach := smoothstep(0.0, .35, phase) * (1.0 - smoothstep(.68, 1.0, phase))
	var position := Vector3(.225, -.185, -.59)
	var rotation := Vector3(.02, 2.40 if tool == "can" else -.27, .04)
	match action:
		"water":
			position += Vector3(-.105, .058, -.115) * reach
			rotation += Vector3(-.14, .14, -1.05) * reach
		"prepare":
			position += Vector3(-.14, .085, -.15) * reach
			rotation += Vector3(.70, .23, -.89) * reach
		"feed":
			position += Vector3(-.11, .052, -.14) * reach
			rotation += Vector3(.33, sin(phase * TAU * 4.0) * .19, -.66) * reach
		"plant":
			position += Vector3(-.065, .02, -.095) * reach
			rotation += Vector3(.38, -.30, -.26) * reach
		"reap":
			position += Vector3(-.12, .065, -.23) * reach
			rotation += Vector3(-.30, -.16, -.08) * reach
		"pack":
			position += Vector3(-.13, .02, -.21) * reach
			rotation += Vector3(.70, .04, -.13) * reach
	return {"position": position, "rotation": rotation}


static func pose_hands(hands: Array[Node3D], tool: String, action: String, phase: float) -> void:
	var reach := smoothstep(.10, .37, phase) * (1.0 - smoothstep(.62, .91, phase))
	var left := Vector3(-.04, -.094, .025)
	var right := Vector3(.061, .064, -.006)
	var left_turn := Vector3(-.40, .96, .09)
	var right_turn := Vector3(.14, -.67, -.12)
	var left_pose := "carry"
	var right_pose := "hold"
	match tool:
		"can":
			left = Vector3(.048, -.133, .038)
			right = Vector3(-.098, .062, .019)
			left_turn = Vector3(-.61, .89, .22)
			right_turn = Vector3(.13, -.42, 1.28)
			right_pose = "shaft"
			left += Vector3(.016, -.012, -.018) * reach
		"feed":
			left = Vector3(-.052, -.096, .025)
			right = Vector3(.047, .073, .014)
			right_turn = Vector3(.06, -.48, -.49)
			right_pose = "pinch"
			left += Vector3(-.015, .018, .008) * reach
		"seed":
			left = Vector3(-.032, -.045, .015)
			right = Vector3(.034, .032, .016) + Vector3(-.055, -.10, -.22) * reach
			left_pose = "pinch"
			right_pose = "pinch" if reach < .82 else "relaxed"
			right_turn += Vector3(.71, -.27, -.22) * reach
		"packet":
			left = Vector3(-.048, -.037, .022)
			right = Vector3(.048, .014, .025) + Vector3(-.024, -.041, -.045) * reach
			right_pose = "pinch"
		_:
			left = Vector3(-.15, -.085, .015) + Vector3(.047, .018, -.097) * reach
			right = Vector3(.042, -.056, .009) + Vector3(-.043, .031, -.18) * reach
			left_pose = "relaxed"
			right_pose = "pinch" if reach > .56 else "relaxed"
			right_turn += Vector3(.54, -.31, -.22) * reach
	Hands.align(hands[0], left, Basis.from_euler(left_turn), left_pose)
	Hands.align(hands[1], right, Basis.from_euler(right_turn), right_pose)

static func sleeve(parent: Node3D) -> Node3D:
	var model := CylinderMesh.new()
	model.top_radius = .034
	model.bottom_radius = .051
	model.height = 1.0
	model.radial_segments = 10
	var node := Kit.mesh_at(parent, model, Vector3.ZERO, Kit.paint(Color("#465653"), .89))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func fit_sleeve(arm: Node3D, hand: Node3D, elbow: Vector3) -> void:
	var wrist := hand.transform * Hands.wrist(hand)
	var span := wrist - elbow
	var up := span.normalized()
	var right := up.cross(Vector3.FORWARD).normalized()
	arm.transform = Transform3D(Basis(right, span, right.cross(up)), (wrist + elbow) * .5)
