extends RefCounted

const ACTION := "resident_phone"
const People = preload("res://warehouse_production.gd")
const Residents = preload("res://town_residents.gd")
const SOCIAL := [
	["The wind finally dropped by the water.", "Have you checked the marina this morning?"],
	["Found a quieter walk off Champlain.", "Taking the long way through town today."],
	["The light by the river looks good today.", "I might bring my camera out later."],
	["Nice running into you earlier.", "Town feels a bit quieter today."],
	["I stopped for a coffee on my way through.", "The sidewalks are clear this morning."],
	["Almost talked myself into another long walk.", "Saw a familiar face by Town Hall."],
	["How's your day going?", "Hope you got a chance to get outside."],
	["I know a good spot to watch the boats.", "Taking a break down by the river."],
	["Let me know if you find a good view.", "I saw a loon from the promenade."],
	["It's a good day to leave the truck parked.", "Out walking again. See you around."],
	["Picked up a snack downtown.", "The weather held long enough for a walk."],
	["Pretty quiet near Pier Road today.", "You can hear the boats before you see them."],
	["I like the view from the gazebo.", "Have you been down to the park lately?"],
	["Heading back toward the marina.", "Water looks flat from the road."],
	["See you around Hillcrest sometime.", "The breeze picked up on my walk."],
	["Found some shade off Ridge Road.", "It's nicer out here than I expected."],
	["I took the route past Glendale for a change.", "Always good to get a few steps in."],
	["I think we passed on Beach Avenue earlier.", "Popped downtown for an errand."],
	["Might walk the promenade again later.", "Any good plans for the afternoon?"],
	["Managed a longer walk today.", "Heading home before the weather turns."],
]

var game: Node
var last_slot := -1


func setup(world: Node) -> void:
	game = world


func clock() -> float:
	return float(game.campaign.ledger.state.work_minutes)


func profile(peer: int) -> Dictionary:
	return game.campaign.progression_for(peer)


func phone_for(peer: int) -> Dictionary:
	return profile(peer).get("resident_phone", {})


func active() -> Dictionary:
	return game.campaign.ledger.state.get("resident_meetup", {})


func point(meetup: Dictionary) -> Vector3:
	var value: Array = meetup.point
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func own_meetup() -> Dictionary:
	var state := active()
	if game.campaign.crew.is_guest():
		return state if state.get("mine", false) else {}
	return state if state.get("owner", "") == game.campaign.profile_key(game.campaign.crew.my_id()) else {}


func discover(peer: int, index: int) -> void:
	if game.campaign.crew.is_guest() or game.campaign.profile_key(peer).is_empty():
		return
	var owner := profile(peer)
	if not owner.has("resident_phone"):
		owner.resident_phone = {"contacts": {}, "next": clock() + randf_range(20.0, 60.0), "serial": 0}
	var phone: Dictionary = owner.resident_phone
	var id: String = People.CUSTOMERS[index]
	if phone.contacts.has(id):
		return
	phone.contacts[id] = {"index": index, "thread": [], "read": 0}
	game.campaign.changed()


func append(phone: Dictionary, contact: Dictionary, text: String, outgoing := false, offer := {}) -> Dictionary:
	phone.serial = int(phone.serial) + 1
	var entry := {"id": phone.serial, "minute": clock(), "text": text, "outgoing": outgoing}
	if not offer.is_empty():
		entry.offer = offer
	contact.thread.append(entry)
	if contact.thread.size() > 32:
		contact.thread.pop_front()
	return entry


func location(index: int, label := "") -> Dictionary:
	var towns = game.town_residents
	var resident = towns.residents[index]
	if resident.node < 0:
		return {}
	var best := {}
	var distance := INF
	for node: int in towns.named_stops:
		var name: String = towns.named_stops[node]
		if not label.is_empty() and name != label:
			continue
		if towns.routes.components[node] != towns.routes.components[resident.node]:
			continue
		var point: Vector3 = towns.routes.points[node]
		var gap: float = point.distance_to(resident.feet)
		if (label.is_empty() and (gap < 12.0 or gap > 350.0)) or gap >= distance:
			continue
		var path: PackedInt64Array = towns.routes.graph.get_id_path(resident.node, node)
		if path.is_empty():
			continue
		distance = gap
		best = {"place": name, "point": [point.x, point.y, point.z]}
	return best


func tick() -> void:
	if game.campaign.crew.is_guest():
		return
	var now := clock()
	var slot := floori(now / 5.0)
	if slot == last_slot:
		return
	last_slot = slot
	var state := active()
	if not state.is_empty():
		if now >= float(state.deadline):
			finish("expired")
			game.campaign.changed()
		else:
			apply_route(state)
	var hours := fposmod(now, People.DAY) / 60.0
	if hours < 8.0 or hours >= 21.0:
		return
	var crew = game.campaign.crew
	var peers: Array = crew.people.keys() if crew.on_server() else [crew.my_id()]
	var changed := false
	for peer: int in peers:
		var phone := phone_for(peer)
		if not phone.is_empty() and now >= float(phone.next):
			changed = send_message(peer) or changed
	if changed:
		game.campaign.changed()


func send_message(peer: int) -> bool:
	var phone := phone_for(peer)
	if phone.is_empty() or phone.contacts.is_empty():
		return false
	var available: Array = phone.contacts.values().filter(
		func(contact: Dictionary) -> bool: return clock() >= float(contact.get("next", 0.0)))
	if available.is_empty():
		return false
	var market: Dictionary = game.warehouse_market.market()
	var eligible: Array = available.filter(func(contact: Dictionary) -> bool:
		return int(market.customers.get(People.CUSTOMERS[int(contact.index)], {}).get("sales", 0)) > 0)
	var contact: Dictionary = eligible.pick_random() if not eligible.is_empty() and randf() < .67 else available.pick_random()
	var index := int(contact.index)
	var relationship: Dictionary = market.customers.get(People.CUSTOMERS[index], {})
	var offer := {}
	if People.eligible(index) and int(relationship.get("sales", 0)) > 0 and active().is_empty() \
			and randf() < .55 and not legacy_active():
		var place := location(index)
		if not place.is_empty():
			offer = place
			offer.grade = index % People.GRADES.size()
			offer.quantity = randi_range(1, 2)
			offer.deadline = clock() + People.DAY
			offer.status = "offered"
	var lines: Array = SOCIAL[index].duplicate()
	if int(relationship.get("sales", 0)) > 0:
		lines.append("Thanks for meeting up last time." if int(relationship.get("satisfaction", 50)) >= 50
			else "If we trade again, I'd like to try a different grade.")
	var message: String = lines.pick_random()
	if not contact.thread.is_empty() and contact.thread.back().text == message:
		lines.erase(message)
		message = lines.pick_random()
	if not offer.is_empty():
		message = "Can you meet me at %s? I'm looking for %d %s." % [
			offer.place, offer.quantity, People.GRADES[int(offer.grade)]]
	append(phone, contact, message, false, offer)
	phone.next = clock() + randf_range(90.0, 210.0)
	contact.next = clock() + randf_range(360.0, 720.0)
	return true


func legacy_active() -> bool:
	for customer: Dictionary in game.warehouse_market.market().customers.values():
		var order: Dictionary = customer.get("order", {})
		if order.get("accepted", false) and float(order.get("deadline", 0)) >= clock():
			return true
	return false


func perform(peer: int, value: Variant) -> void:
	if game.campaign.crew.is_guest() or not value is Array or value.size() != 3 \
			or not value[0] is String or not value[1] is String or not value[2] is int:
		return
	var phone := phone_for(peer)
	var contact: Dictionary = phone.get("contacts", {}).get(value[1], {})
	if contact.is_empty():
		return
	var message: Dictionary
	for entry: Dictionary in contact.thread:
		if int(entry.id) == value[2]:
			message = entry
			break
	if message.is_empty():
		return
	var verb: String = value[0]
	if verb == "read":
		if int(contact.read) >= int(message.id):
			return
		contact.read = message.id
		game.campaign.changed()
		return
	var offer: Dictionary = message.get("offer", {})
	if offer.is_empty():
		return
	if verb == "cancel":
		var state := active()
		if state.get("owner", "") != game.campaign.profile_key(peer) or int(state.get("id", -1)) != value[2]:
			return
		finish("cancelled")
	elif verb in ["accept", "decline"] and offer.status == "offered" and float(offer.deadline) >= clock():
		if verb == "decline":
			offer.status = "declined"
			append(phone, contact, "I can't make it this time.", true)
		else:
			if not active().is_empty() or legacy_active() or not People.eligible(int(contact.index)):
				return
			var stop := location(int(contact.index), offer.place)
			if stop.is_empty():
				return
			offer.status = "accepted"
			var state := offer.duplicate()
			state.point = stop.point
			state.deadline = clock() + People.DAY
			state.owner = game.campaign.profile_key(peer)
			state.id = message.id
			state.index = contact.index
			game.campaign.ledger.state.resident_meetup = state
			apply_route(state)
			append(phone, contact, "I'll meet you there.", true)
	else:
		return
	game.campaign.changed()


func apply_route(state: Dictionary) -> void:
	game.town_residents.assign_meetup(int(state.index), state.place)


func finish(status: String) -> void:
	var state := active()
	var owner: Dictionary = game.campaign.ledger.state.progression.get(state.owner, {})
	var phone: Dictionary = owner.get("resident_phone", {})
	var index := int(state.index)
	var contact: Dictionary = phone.get("contacts", {}).get(People.CUSTOMERS[index], {})
	for entry: Dictionary in contact.get("thread", []):
		if int(entry.id) == int(state.id):
			entry.offer.status = status
			break
	if not contact.is_empty():
		var line := "Thanks for meeting me." if status == "completed" else (
			"I have to cancel our meetup." if status == "cancelled" else "I had to head off. Maybe another time.")
		append(phone, contact, line, status == "cancelled")
	game.town_residents.clear_meetup(index)
	game.campaign.ledger.state.resident_meetup = {}


func sale_allowed(peer: int, index: int, grade: int, quantity: int) -> bool:
	var state := active()
	if state.is_empty() or int(state.index) != index:
		return true
	return clock() < float(state.deadline) and state.owner == game.campaign.profile_key(peer) \
		and int(state.grade) == grade and int(state.quantity) == quantity \
		and game.town_residents.residents[index].meetup_waiting
