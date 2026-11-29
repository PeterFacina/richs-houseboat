extends RefCounted
## Reflective exterior windows and glass doors shared by Deep River storefronts.

const Kit = preload("res://scenery.gd")

var glazing := ShaderMaterial.new()
var trim_material: Material
var door_hardware := Kit.paint(Color("#bbb9ad"), .27, .48)


func _init(trim_color := Color("#afa99d")) -> void:
	trim_material = Kit.paint(trim_color, .35, .24)
	glazing.shader = preload("res://deep_river_town_hall_glass.gdshader")
	glazing.set_shader_parameter("tone", .78)
	glazing.set_shader_parameter("reflection_strength", .43)


func add_opening(parent: Node3D, at: Vector3, width: float, height: float,
		heading := 0.0, door := false) -> void:
	var trim := Kit.box_at(parent, at, Vector3(width, height, .12), trim_material)
	trim.rotation.y = heading
	# Opaque tinted glass masks the shell. The rails sit proud of the pane.
	var kick := .21 if door else .075
	Kit.box_at(trim, Vector3(0, kick * .5 - .035, .061),
		Vector3(width - .124, height - kick - .085, .025), glazing)
	Kit.box_at(trim, Vector3(0, -.21 if door else -.38, .071),
		Vector3(width - .112, .048, .033), trim_material)
	if door:
		var pull_x := width * .31
		for y: float in [-.24, .05]:
			Kit.box_at(trim, Vector3(pull_x, y, .105), Vector3(.05, .048, .092), door_hardware)
		Kit.box_at(trim, Vector3(pull_x, -.095, .147), Vector3(.038, .34, .037), door_hardware)
