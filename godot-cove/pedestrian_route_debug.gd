extends Node3D

const HEIGHT := Vector3(0, .20, 0)
const ROUTE_COLORS := [Color.ORANGE, Color.SKY_BLUE, Color.HOT_PINK, Color.YELLOW, Color.LIGHT_GREEN]

var graph_mesh := ImmediateMesh.new()
var route_mesh := ImmediateMesh.new()
var material := StandardMaterial3D.new()
var interval := 0.0


func _ready() -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	for mesh in [graph_mesh, route_mesh]:
		var view := MeshInstance3D.new()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.mesh = mesh
		add_child(view)


func build(routes, named: Dictionary) -> void:
	graph_mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for a in routes.points.size():
		var component: int = routes.components[a]
		var color := Color.from_hsv(fposmod(component * .618034, 1.0), .72, .74)
		for b: int in routes.graph.get_point_connections(a):
			if b > a:
				line(graph_mesh, routes.points[a], routes.points[b], color)
	graph_mesh.surface_end()
	for node: int in named:
		var label := Label3D.new()
		label.text = named[node]
		label.position = routes.points[node] + Vector3.UP * 1.25
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.visibility_range_end = 180.0
		label.font_size = 28
		add_child(label)


func update_routes(delta: float, routes, residents: Array) -> void:
	interval -= delta
	if interval > 0:
		return
	interval = .20
	route_mesh.clear_surfaces()
	if routes.blocked_edges.is_empty() and not residents.any(func(walker) -> bool: return walker.destination >= 0):
		return
	route_mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in residents.size():
		var walker = residents[i]
		if walker.destination < 0 or not walker.feet.is_finite():
			continue
		var color: Color = ROUTE_COLORS[i % ROUTE_COLORS.size()]
		var previous: Vector3 = walker.feet + HEIGHT
		for next in range(walker.next, walker.path.size()):
			var point: Vector3 = routes.points[walker.path[next]] + HEIGHT
			line(route_mesh, previous, point, color)
			previous = point
		var finish: Vector3 = routes.points[walker.destination]
		line(route_mesh, finish, finish + Vector3.UP * 2.0, color)
		for direction: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			line(route_mesh, finish - direction * .75, finish + direction * .75, color)
	for edge: Vector2i in routes.blocked_edges:
		line(route_mesh, routes.points[edge.x] + HEIGHT, routes.points[edge.y] + HEIGHT, Color.RED)
	route_mesh.surface_end()


static func line(mesh: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(a + HEIGHT)
	mesh.surface_add_vertex(b + HEIGHT)
