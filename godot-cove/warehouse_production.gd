extends RefCounted

const DAY := 1440.0
const GROWTH := DAY * 3.0
const STAGES := ["Planted", "Seedling", "Young plant", "Mature plant", "Flowering", "Harvest ready"]
const GRADES := ["Standard", "Select", "Reserve"]
const PRICES := [13, 17, 22]
const SUPPLIES := {
	"seed": ["Seeds", 5], "soil": ["Potting soil", 3],
	"can": ["Watering can", 18], "feed": ["Fertilizer", 4],
}
# Stable identifiers follow the resident model slots, including in old saves.
const CUSTOMERS := [
	"rick", "tyler", "sarah", "linda", "dave", "mark", "emily", "daniel", "jessica", "robert",
	"amanda", "frank", "carol", "ben", "helen", "michael", "priya", "chris", "olivia", "george",
]


static func stage(progress: float) -> int:
	return clampi(floori(progress / GROWTH * 5.0), 0, STAGES.size() - 1)


static func plant(clock: float) -> Dictionary:
	return {"at": clock, "growth": 0.0, "water": 85.0, "feed": 55.0, "health": 90.0, "lit": false}


static func condition(saved: Dictionary, clock: float) -> Dictionary:
	var result := saved.duplicate()
	var elapsed := maxf(0.0, clock - float(saved.at))
	var water := float(saved.water)
	var feed := float(saved.feed)
	var light := bool(saved.lit)
	var watered := minf(elapsed, water * DAY / 34.0)
	var fed := minf(elapsed, feed * DAY / 24.0)
	var cared := minf(watered, fed)
	result.growth = minf(GROWTH, float(saved.growth) +
		(cared + (watered - cared) * .78 + (elapsed - watered) * .38) * (1.0 if light else .65))
	result.health = clampf(float(saved.health) + cared / DAY * (5.0 if light else -5.0) -
		(elapsed - cared) / DAY * 22.0, 15.0, 100.0)
	result.water = maxf(0.0, water - elapsed / DAY * 34.0)
	result.feed = maxf(0.0, feed - elapsed / DAY * 24.0)
	result.at = clock
	return result


static func lit(items: Dictionary, pot: Dictionary) -> bool:
	var tile := Vector2(float(pot.x), float(pot.z))
	for item: Dictionary in items.values():
		if item.type == "light" and tile.distance_squared_to(Vector2(float(item.x), float(item.z))) <= 5.0:
			return true
	return false


static func settle_plants(items: Dictionary, clock: float) -> void:
	for item: Dictionary in items.values():
		if item.has("plant"):
			item.plant = condition(item.plant, clock)
			item.plant.lit = lit(items, item)


static func customer(market: Dictionary, id: String) -> Dictionary:
	return market.get("customers", {}).get(id, {})


static func eligible(index: int) -> bool:
	return index >= 0 and index < CUSTOMERS.size() and index % 4 != 3


static func offer(index: int, grade: int, now: float, profile: Dictionary, bonus: float) -> Dictionary:
	var day := floori(now / DAY)
	var count := int(profile.get("bought", 0)) if day == int(profile.get("day", -1)) else 0
	var preferred := index % GRADES.size()
	var satisfaction := int(profile.get("satisfaction", 50))
	var price: int = PRICES[grade] + (2 if grade == preferred else 0) + floori(satisfaction / 34.0) + int(bonus)
	var spent := int(profile.get("spent", 0)) if day == int(profile.get("day", -1)) else 0
	return {"day": day, "count": count, "spent": spent, "price": price,
		"limit": maxi(0, 2 + index % 3 - count), "budget": maxi(0, 44 + index % 6 * 9 - spent)}


static func unit_key(prefix: String, grade: int) -> String:
	return "%s_%d" % [prefix, grade]


static func adjust(inventory: Dictionary, key: String, delta: int) -> void:
	inventory[key] = int(inventory.get(key, 0)) + delta
