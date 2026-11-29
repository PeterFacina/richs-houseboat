class_name RegionalTravelState
extends RefCounted

## Process-local handoff state. It survives a scene replacement, while each game
## process constructs only the region occupied by its local player.

const DEFAULT_REGION := "deep_river"
const MANIFESTS := {
	"deep_river": "res://deep_river/regions/deep_river.json",
	"swisha": "res://deep_river/regions/swisha.json",
	"chalk_river_labs": "res://deep_river/regions/chalk_river_labs.json",
}

static var active_region := DEFAULT_REGION
static var pending_arrival: Dictionary = {}
static var session: Dictionary = {}
static var campaign_state: Dictionary = {}


static func select(region_id: String) -> void:
	active_region = region_id if MANIFESTS.has(region_id) else DEFAULT_REGION


static func saved_region(profile: String) -> String:
	var config := ConfigFile.new()
	if profile.is_empty() or config.load("user://river_region_%s.cfg" % profile) != OK:
		return DEFAULT_REGION
	return str(config.get_value("travel", "region", DEFAULT_REGION))


static func save_region(profile: String, region_id: String) -> void:
	if profile.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("travel", "region", region_id if MANIFESTS.has(region_id) else DEFAULT_REGION)
	config.save("user://river_region_%s.cfg" % profile)


static func manifest_path() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--region="):
			select(argument.trim_prefix("--region="))
	return str(MANIFESTS.get(active_region, MANIFESTS[DEFAULT_REGION]))


static func begin(bundle: Dictionary) -> void:
	pending_arrival = bundle.duplicate(true)
	select(str(bundle.get("destination_region", DEFAULT_REGION)))


static func consume_arrival() -> Dictionary:
	var result := pending_arrival
	pending_arrival = {}
	return result


static func has_arrival() -> bool:
	return not pending_arrival.is_empty()


static func capture_session(crew: Node) -> void:
	session = {
		"mode": crew.mode,
		"started": crew.started,
		"people": crew.people.duplicate(true),
		"poses": crew.poses.duplicate(true),
		"local_name": crew.local_name,
		"local_profile": crew.local_profile,
		"progression_secret": crew.progression_secret,
		"progression_keys": crew.progression_keys.duplicate(true),
		"last_address": crew.last_address,
		"status": crew.status,
	}


static func restore_session(crew: Node) -> bool:
	if session.is_empty() or crew.multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	for key: String in session:
		crew.set(key, session[key])
	session = {}
	return true


static func capture_campaign(state: Dictionary) -> void:
	campaign_state = state.duplicate(true)


static func restore_campaign(ledger: RefCounted) -> bool:
	if campaign_state.is_empty():
		return false
	ledger.state = campaign_state
	campaign_state = {}
	return true
