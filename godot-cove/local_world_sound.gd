extends Node3D

const Landings = preload("res://game_campaign_data.gd")
const Road = preload("res://deep_river_roads.gd")
const DOOR = preload("res://deep_river/environment_audio/hardware_door.wav")
const SCAN = preload("res://deep_river/environment_audio/hardware_scan.wav")
const PAYMENT = preload("res://deep_river/environment_audio/hardware_payment.wav")
const VENT = preload("res://deep_river/environment_audio/hardware_vent.wav")
const BIRDS = preload("res://deep_river/environment_audio/forest_birds.wav")
const SURFACES := {
	"pavement": preload("res://deep_river/environment_audio/step_pavement.wav"),
	"ground": preload("res://deep_river/environment_audio/step_ground.wav"),
	"wood": preload("res://deep_river/environment_audio/step_wood.wav"),
	"gravel": preload("res://deep_river/environment_audio/step_gravel.wav"),
}

var game: Node3D
var streets: Array[AudioStreamPlayer3D] = []
var forest: AudioStreamPlayer3D
var step: AudioStreamPlayer3D
var step_distance := 0.0
var step_index := 0


static func emitter(parent: Node3D, at: Vector3, stream: AudioStream, reach: float,
		level: float, bus: StringName = &"Master", loop := false) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.bus = bus
	source.position = at
	source.max_distance = reach
	source.unit_size = minf(reach * .3, 10.0)
	source.volume_db = level
	if loop:
		stream = stream.duplicate()
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		elif stream is AudioStreamOggVorbis:
			stream.loop = true
	source.stream = stream
	parent.add_child(source)
	return source


func setup(world: Node3D) -> void:
	game = world
	var grove: Vector2 = Landings.SITES[1].plot + Vector2(-57, 47)
	var forest_at := Vector3(grove.x, game.river.ground_height(grove.x, grove.y) + 2.0, grove.y)
	forest = emitter(self, to_local(forest_at), BIRDS, 125.0, -55.0, &"Ambience", true)
	step = emitter(self, Vector3.ZERO, SURFACES.ground, 9.0, -11.0, &"Footsteps")
	var paving: Array = game.river.meta.downtown_paving
	var street: Array = game.river.meta.streets[Road.CHAMPLAIN]
	var neighbourhood := preload("res://deep_river/environment_audio/neighbourhood.ogg")
	for point: Vector2 in [Vector2((paving[0] + paving[2]) * .5, (paving[1] + paving[3]) * .5),
			Vector2(street[1][0], street[1][1])]:
		var at := Vector3(point.x, game.river.ground_height(point.x, point.y) + 2.6, point.y)
		streets.append(emitter(self, to_local(at), neighbourhood, 72.0, -60.0, &"Ambience", true))


func update_ambience(delta: float, minute: float) -> void:
	if forest == null:
		return
	var hour := fposmod(minute, 1440.0) / 60.0
	var daylight := smoothstep(4.5, 6.4, hour) * (1.0 - smoothstep(18.4, 21.0, hour))
	var listener: Vector3 = game.eye.global_position
	var exposure: float = (1.0 - .96 * game.weather_fx.shelter) * (1.0 - .76 * game.weather_fx.sample.y)
	fade_at(forest, listener, daylight * exposure, -14.0, delta)
	for street in streets:
		fade_at(street, listener, lerpf(.35, 1.0, daylight) * exposure, -22.0, delta)


func fade_at(source: AudioStreamPlayer3D, listener: Vector3, strength: float, level: float, delta: float) -> void:
	var distance := listener.distance_to(source.global_position)
	var gain := strength * (1.0 - smoothstep(source.max_distance * .65, source.max_distance, distance))
	source.volume_db = lerpf(source.volume_db, level + linear_to_db(maxf(gain, .001)), 1.0 - exp(-delta * 2.0))
	if gain > .012 and not source.playing:
		source.play()
	elif gain <= .012 and source.playing and source.volume_db < level - 37.0:
		source.stop()


func advance_step(distance: float, grounded: bool, crouching: bool) -> void:
	if not grounded or distance > 1.0:
		step_distance = 0.0
		return
	step_distance += distance
	var spacing := .66 if crouching else .83
	if step_distance < spacing:
		return
	step_distance -= spacing
	step_index += 1
	var feet: Vector3 = game.player.global_position
	step.global_position = feet + Vector3.UP * .10
	step.stream = SURFACES[surface_at(feet)]
	step.pitch_scale = [.94, 1.03, .98, 1.07][step_index % 4]
	step.volume_db = -17.0 if crouching else -11.0
	step.play()


func surface_at(feet: Vector3) -> String:
	if game.aboard():
		return "wood"
	var store: Node3D = game.river.hardware
	var local: Vector3 = store.to_local(feet)
	if absf(local.x) < 10.0 and local.z > store.DOOR_Z and local.z < 30.0 and absf(local.y) < .50:
		return "pavement"
	if store.YARD.has_point(Vector2(local.x, local.z)):
		return "gravel"
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .25, feet - Vector3.UP * .45, Road.ROAD_LAYER)
	if not game.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return "pavement"
	return "ground"
