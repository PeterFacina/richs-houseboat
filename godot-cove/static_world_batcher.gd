extends RefCounted

const GRAPHICS_GROUP_PREFIX := "river_graphics_"
const MIN_BATCH_SIZE := 4
const BATCH_CELL_METRES := 24.0

static var unit_box: BoxMesh


static func batch_boxes(root: Node3D) -> Dictionary:
	var buckets: Dictionary = {}
	var inspected := 0
	var box_meshes := 0
	var rejected_children := 0
	var rejected_owners := 0
	var rejected_custom_bounds := 0
	for item: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		inspected += 1
		box_meshes += int(item.mesh is BoxMesh)
		rejected_children += int(item.get_child_count() > 0)
		rejected_owners += int(item.owner != null)
		rejected_custom_bounds += int(item.custom_aabb != AABB())
		if not eligible(item):
			continue
		var parent := item.get_parent() as Node3D
		var box := item.mesh as BoxMesh
		var material: Material = item.get_active_material(0)
		if not opaque_material(material) or not opaque_material(item.material_overlay):
			continue
		var key := bucket_key(item, parent, material)
		if not buckets.has(key):
			buckets[key] = {
				"parent": parent,
				"material": material,
				"groups": graphics_groups(item),
				"items": [],
				"sample": item,
				"world_cell": Vector3i(floori(item.global_position.x / BATCH_CELL_METRES),
					floori(item.global_position.y / BATCH_CELL_METRES), floori(item.global_position.z / BATCH_CELL_METRES)),
			}
		buckets[key].items.append(item)

	var batched_boxes := 0
	var batch_count := 0
	for bucket: Dictionary in buckets.values():
		var items: Array = bucket.items
		if items.size() < MIN_BATCH_SIZE:
			continue
		var parent := bucket.parent as Node3D
		var world_cell: Vector3i = bucket.world_cell
		var cell_center := Vector3(world_cell) * BATCH_CELL_METRES + Vector3.ONE * (BATCH_CELL_METRES * 0.5)
		var anchor := parent.to_local(cell_center)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = get_unit_box()
		multimesh.instance_count = items.size()
		for index in items.size():
			var item := items[index] as MeshInstance3D
			var box := item.mesh as BoxMesh
			multimesh.set_instance_transform(index,
				Transform3D(item.transform.basis.scaled_local(box.size), item.transform.origin - anchor))
		var source := bucket.sample as MeshInstance3D
		var instance := MultiMeshInstance3D.new()
		instance.name = "StaticBoxBatch"
		instance.multimesh = multimesh
		instance.position = anchor
		instance.material_override = bucket.material
		instance.material_overlay = source.material_overlay
		instance.cast_shadow = source.cast_shadow
		instance.transparency = source.transparency
		instance.lod_bias = source.lod_bias
		instance.layers = source.layers
		instance.gi_mode = source.gi_mode
		instance.ignore_occlusion_culling = source.ignore_occlusion_culling
		instance.extra_cull_margin = source.extra_cull_margin
		instance.sorting_offset = source.sorting_offset
		instance.visibility_range_begin = source.visibility_range_begin
		instance.visibility_range_begin_margin = source.visibility_range_begin_margin
		instance.visibility_range_end = source.visibility_range_end
		instance.visibility_range_end_margin = source.visibility_range_end_margin
		instance.visibility_range_fade_mode = source.visibility_range_fade_mode
		for group_name: StringName in bucket.groups:
			instance.add_to_group(group_name)
		if bucket.groups.is_empty():
			instance.add_to_group("river_graphics_static_prop")
		parent.add_child(instance)
		for item: MeshInstance3D in items:
			item.free()
		batched_boxes += items.size()
		batch_count += 1
	return {"boxes": batched_boxes, "batches": batch_count, "draws_saved": batched_boxes - batch_count,
		"inspected": inspected, "box_meshes": box_meshes,
		"rejected_children": rejected_children, "rejected_owners": rejected_owners,
		"rejected_custom_bounds": rejected_custom_bounds}


static func eligible(item: MeshInstance3D) -> bool:
	if not item.mesh is BoxMesh or item.get_child_count() > 0 or not auto_generated_name(item.name):
		return false
	if item.transparency > 0.0:
		return false
	if item.get_script() != null or item.owner != null or item.is_set_as_top_level() or not item.visible:
		return false
	if not item.custom_aabb == AABB() or not item.visibility_parent.is_empty():
		return false
	if item.mesh.get_surface_count() > 1:
		return false
	for group_name: StringName in item.get_groups():
		if not String(group_name).begins_with(GRAPHICS_GROUP_PREFIX):
			return false
	return item.get_parent() is Node3D


static func auto_generated_name(value: StringName) -> bool:
	if value == &"MeshInstance3D":
		return true
	var node_name := String(value)
	var suffix := ""
	if node_name.begins_with("@MeshInstance3D@"):
		suffix = node_name.trim_prefix("@MeshInstance3D@")
	elif node_name.begins_with("MeshInstance3D"):
		suffix = node_name.trim_prefix("MeshInstance3D")
	else:
		return false
	return not suffix.is_empty() and suffix.is_valid_int()


static func opaque_material(material: Material) -> bool:
	if material == null:
		return true
	if material is ShaderMaterial:
		return false
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		return base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and base.albedo_color.a >= .999
	return true


static func graphics_groups(item: MeshInstance3D) -> Array[StringName]:
	var result: Array[StringName] = []
	for group_name: StringName in item.get_groups():
		result.append(group_name)
	result.sort()
	return result


static func bucket_key(item: MeshInstance3D, parent: Node3D, material: Material) -> String:
	var group_key := ",".join(graphics_groups(item).map(func(value: StringName) -> String: return String(value)))
	var material_id := material.get_instance_id() if material != null else 0
	var world_cell := Vector3i(floori(item.global_position.x / BATCH_CELL_METRES),
		floori(item.global_position.y / BATCH_CELL_METRES), floori(item.global_position.z / BATCH_CELL_METRES))
	return "%d|%d|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		parent.get_instance_id(), world_cell.x, world_cell.y, world_cell.z, material_id, group_key,
		item.cast_shadow, item.transparency, item.lod_bias,
		item.layers, item.gi_mode, item.ignore_occlusion_culling, item.extra_cull_margin,
		item.visibility_range_begin, item.visibility_range_begin_margin, item.visibility_range_end,
		item.visibility_range_end_margin, item.visibility_range_fade_mode,
		item.material_overlay.get_instance_id() if item.material_overlay != null else 0,
		item.sorting_offset,
	]


static func get_unit_box() -> BoxMesh:
	if unit_box == null:
		unit_box = BoxMesh.new()
		unit_box.size = Vector3.ONE
	return unit_box
