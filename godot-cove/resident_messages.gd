extends RefCounted

const ACTION := "resident_phone"
const People = preload("res://warehouse_production.gd")
const Dialogue = preload("res://resident_customer_dialogue.json").data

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
		owner.resident_phone = {"contacts": {}, "next": clock() + cooldown("first"), "serial": 0}
	var phone: Dictionary = owner.resident_phone
	var id: String = People.CUSTOMERS[index]
	if phone.contacts.has(id):
		return
	phone.contacts[id] = {"index": index, "thread": [], "read": 0}
	game.campaign.changed()


func append(phone: Dictionary, contact: Dictionary, text: String, outgoing := false, offer := {}, template := "") -> Dictionary:
	phone.serial = int(phone.serial) + 1
	var entry := {"id": phone.serial, "minute": clock(), "text": text, "outgoing": outgoing}
	if not offer.is_empty():
		entry.offer = offer
	if not template.is_empty():
		entry.template = template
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
	peers.shuffle()
	for peer: int in peers:
		if send_message(peer):
			game.campaign.changed()
			break


func cooldown(category: String) -> float:
	var bounds: Array = Dialogue.timing[category]
	return randf_range(float(bounds[0]), float(bounds[1]))


func has_pending_request(now: float) -> bool:
	for player: Dictionary in game.campaign.ledger.state.progression.values():
		var contacts: Dictionary = player.get("resident_phone", {}).get("contacts", {})
		for contact: Dictionary in contacts.values():
			for entry: Dictionary in contact.thread:
				var offer: Dictionary = entry.get("offer", {})
				if offer.get("status") == "offered" and float(offer.deadline) > now:
					return true
	return false


func customer_line(phone: Dictionary, contact: Dictionary, state: String, details: Dictionary) -> void:
	var id: String = People.CUSTOMERS[int(contact.index)]
	var personality: String = Dialogue.personalities.get(id, "friendly")
	var lines: Array = Dialogue.styles[personality][state]
	var options := range(lines.size())
	var excluded := 0
	for offset in range(contact.thread.size() - 1, -1, -1):
		var recent: String = contact.thread[offset].get("template", "")
		if recent.begins_with(state + ":"):
			var previous := int(recent.get_slice(":", 1))
			if previous in options:
				options.erase(previous)
				excluded += 1
		if excluded >= mini(3, lines.size() - 1):
			break
	var selection: int = options.pick_random()
	var text: String = lines[selection]
	text = text.replace("{place}", str(details.place)).replace("{quantity}", str(int(details.quantity)))
	text = text.replace("{grade}", "%s cannabis" % People.GRADES[int(details.grade)])
	append(phone, contact, text, false, details if state == "request" else {}, "%s:%d" % [state, selection])


func send_message(peer: int) -> bool:
	var phone := phone_for(peer)
	var now := clock()
	var ledger = game.campaign.ledger
	if phone.is_empty() or now < float(phone.next) or now < float(ledger.state.resident_message_next) \
			or not active().is_empty() or legacy_active():
		return false
	var customers: Dictionary = game.warehouse_market.market().customers
	var available: Array = phone.contacts.values()
	available.shuffle()
	for contact: Dictionary in available:
		var index := int(contact.index)
		if not People.eligible(index) or now < float(contact.get("next", 0.0)):
			continue
		var relationship: Dictionary = customers.get(People.CUSTOMERS[index], {})
		if int(relationship.get("sales", 0)) == 0:
			continue
		if has_pending_request(now):
			return false
		var offer := location(index)
		if offer.is_empty():
			continue
		offer.grade = index % People.GRADES.size()
		offer.quantity = randi_range(1, 2)
		offer.deadline = now + float(Dialogue.timing.window)
		offer.status = "offered"
		customer_line(phone, contact, "request", offer)
		phone.next = now + cooldown("phone")
		ledger.state.resident_message_next = phone.next
		contact.next = now + cooldown("resident")
		return true
	phone.next = now + cooldown("retry")
	return false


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
	elif verb in ["accept", "decline"] and offer.status == "offered" and float(offer.deadline) > clock():
		if verb == "decline":
			offer.status = "declined"
			append(phone, contact, Dialogue.player.declined, true)
			customer_line(phone, contact, "declined", offer)
		else:
			if not active().is_empty() or legacy_active() or not People.eligible(int(contact.index)):
				return
			var stop := location(int(contact.index), offer.place)
			if stop.is_empty():
				return
			offer.status = "accepted"
			var state := offer.duplicate()
			state.point = stop.point
			state.deadline = clock() + float(Dialogue.timing.window)
			state.owner = game.campaign.profile_key(peer)
			state.id = message.id
			state.index = contact.index
			game.campaign.ledger.state.resident_meetup = state
			apply_route(state)
			append(phone, contact, Dialogue.player.accepted, true)
			customer_line(phone, contact, "accepted", offer)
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
		if status == "cancelled":
			append(phone, contact, Dialogue.player.cancelled, true)
		else:
			customer_line(phone, contact, status, state)
	game.town_residents.clear_meetup(index)
	game.campaign.ledger.state.resident_meetup = {}


func sale_allowed(peer: int, index: int, grade: int, quantity: int) -> bool:
	var state := active()
	if state.is_empty() or int(state.index) != index:
		return true
	return clock() < float(state.deadline) and state.owner == game.campaign.profile_key(peer) \
		and int(state.grade) == grade and int(state.quantity) == quantity \
		and game.town_residents.residents[index].meetup_waiting
