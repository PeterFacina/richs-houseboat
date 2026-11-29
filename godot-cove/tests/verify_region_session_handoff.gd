extends SceneTree

const Crew = preload("res://multiplayer_session.gd")
const RegionalTravel = preload("res://regional_travel_state.gd")


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var original := Crew.new()
	root.add_child(original)
	original.host("Region host")
	original.start_session()
	var peer: MultiplayerPeer = original.multiplayer.multiplayer_peer
	RegionalTravel.capture_session(original)
	root.remove_child(original)
	original.free()
	var restored := Crew.new()
	root.add_child(restored)
	var recovered := RegionalTravel.restore_session(restored)
	var failures: Array[String] = []
	check(recovered, "session snapshot restored", failures)
	check(restored.mode == "host" and restored.started, "host authority and started state preserved", failures)
	check(restored.multiplayer.multiplayer_peer == peer and restored.multiplayer.multiplayer_peer.get_connection_status() ==
		MultiplayerPeer.CONNECTION_CONNECTED, "ENet peer remains attached", failures)
	restored.stop()
	if failures.is_empty():
		print("REGION_SESSION_HANDOFF PASS host_authority=preserved enet_peer=preserved")
		quit(0)
	else:
		for failure in failures:
			push_error("REGION_SESSION_HANDOFF FAIL: " + failure)
		quit(1)


func check(condition: bool, label: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(label)
