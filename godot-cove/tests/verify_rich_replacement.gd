extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("RICH CHECK ", label, ": ", ok)
	if not ok:
		failures += 1

func run() -> void:
	var rich = load("res://rich_model.gd").new()
	root.add_child(rich)
	rich.build()
	var visual = rich.replacement
	var skeleton: Skeleton3D = visual.skeleton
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
