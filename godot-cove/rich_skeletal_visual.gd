extends Node3D
## Retarget Rich's original procedural joint handles; no movement or quest ownership.

var source: Node3D
var skeleton: Skeleton3D
var model: Node3D
var rests: Array[Transform3D] = []
var axes: Basis
var inverse_axes: Basis
var seated := false
var mounts: Dictionary = {}
var beer_socket: BoneAttachment3D
var mouths: Array[MeshInstance3D] = []


func setup(handles: Node3D) -> void:
	source = handles
	model = preload("res://deep_river/rich/rich_v2.glb").instantiate()
	add_child(model)
	# Existing Rich is 1.65m tall. Normalize the visual, preserving world placements.
	model.scale = Vector3.ONE * .91
	model.position.y = .009
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	axes = (global_basis.inverse() * skeleton.global_basis).orthonormalized()
	inverse_axes = axes.inverse()
	for id in skeleton.get_bone_count():
		rests.append(skeleton.get_bone_global_rest(id))
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.find_blend_shape_by_name("RichJaw") >= 0:
			mouths.append(mesh)
	process_priority = 100
	sync_pose()


func _process(_delta: float) -> void:
	# Runs after title and tennis have applied their direct joint edits.
	sync_pose()


func rotate_world(bone: String, rotation_basis: Basis) -> void:
	var id := skeleton.find_bone(bone)
	var target := inverse_axes * rotation_basis * axes * rests[id].basis
	var parent := skeleton.get_bone_parent(id)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var local := parent_basis.inverse() * target
	skeleton.set_bone_pose_rotation(id, local.orthonormalized().get_rotation_quaternion())


func aim(bone: String, child: String, handle: Node3D) -> void:
	var id := skeleton.find_bone(bone)
	var next := skeleton.find_bone(child)
	var direction := axes * (rests[next].origin - rests[id].origin).normalized()
	var correction := Basis(Quaternion(direction, Vector3.DOWN))
	var handle_basis := (source.global_basis.inverse() * handle.global_basis).orthonormalized()
	rotate_world(bone, handle_basis * correction)


func curl_grip(wrist: Node3D, suffix: String, side: float) -> void:
	var beer := wrist.get_node_or_null("BeerCan") as Node3D
	var wrench := wrist.get_node_or_null("BoxEndWrench") as Node3D
	var holding_beer := beer != null and beer.visible
	if not holding_beer and (wrench == null or not wrench.visible):
		return
	if holding_beer:
		wrap_can_fingers(beer, wrist, suffix, side)
		return
	var inward := skeleton.global_basis.inverse() * (wrist.global_basis * Vector3(side, 0, -.35))
	for finger in ["index", "middle", "ring", "pinky"]:
		for joint in 3:
			var id := skeleton.find_bone("%s_0%d%s" % [finger, joint + 1, suffix])
			var bone := skeleton.get_bone_global_pose(id)
			var axis := bone.basis.y.normalized().cross(inward.normalized()).normalized()
			var angle := 0.82 + .12 * joint
			var local_axis := (bone.basis.inverse() * axis).normalized()
			skeleton.set_bone_pose_rotation(id, skeleton.get_bone_pose_rotation(id) * Quaternion(local_axis, angle))


func aim_finger(id: int, direction: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(id)
	var rotation := pose.basis.get_rotation_quaternion()
	var turn := Quaternion(pose.basis.y.normalized(), direction.normalized())
	skeleton.set_bone_pose_rotation(id, skeleton.get_bone_pose_rotation(id) * rotation.inverse() * turn * rotation)


func wrap_can_fingers(beer: Node3D, wrist: Node3D, suffix: String, side: float) -> void:
	var hand := skeleton.find_bone("hand" + suffix)
	var hand_origin := skeleton.get_bone_global_pose(hand).origin
	var wrist_axes := skeleton.global_basis.inverse() * wrist.global_basis
	var center := hand_origin + wrist_axes * beer.position
	var cylinder_axis := (wrist_axes * beer.basis.y).normalized()
	var sweep := cylinder_axis * side
	# Aim each segment along the can's surface, with clearance for finger thickness.
	var radius := (wrist_axes * Vector3.RIGHT).length() * .041
	for finger in ["index", "middle", "ring", "pinky"]:
		for joint in 3:
			var id := skeleton.find_bone("%s_0%d%s" % [finger, joint + 1, suffix])
			var start := skeleton.get_bone_global_pose(id).origin
			var radial := (start - center).slide(cylinder_axis)
			var turn := .65 if joint == 0 else .78
			var target := center + cylinder_axis * (start - center).dot(cylinder_axis)
			target += radial.normalized().rotated(sweep, turn) * radius
			aim_finger(id, target - start)

	var thumb := skeleton.find_bone("thumb_01" + suffix)
	var thumb_tip := skeleton.find_bone("thumb_03" + suffix)
	var thumb_origin := skeleton.get_bone_global_pose(thumb).origin
	var tip := skeleton.get_bone_global_pose(thumb_tip).origin
	var thumb_contact := center + wrist_axes * Vector3(side * .012, .036, .024)
	var thumb_basis := skeleton.get_bone_global_pose(thumb).basis.get_rotation_quaternion()
	var opposition := Quaternion((tip - thumb_origin).normalized(), (thumb_contact - thumb_origin).normalized())
	skeleton.set_bone_pose_rotation(thumb, skeleton.get_bone_pose_rotation(thumb) * thumb_basis.inverse() * opposition * thumb_basis)


func attach_beer(prop: Node3D, hand: int, wrist: Node3D, at: Vector3) -> void:
	# The title can transfer the prop to Rich's other hand after build().
	if is_instance_valid(beer_socket) and beer_socket.bone_idx == hand:
		beer_socket.visible = prop.visible
		beer_socket.on_skeleton_update()
		return
	var artwork: Node3D = mounts[prop] if mounts.has(prop) else prop.get_child(0)
	if is_instance_valid(beer_socket):
		beer_socket.queue_free()
	beer_socket = BoneAttachment3D.new()
	beer_socket.bone_name = skeleton.get_bone_name(hand)
	skeleton.add_child(beer_socket)
	var hand_world := skeleton.global_transform * skeleton.get_bone_global_pose(hand)
	var grip_world := Transform3D(wrist.global_basis, at) * prop.transform
	artwork.reparent(beer_socket, false)
	# Restore the can artwork's center after reparenting.
	artwork.transform = hand_world.affine_inverse() * grip_world.translated_local(Vector3.DOWN * .058)
	beer_socket.visible = prop.visible
	beer_socket.on_skeleton_update()
	mounts[prop] = artwork


func sync_pose() -> void:
	if not is_instance_valid(skeleton):
		return
	skeleton.reset_bone_poses()
	for mesh in mouths:
		mesh.set_blend_shape_value(mesh.find_blend_shape_by_name("RichJaw"), clampf(source.jaw, 0, 1))
	seated = source.hips.position.y < -.1
	var pelvis := skeleton.find_bone("pelvis")
	var offset: Vector3 = source.torso.position - Vector3(0, .784, 0)
	skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_rest(pelvis).origin + inverse_axes * offset / .91)
	rotate_world("spine_01", source.torso.basis.orthonormalized())
	var head_basis: Basis = (source.global_basis.inverse() * source.head.global_basis).orthonormalized()
	rotate_world("head", head_basis)
	for i in 2:
		var suffix := "_r" if i == 0 else "_l"
		aim("upperarm" + suffix, "lowerarm" + suffix, source.upper_arms[i])
		aim("lowerarm" + suffix, "hand" + suffix, source.elbows[i])
		aim("hand" + suffix, "middle_01" + suffix, source.wrists[i])
		var side := -1.0 if i == 0 else 1.0
		curl_grip(source.wrists[i], suffix, -side)
		var leg: Node3D = source.legs[i]
		var thigh_rotation := leg.rotation.x
		var knee := 0.0
		if seated:
			thigh_rotation = -PI * .5
			knee = PI * .5
		else:
			# The old rigid leg translated forward; express that same travel at the hip.
			thigh_rotation += -(leg.position.z - side * .022) / .78
		rotate_world("thigh" + suffix, Basis.from_euler(Vector3(thigh_rotation, leg.rotation.y, leg.rotation.z)))
		rotate_world("calf" + suffix, Basis.from_euler(Vector3(thigh_rotation + knee, leg.rotation.y, leg.rotation.z)))
		rotate_world("foot" + suffix, Basis.from_euler(Vector3(0, leg.rotation.y, 0)))
	skeleton.force_update_all_bone_transforms()
	for i in 2:
		var wrist: Node3D = source.wrists[i]
		var suffix := "_r" if i == 0 else "_l"
		var hand := skeleton.find_bone("hand" + suffix)
		var at := skeleton.to_global(skeleton.get_bone_global_pose(hand).origin)
		for prop: Node3D in wrist.get_children():
			if prop.name == "BeerCan":
				attach_beer(prop, hand, wrist, at)
				continue
			if prop.name == "Palm":
				continue
			if not mounts.has(prop):
				var render := Node3D.new()
				render.name = "SkeletalMount"
				prop.add_child(render)
				for child in prop.get_children():
					if child != render:
						child.reparent(render, false)
				if prop is MeshInstance3D:
					var visual := MeshInstance3D.new()
					visual.mesh = prop.mesh
					visual.material_override = prop.material_override
					render.add_child(visual)
					prop.mesh = null
				mounts[prop] = render
			var actual_wrist := Transform3D(wrist.global_basis, at)
			mounts[prop].global_transform = actual_wrist * prop.transform
