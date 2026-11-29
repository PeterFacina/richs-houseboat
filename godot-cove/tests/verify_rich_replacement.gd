extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("RICH CHECK ", label, ": ", ok)
	if not ok:
		failures += 1

func check_imported_surfaces(model: Node3D) -> void:
	var normal_mapped := 0
	var goatee := 0
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for index in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(index) as StandardMaterial3D
			if material == null:
				continue
			var format: int = node.mesh.surface_get_format(index)
			if material.normal_enabled and material.normal_texture != null:
				normal_mapped += 1
				check(format & Mesh.ARRAY_FORMAT_TEX_UV != 0 and format & Mesh.ARRAY_FORMAT_TANGENT != 0,
					"Normal-mapped surface has UVs and tangents: " + material.resource_name)
			if material.resource_name.begins_with("Rich_Goatee_V2_Color_"):
				goatee += 1
				check(not material.normal_enabled
					and node.skin != null
					and format & Mesh.ARRAY_FORMAT_BONES != 0 and format & Mesh.ARRAY_FORMAT_WEIGHTS != 0,
					"Color-only goatee surface retains skinning: " + material.resource_name)
	check(normal_mapped == 7, "All seven normal-mapped surfaces checked")
	check(goatee == 4, "All four color-only goatee surfaces checked")


func run() -> void:
	var rich = load("res://rich_model.gd").new()
	root.add_child(rich)
	rich.build()
	var visual = rich.replacement
	var skeleton: Skeleton3D = visual.skeleton
	check_imported_surfaces(visual.model)
	check(skeleton.get_bone_count() == 53, "MPFB rig loaded")
	check(visual.mouths.size() == 4, "face and attachments share dialogue morph")
	var placement: Transform3D = rich.transform
	rich.pose(1, 2, 0, 0, "", 0, 0)
	visual.sync_pose()
	var rest: Transform3D = skeleton.get_bone_global_pose(skeleton.find_bone("hand_l"))
	for gesture in ["point", "greet", "measure", "shrug", "talk"]:
		rich.pose(1, 2, .3, .1, gesture, 2, .7)
		visual.sync_pose()
		var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand_l"))
		check(hand.origin.distance_to(rest.origin) > .05, gesture + " reaches skeleton")
		check(rich.transform == placement, gesture + " preserves placement")
	for activity in ["rail", "sonar", "wrench"]:
		rich.pose(1, 2, 0, 0, "", 0, 0, 0, 0, activity, 2)
		visual.sync_pose()
		check(skeleton.get_bone_global_pose(skeleton.find_bone("hand_r")).is_finite(), activity + " finite pose")
	for i in 32:
		rich.pose(1, i * .05, 0, 0, "", 0, 0, i * .025, 1)
		visual.sync_pose()
		for id in skeleton.get_bone_count():
			check(skeleton.get_bone_global_pose(id).is_finite(), "walk bone finite") if not skeleton.get_bone_global_pose(id).is_finite() else null
	rich.pose(1, 2, 0, 0, "", 0, 0, 0, 0, "", 0, true)
	visual.sync_pose()
	check(visual.seated, "existing seated flag retargeted")
	for i in 2:
		var prop: Node3D = rich.wrists[i].get_node("BoxEndWrench" if i == 0 else "BeerCan")
		var mount: Node3D = visual.mounts[prop]
		var bone := skeleton.find_bone("hand_r" if i == 0 else "hand_l")
		var hand := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
		var grip_center := mount.global_position if i == 0 else mount.to_global(Vector3.UP * .058)
		check(grip_center.distance_to(hand) < .15, "seated prop follows hand")
	check(rich.transform == placement, "seated pose preserves world placement")
	var no_props = load("res://rich_model.gd").new()
	root.add_child(no_props)
	no_props.build(false)
	check(not no_props.wrists[1].has_node("BeerCan"), "tennis excludes story props")
	print("RICH REPLACEMENT FAILURES: ", failures)
	quit(1 if failures else 0)
