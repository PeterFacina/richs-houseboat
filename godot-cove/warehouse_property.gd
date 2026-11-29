extends Node3D

const Models = preload("res://warehouse_growing_models.gd")
const Production = preload("res://warehouse_production.gd")

const Kit = preload("res://scenery.gd")
const COLUMNS := 11
const ROWS := 6
const CELL := 2.6
const PLANT_TARGET_LAYER := 1 << 19

const GOODS := {
	"rack": {"name": "Storage rack", "short": "Rack", "cost": 40, "size": Vector2i(2, 1), "description": "Adds 6 units of product storage."},
	"bench": {"name": "Worktable", "short": "Table", "cost": 25, "size": Vector2i(2, 1), "description": "Furnishes the warehouse with a work surface."},
	"crate": {"name": "Utility crate", "short": "Crate", "cost": 10, "size": Vector2i(1, 1), "description": "A compact wooden utility crate."},
	"pot": {"name": "Cannabis planter", "short": "Pot", "cost": 35, "size": Vector2i(1, 1), "description": "Holds one plant. Look at it outside Build Mode to interact."},
	"light": {"name": "Grow light", "short": "Light", "cost": 70, "size": Vector2i(1, 1), "description": "Lights nearby planters."},
	"packer": {"name": "Packaging station", "short": "Pack", "cost": 85, "size": Vector2i(2, 1), "description": "Packages harvested stock by grade."},
}
const BATCH_COST := 8
const BATCH_MINUTES := 20.0
const BATCH_YIELD := 3
const SALE_PRICE := 18
const BASE_CAPACITY := 6

# A future location supplies its own shell, coordinates and ownership visuals.
signal ownership_changed(owned: bool)

var property_id := ""
var property_name := ""
var price := 0
var floor_bounds := Rect2()
var grid_size := Vector2i(COLUMNS, ROWS)
var overlay: Node3D
var sale_position := Vector3.ZERO
var furnishings := Node3D.new()
var rendered_items := {}
var last_owned := false


func _ready() -> void:
	add_child(furnishings)


func inside(at: Vector3) -> bool:
	var p := to_local(at)
	return floor_bounds.has_point(Vector2(p.x, p.z)) and p.y >= -.5 and p.y < 3.0


func at_sale_post(at: Vector3) -> bool:
	var p := to_local(at)
	return not inside(at) and p.distance_to(sale_position) < 4.0

static func footprint(type: String, turned: bool) -> Vector2i:
	var size: Vector2i = GOODS[type].size
	return Vector2i(size.y, size.x) if turned else size


static func tile_bounds(item: Dictionary) -> Rect2i:
	return Rect2i(Vector2i(int(item.x), int(item.z)), footprint(item.type, bool(item.turned)))


func tile_center(area: Rect2i) -> Vector3:
	var center := (Vector2(area.position) + Vector2(area.size) * .5 - Vector2(grid_size) * .5) * CELL
	return Vector3(center.x, 0, center.y)


static func item_at(items: Dictionary, cell: Vector2i) -> String:
	for id: String in items:
		if tile_bounds(items[id]).has_point(cell):
			return id
	return ""


static func capacity(items: Dictionary) -> int:
	var total := BASE_CAPACITY
	for item: Dictionary in items.values():
		if item.type == "rack":
			total += 6
	return total


func sync(state: Dictionary, clock := 0.0) -> void:
	var owned := bool(state.get("owned", false))
	if owned != last_owned:
		last_owned = owned
		ownership_changed.emit(owned)
	var items: Dictionary = state.get("items", {})
	var stages := {}
	for id: String in items:
		if items[id].has("plant"):
			stages[id] = Production.stage(Production.condition(items[id].plant, clock).growth)
	for id: String in rendered_items.keys():
		if not items.has(id) or model_key(items[id], stages.get(id, -1)) != rendered_items[id].key:
			rendered_items[id].node.queue_free()
			rendered_items.erase(id)
	for id: String in items:
		if not rendered_items.has(id):
			var item: Dictionary = items[id].duplicate()
			item.stage = stages.get(id, -1)
			var prop := build_item(item)
			prop.set_meta("warehouse_tile", tile_bounds(item).position)
			prop.set_meta("warehouse_item", id)
			rendered_items[id] = {"key": model_key(item, item.stage), "node": prop}


static func model_key(item: Dictionary, growth_stage: int) -> Array:
	return [item.type, item.x, item.z, item.turned, item.get("ready_at", 0), item.get("prepared", false), growth_stage]


func build_item(item: Dictionary, parent: Node3D = null) -> StaticBody3D:
	var prop := StaticBody3D.new()
	if parent == null:
		parent = furnishings
	parent.add_child(prop)
	prop.position = tile_center(tile_bounds(item))
	prop.rotation.y = PI * .5 if item.turned else 0.0
	var timber := Kit.paint(Color("#ac8053"))
	var steel := Kit.paint(Color("#3d555d"), .5, .32)
	match item.type:
		"rack":
			for x in [-1.65, 1.65]:
				for z in [-.405, .405]:
					Kit.box_at(prop, Vector3(x, 1.03, z), Vector3(.085, 2.06, .085), steel)
			for y in [.22, .78, 1.35, 1.92]:
				Kit.box_at(prop, Vector3(0, y, 0), Vector3(3.4, .085, .90), timber)
			Kit.collider(prop, Vector3(0, 1.03, 0), Vector3(3.4, 2.06, .9))
		"bench":
			for x in [-1.5, 1.5]:
				for z in [-.35, .35]:
					Kit.box_at(prop, Vector3(x, .45, z), Vector3(.12, .9, .12), steel)
			Kit.box_at(prop, Vector3(0, .93, 0), Vector3(3.3, .14, 1.0), timber)
			Kit.collider(prop, Vector3(0, .5, 0), Vector3(3.3, 1.0, 1.0))
		"crate":
			Kit.box_at(prop, Vector3(0, .34, 0), Vector3(.95, .68, .75), timber)
			Kit.collider(prop, Vector3(0, .34, 0), Vector3(.95, .68, .75))
			for z in [-.23, .23]:
				Kit.box_at(prop, Vector3(0, .36, z), Vector3(.98, .72, .08), steel)
		"light":
			Kit.box_at(prop, Vector3(0, .06, 0), Vector3(.8, .12, .65), steel)
			Kit.box_at(prop, Vector3(0, 1.05, -.28), Vector3(.09, 2.1, .09), steel)
			Kit.box_at(prop, Vector3(0, 2.05, 0), Vector3(.8, .13, .7), steel)
			var glow := Kit.paint(Color("#ffe0ad"))
			glow.emission_enabled = true
			glow.emission = Color("#ffe0ad")
			for strip in [-.18, 0.0, .18]:
				Kit.box_at(prop, Vector3(0, 1.97, strip), Vector3(.68, .026, .075), glow)
			for rib in range(-3, 4):
				Kit.box_at(prop, Vector3(.10 * rib, 2.132, 0), Vector3(.027, .042, .61), steel)
			Kit.box_at(prop, Vector3(.18, 1.12, -.28), Vector3(.23, .25, .16), steel)
			Kit.collider(prop, Vector3(0, 1.0, 0), Vector3(.8, 2.0, .7))
		"packer":
			Kit.box_at(prop, Vector3(0, .8, 0), Vector3(2.5, .12, 1.05), timber)
			for x in [-1.0, 1.0]:
				Kit.box_at(prop, Vector3(x, .37, 0), Vector3(.12, .74, .85), steel)
			Kit.box_at(prop, Vector3(-.45, .98, 0), Vector3(.78, .24, .64), steel)
			var guard := Kit.paint(Color("#c28b4b"), .43, .35)
			for side in [-.35, .35]:
				Kit.box_at(prop, Vector3(-.45 + side, 1.20, -.12), Vector3(.075, .49, .45), steel)
			Kit.box_at(prop, Vector3(-.45, 1.42, -.12), Vector3(.8, .12, .49), guard)
			Kit.box_at(prop, Vector3(-.45, 1.26, .10), Vector3(.63, .055, .13), steel)
			var ram := Kit.box_at(prop, Vector3(-.45, 1.20, .14), Vector3(.22, .10, .12), guard)
			ram.name = "PackerRam"
			Kit.box_at(prop, Vector3(.53, 1.03, -.22), Vector3(.33, .16, .1), steel)
			Kit.box_at(prop, Vector3(.53, 1.052, -.165), Vector3(.23, .066, .012), Kit.paint(Color("#82aaa0")))
			Kit.box_at(prop, Vector3(.58, .91, 0), Vector3(.50, .08, .38), Kit.paint(Color("#ddd6b4")))
			Kit.collider(prop, Vector3(0, .49, 0), Vector3(2.5, .98, 1.05))
		"pot":
			var filled: bool = item.get("prepared", false) or item.has("plant") or item.has("ready_at")
			Models.planter(prop, filled)
			Kit.collider(prop, Vector3.UP * .275, Vector3(.86, .55, .86))
			var growth_stage := int(item.get("stage", -1))
			if growth_stage >= 0:
				build_plant(prop, growth_stage)
				var target := Area3D.new()
				target.collision_layer = PLANT_TARGET_LAYER
				target.collision_mask = 0
				target.monitoring = false
				target.monitorable = false
				prop.add_child(target)
				var height := .12 + growth_stage * .19
				Kit.collider(target, Vector3.UP * (.55 + height * .5), Vector3(.48, height, .48))
			elif float(item.get("ready_at", 0)) > 0:
				build_plant(prop, 3)
	return prop


func build_plant(parent: Node3D, growth_stage: int) -> void:
	var plant := Models.foliage(growth_stage)
	parent.add_child(plant)
	plant.position.y = .51
