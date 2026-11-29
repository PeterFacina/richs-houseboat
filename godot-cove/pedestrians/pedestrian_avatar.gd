extends Node3D
## Presentation of the host's route motion on an MPFB skeletal mesh.

const MOTION = preload("res://pedestrians/locomotion.tres")
const MODELS: Array[String] = [
	"res://pedestrians/NPC_01_Rick.glb", "res://pedestrians/NPC_02_Tyler.glb",
	"res://pedestrians/NPC_03_Sarah.glb", "res://pedestrians/NPC_04_Linda.glb",
	"res://pedestrians/NPC_05_Dave.glb",
	"res://pedestrians/NPC_06_Mark.glb", "res://pedestrians/NPC_07_Emily.glb",
	"res://pedestrians/NPC_08_Daniel.glb", "res://pedestrians/NPC_09_Jessica.glb",
	"res://pedestrians/NPC_10_Robert.glb", "res://pedestrians/NPC_11_Amanda.glb",
	"res://pedestrians/NPC_12_Frank.glb", "res://pedestrians/NPC_13_Carol.glb",
	"res://pedestrians/NPC_14_Ben.glb", "res://pedestrians/NPC_15_Helen.glb",
	"res://pedestrians/NPC_16_Michael.glb", "res://pedestrians/NPC_17_Priya.glb",
	"res://pedestrians/NPC_18_Chris.glb", "res://pedestrians/NPC_19_Olivia.glb",
	"res://pedestrians/NPC_20_George.glb",
]
const AIM_CHILD := {
	"clavicle": "upperarm", "upperarm": "lowerarm", "lowerarm": "hand",
	"hand": "middle_01", "thigh": "calf", "calf": "foot", "foot": "ball",
}
const STRIDE_SCALE := [1.05, 1.18, 1.0, .87, 1.06, 1.04, .96, 1.09, .98, 1.04,
	.93, .95, .90, 1.13, .86, 1.06, .97, 1.12, 1.03, .94]
const FOOTWEAR := ["ankle_boots", "shoes02", "ballet_flats", "mj_cloth_shoes", "male_boots",
	"shoes01", "toigo_flats", "shoes01", "shoes02", "shoes03", "ballet_flats", "ankle_boots",
	"toigo_flats", "shoes02", "mj_cloth_shoes", "shoes02", "toigo_flats", "shoes02", "shoes02", "shoes03"]
const FORMAL_GAIT := [3, 4, 5, 7, 9, 10, 11, 12, 14, 19]

var model: Node3D
var skeleton: Skeleton3D
var established := false
var stride := 0.0
var idle_phase := 0.0
var gait_weight := 0.0
var pose_clock := 0.0
var index := 0
var bone_ids := PackedInt32Array()
var alignments: Array[Quaternion] = []
var bone_rotations: Array[Quaternion] = []
var parent_tracks := PackedInt32Array()
var sole_bones := PackedInt32Array()
var sole_points := PackedVector3Array()
var skeleton_axes: Quaternion
var skeleton_to_model: Transform3D
var pelvis_position: Vector3
var pelvis_from_model: Vector3
var pelvis_height := 0.0
var walk: PackedFloat32Array
var cycle_distance := 1.3


func setup(character: int) -> void:
	index = character
	var scene := load(MODELS[index]) as PackedScene
	model = scene.instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton_to_model = global_transform.affine_inverse() * skeleton.global_transform
	skeleton_axes = skeleton_to_model.basis.get_rotation_quaternion()
	walk = MOTION.formal_frames if index in FORMAL_GAIT else MOTION.walk_frames
	var source_stride: float = MOTION.formal_stride if index in FORMAL_GAIT else MOTION.walk_stride
	pelvis_height = skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin.length()
	cycle_distance = source_stride * pelvis_height * skeleton_to_model.basis.get_scale().y / .917 * STRIDE_SCALE[index]
	idle_phase = fposmod(.19 * index, 1.0)
	stride = .5 * (index % 2)

	for i in MOTION.bones.size():
		var bone: String = MOTION.bones[i]
		var id := skeleton.find_bone(bone)
		assert(id >= 0, "Missing MPFB bone " + bone)
		parent_tracks.append(bone_ids.find(skeleton.get_bone_parent(id)))
		bone_ids.append(id)
		var rest := skeleton.get_bone_global_rest(id)
		var direction := read_vector(MOTION.rest_directions, i * 3)
		var correction := Quaternion.IDENTITY
		if direction.length_squared() > .5:
			var side := bone.right(2)
			var child := skeleton.find_bone(AIM_CHILD[bone.left(-2)] + side)
			var target := skeleton.get_bone_global_rest(child).origin - rest.origin
			correction = Quaternion((skeleton_axes * target).normalized(), direction.normalized())
		alignments.append(correction * skeleton_axes * rest.basis.get_rotation_quaternion())
		bone_rotations.append(Quaternion.IDENTITY)
	pelvis_position = skeleton.get_bone_rest(bone_ids[0]).origin
	var root_rest := skeleton.get_bone_global_rest(skeleton.get_bone_parent(bone_ids[0]))
	pelvis_from_model = (skeleton_to_model.basis * root_rest.basis).inverse() * Vector3.UP
	setup_sole_points()
	apply_pose()


func present(feet: Vector3, movement: Vector3, yaw: float, delta: float, pose_interval := 0.0) -> void:
	var heading := wrapf(yaw + PI, -PI, PI)
	var snap := not established or global_position.distance_squared_to(feet) > 12.0
	global_position = feet if snap else global_position.lerp(feet, 1.0 - exp(-delta * 22.0))
	var turn := angle_difference(rotation.y, heading)
	rotation.y = heading if snap else rotate_toward(rotation.y, heading, delta * 5.4)
	var speed := Vector2(movement.x, movement.z).length()
	# A short stepping pivot connects turns in both directions to the same gait.
	var pivot := 0.0 if snap else smoothstep(.26, 1.45, absf(turn))
	var moving := speed > .10
	var amount := maxf(smoothstep(.04, .48, speed), pivot * .63)
	gait_weight = amount if snap else move_toward(gait_weight, amount, delta / (.24 if amount > gait_weight else .30))
	if moving or pivot > .01:
		stride = fposmod(stride + delta * maxf(speed, pivot * .72) / cycle_distance, 1.0)
	elif gait_weight == 0.0:
		stride = .5 * (index % 2)
	var idle_rate := 1.0 if index < 5 else .88 + .035 * (index % 7)
	idle_phase = fposmod(idle_phase + delta * idle_rate / MOTION.idle_duration, 1.0)
	pose_clock += delta
	if snap or pose_clock >= pose_interval:
		pose_clock = 0.0
		apply_pose()
	established = true


func apply_pose() -> void:
	var frame_size: int = 3 + MOTION.bones.size() * 4
	var idle_count: int = MOTION.idle_frames.size() / frame_size
	var walk_count := walk.size() / frame_size
	var idle_at := idle_phase * idle_count
	var walk_at := stride * walk_count
	var idle_a := int(idle_at) * frame_size
	var idle_b := (int(idle_at) + 1) % idle_count * frame_size
	var walk_a := int(walk_at) * frame_size
	var walk_b := (int(walk_at) + 1) % walk_count * frame_size
	var idle_t := fposmod(idle_at, 1.0)
	var walk_t := fposmod(walk_at, 1.0)
	var hip := read_vector(MOTION.idle_frames, idle_a).lerp(read_vector(MOTION.idle_frames, idle_b), idle_t)
	var step := read_vector(walk, walk_a).lerp(read_vector(walk, walk_b), walk_t)
	var root_rotation := skeleton.get_bone_rest(skeleton.get_bone_parent(bone_ids[0])).basis
	var offset := root_rotation.inverse() * (skeleton_axes.inverse() * hip.lerp(step, gait_weight))
	skeleton.set_bone_pose_position(bone_ids[0], pelvis_position + offset * pelvis_height)

	for i in bone_ids.size():
		var start := 3 + i * 4
		var a := read_rotation(MOTION.idle_frames, idle_a + start).slerp(
			read_rotation(MOTION.idle_frames, idle_b + start), idle_t)
		var b := read_rotation(walk, walk_a + start).slerp(read_rotation(walk, walk_b + start), walk_t)
		var global_rotation := skeleton_axes.inverse() * (a.slerp(b, gait_weight) * alignments[i])
		var parent := skeleton.get_bone_parent(bone_ids[i])
		var parent_index := parent_tracks[i]
		var parent_rotation := bone_rotations[parent_index] if parent_index >= 0 else (
			skeleton.get_bone_global_rest(parent).basis.get_rotation_quaternion())
		bone_rotations[i] = global_rotation
		skeleton.set_bone_pose_rotation(bone_ids[i], (parent_rotation.inverse() * global_rotation).normalized())

	# Different shoe soles and leg proportions change the height of the support
	# foot after retargeting. Constrain the lowest heel/toe to the route surface.
	var floor_offset := INF
	for i in sole_bones.size():
		var point := skeleton.get_bone_global_pose(sole_bones[i]) * sole_points[i]
		floor_offset = minf(floor_offset, (skeleton_to_model * point).y)
	if is_finite(floor_offset):
		var correction := pelvis_from_model * clampf(-floor_offset, -.10, .12)
		skeleton.set_bone_pose_position(bone_ids[0], pelvis_position + offset * pelvis_height + correction)


func setup_sole_points() -> void:
	for shoe: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not str(shoe.name).contains(FOOTWEAR[index]):
			continue
		var local := skeleton.global_transform.affine_inverse() * shoe.global_transform
		for side: String in ["_l", "_r"]:
			var heel := skeleton.find_bone("foot" + side)
			var toe := skeleton.find_bone("ball" + side)
			var toe_origin := (skeleton_to_model * skeleton.get_bone_global_rest(toe)).origin
			var min_y := Vector2(INF, INF)
			var points := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
			for surface in shoe.mesh.get_surface_count():
				var vertices: PackedVector3Array = shoe.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				for vertex in vertices:
					var point := local * vertex
					var in_model := skeleton_to_model * point
					if signf(in_model.x) != signf(toe_origin.x):
						continue
					var sole := int(in_model.z >= toe_origin.z - .025)
					if in_model.y < min_y[sole]:
						min_y[sole] = in_model.y
						points[sole] = point
			for sole in 2:
				if is_finite(min_y[sole]):
					var id := heel if sole == 0 else toe
					sole_bones.append(id)
					sole_points.append(skeleton.get_bone_global_rest(id).affine_inverse() * points[sole])
		return


static func read_vector(data: PackedFloat32Array, start: int) -> Vector3:
	return Vector3(data[start], data[start + 1], data[start + 2])


static func read_rotation(data: PackedFloat32Array, start: int) -> Quaternion:
	return Quaternion(data[start], data[start + 1], data[start + 2], data[start + 3]).normalized()
