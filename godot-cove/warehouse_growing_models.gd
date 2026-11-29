extends RefCounted

const Kit = preload("res://scenery.gd")
const SEGMENTS := 24
static var pots := {}
static var plants := {}


static func planter(parent: Node3D, filled: bool) -> void:
	if not pots.has(filled):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material := Kit.paint(Color.WHITE, .89)
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.set_material(material)
		var profile := [Vector2(0, .037), Vector2(.275, .037), Vector2(.316, .066),
			Vector2(.405, .495), Vector2(.449, .505), Vector2(.445, .55),
			Vector2(.393, .55), Vector2(.377, .497), Vector2(.265, .087), Vector2(0, .087)]
		for ring in range(profile.size() - 1):
			for i in SEGMENTS:
				var a := TAU * i / SEGMENTS
				var b := TAU * (i + 1) / SEGMENTS
				var low: Vector2 = profile[ring]
				var high: Vector2 = profile[ring + 1]
				var tint := Color("#434a48").darkened(.05 * (i % 3))
				if ring >= 6: tint = tint.darkened(.28)
				quad(surface, radial(low, a), radial(high, a), radial(high, b), radial(low, b), tint)
		if filled:
			for i in SEGMENTS:
				var a := TAU * i / SEGMENTS
				var b := TAU * (i + 1) / SEGMENTS
				var edge_a := radial(Vector2(.371, .484), a)
				var edge_b := radial(Vector2(.371, .484), b)
				var mid_a := radial(Vector2(.22, .49 + sin(i * 2.4) * .014), a)
				var mid_b := radial(Vector2(.22, .49 + sin((i + 1) % SEGMENTS * 2.4) * .014), b)
				var soil := Color("#68503a").lightened(float(i % 5) * .025)
				quad(surface, edge_a, mid_a, mid_b, edge_b, soil)
				triangle(surface, mid_a, Vector3.UP * .493, mid_b, soil.darkened(.08))
		surface.generate_normals()
		pots[filled] = surface.commit()
	Kit.mesh_at(parent, pots[filled], Vector3.ZERO, null)


static func foliage(stage: int) -> MeshInstance3D:
	if not plants.has(stage):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material := Kit.paint(Color.WHITE, .83)
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.set_material(material)
		var height := .065 + stage * .176
		for i in 6:
			var a := TAU * i / 6
			var b := TAU * (i + 1) / 6
			quad(surface, radial(Vector2(.012, 0), a), radial(Vector2(.005, height), a),
				radial(Vector2(.005, height), b), radial(Vector2(.012, 0), b), Color("#597344"))
		var tiers := 2 + stage * 2
		for tier in tiers:
			var progress := float(tier + 1) / tiers
			var angle := tier * 2.39996
			var size := (.052 + stage * .053) * (1.12 - progress * .47)
			var root := Vector3.UP * height * progress
			for finger in range(-2 if stage >= 2 else -1, (2 if stage >= 2 else 1) + 1):
				var heading := angle + finger * .32
				var direction := Vector3(cos(heading), .11 + .035 * tier, sin(heading)).normalized()
				leaf(surface, root, direction, size * (1.0 - absf(finger) * .19), tier + finger)
		if stage >= 4:
			for i in 6:
				var height_at := height * (.67 + i * .056)
				var at := radial(Vector2(.034 + .018 * sin(i * 2.1), height_at), i * 2.4)
				for petal in 4:
					var angle := petal * TAU / 4 + i
					leaf(surface, at, Vector3(cos(angle), .75, sin(angle)).normalized(), .065, i, true)
		surface.generate_normals()
		plants[stage] = surface.commit()
	var node := MeshInstance3D.new()
	node.mesh = plants[stage]
	return node


static func radial(at: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * at.x, at.y, sin(angle) * at.x)


static func leaf(surface: SurfaceTool, root: Vector3, direction: Vector3, length: float, tint: int, flower := false) -> void:
	var across := direction.cross(Vector3.UP).normalized()
	var previous_left := root
	var previous_right := root
	var previous_mid := root
	var color := Color("#8aab55") if flower else Color("#456839").lightened(posmod(tint, 5) * .043)
	for step in range(1, 7):
		var t := step / 6.0
		var center := root + direction * length * t + Vector3.UP * sin(t * PI) * length * .15
		var width := sin(t * PI) * length * (.17 if step % 2 == 0 else .22)
		var left := center + across * width - Vector3.UP * width * .32
		var right := center - across * width - Vector3.UP * width * .32
		quad(surface, previous_left, left, center, previous_mid, color)
		quad(surface, previous_mid, center, right, previous_right, color.darkened(.15))
		previous_left = left
		previous_right = right
		previous_mid = center


static func quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(surface, a, b, c, color)
	triangle(surface, a, c, d, color)


static func triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).length_squared() < .0000000001:
		return
	surface.set_color(color)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
