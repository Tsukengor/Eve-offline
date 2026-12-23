extends RefCounted

var visits: Dictionary[String, Dictionary] = {}


func forecast(star: Dictionary, sector: int, day: int, seed: String, shipments: Array, sponsored := false) -> Dictionary:
	var cargo := {}
	var leg := -1
	for shipment: Dictionary in shipments:
		var route: PackedInt32Array = shipment.route
		var current := clampi(day - int(shipment.departure), 0, route.size() - 1)
		if route[current] != sector:
			continue
		var candidate := "%s@%d" % [shipment.id, sector]
		if visits.has(candidate) and visits[candidate].fate != "en_route":
			continue
		cargo = shipment
		leg = current
		if shipment.get("local_approach", false):
			break
	var key := "%d:%d" % [sector, day] if cargo.is_empty() else "%s@%d" % [cargo.id, sector]
	if visits.has(key):
		var remembered := visits[key].duplicate(true)
		if sponsored and remembered.fate == "en_route" and not remembered.get("attacked", false):
			remembered.ambush = true
		return remembered
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, sector, day, "traffic"])
	var station: String = star.station
	# Independent shuttles supplement scheduled convoys at busy ports.
	if not sponsored and cargo.is_empty() and (station.is_empty() or (sector != 0 and rng.randf() >= 0.43)):
		return {}
	return {"key": key, "good": cargo.get("good", rng.randi_range(0, 2)),
		"stock": cargo.get("quantity", rng.randi_range(4, 10)), "shipment": cargo.duplicate(),
		"leg": leg, "ambush": sponsored or (sector != 0 and rng.randf() < (0.50 if station.is_empty() else 0.30)),
		"fate": "en_route", "paid": false}


func record(state: Dictionary) -> void:
	if not state.is_empty():
		visits[state.key] = state.duplicate(true)


func checkpoint() -> Dictionary:
	return visits


func restore(saved: Dictionary) -> void:
	visits.assign(saved)
