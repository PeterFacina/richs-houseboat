extends RefCounted

const SETTINGS := "user://river_graphics.cfg"
const NAMES := ["Performance", "Balanced", "Scenic", "Custom"]
const DRAW_DISTANCE := [2400.0, 4200.0, 8700.0]
const SHADOW_DISTANCE := [72.0, 125.0, 230.0]
const WATER_GRID := [72, 112, 180]
const RANGES := {
	"riverside_grass": [55.0, 72.0, 118.0],
	"riverside_leaves": [55.0, 82.0, 120.0],
	"riverside_tree": [105.0, 175.0, 240.0],
	"tree_detail": [135.0, 235.0, 360.0],
	"tree_silhouette": [1220.0, 2150.0, 4150.0],
	"tree_stem": [420.0, 680.0, 1150.0],
	"regional_crown": [1500.0, 2750.0, 5200.0],
	"regional_trunk": [320.0, 510.0, 750.0],
	"building_shell": [1700.0, 2950.0, 5650.0],
	"building_detail": [170.0, 320.0, 650.0],
	"static_prop": [170.0, 320.0, 650.0],
}
const CUSTOM_DEFAULTS := {
	"terrain": 8700.0,
	"buildings": 5650.0,
	"vegetation": 5200.0,
	"props": 650.0,
	"shadows": 230.0,
}
const VEGETATION_KINDS := ["riverside_grass", "riverside_leaves", "riverside_tree", "tree_detail",
	"tree_silhouette", "tree_stem", "regional_crown", "regional_trunk"]

var level := 1
var custom_distances: Dictionary = CUSTOM_DEFAULTS.duplicate()


static func batch(instance: GeometryInstance3D, kind: String) -> void:
	instance.add_to_group("river_graphics_" + kind)


func load_setting() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS) == OK:
		level = clampi(int(config.get_value("graphics", "level", 1)), 0, NAMES.size() - 1)
		for key: String in CUSTOM_DEFAULTS:
			custom_distances[key] = clampf(float(config.get_value("graphics", key, CUSTOM_DEFAULTS[key])),
				CUSTOM_LIMITS[key][0], CUSTOM_LIMITS[key][1])


func advance() -> void:
	level = (level + 1) % NAMES.size()
	save_setting()


const CUSTOM_LIMITS := {
	"terrain": [2400.0, 8700.0],
	"buildings": [800.0, 7000.0],
	"vegetation": [1200.0, 6500.0],
	"props": [80.0, 1500.0],
	"shadows": [0.0, 500.0],
}


func save_setting() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "level", level)
	for key: String in CUSTOM_DEFAULTS:
		config.set_value("graphics", key, custom_distances[key])
	config.save(SETTINGS)


func set_custom_distance(key: String, distance: float) -> void:
	if not CUSTOM_LIMITS.has(key):
		return
	custom_distances[key] = clampf(distance, CUSTOM_LIMITS[key][0], CUSTOM_LIMITS[key][1])
	save_setting()


func apply(river: Node3D, view: Camera3D) -> void:
	var distance: float = DRAW_DISTANCE[level] if level < DRAW_DISTANCE.size() else custom_distances.terrain
	var shadows: float = SHADOW_DISTANCE[level] if level < SHADOW_DISTANCE.size() else custom_distances.shadows
	var viewport := view.get_viewport()
	viewport.msaa_3d = [Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X, Viewport.MSAA_4X][level]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.far = distance
	river.landscape_light.directional_shadow_max_distance = shadows
	river.set_water_grid(WATER_GRID[level] if level < WATER_GRID.size() else WATER_GRID[1])
	river.fog_scale = pow(DRAW_DISTANCE[2] / distance, .82)
	river.landscape_environment.fog_density = river.sky_fog_density * river.fog_scale
	for kind: String in RANGES:
		for item: GeometryInstance3D in river.get_tree().get_nodes_in_group("river_graphics_" + kind):
			if not river.is_ancestor_of(item):
				continue
			var cutoff: float = RANGES[kind][level] if level < 3 else custom_range(kind)
			item.visibility_range_end = cutoff
			item.visibility_range_end_margin = 14.0
			if kind == "riverside_grass" and item is MultiMeshInstance3D:
				var grass_batch := item as MultiMeshInstance3D
				grass_batch.multimesh.visible_instance_count = -1
				if grass_batch.material_override is ShaderMaterial:
					var material := grass_batch.material_override as ShaderMaterial
					material.set_shader_parameter("fade_start", cutoff - 24.0)
					material.set_shader_parameter("fade_end", cutoff - 4.0)
			if kind == "tree_silhouette":
				item.visibility_range_begin = RANGES["tree_detail"][level] if level < 3 else custom_range("tree_detail")
				item.visibility_range_begin_margin = 14.0


func custom_range(kind: String) -> float:
	if kind == "building_shell":
		return custom_distances.buildings
	if kind == "building_detail":
		return custom_distances.props
	if kind == "static_prop":
		return custom_distances.props
	if VEGETATION_KINDS.has(kind):
		return RANGES[kind][2] * custom_distances.vegetation / RANGES["regional_crown"][2]
	return RANGES[kind][2]


func description() -> String:
	var distance: float = DRAW_DISTANCE[level] if level < DRAW_DISTANCE.size() else custom_distances.terrain
	return "%s · %.1f km · %s" % [NAMES[level], distance / 1000.0, ["2x MSAA", "4x MSAA", "8x MSAA", "4x MSAA"][level]]
