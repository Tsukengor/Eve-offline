extends RefCounted

const TRANSFER_DAYS := 20
const WAR_RELATION := -45
const STATION_OUTPUT := [24.0, 40.0, 72.0]
const CAPITAL_OUTPUT := 136.0
const NEWS_LIMIT := 40
const INNOVATION_POWER := 1.24

# name, relationship interval, relationship change, local influence (actor, neighbor), duration
const EVENTS := [
	["Совместный патруль", 45, 100, 8, 12.0, 12.0, 8],
	["Обмен технологиями", 35, 100, 10, 18.0, 18.0, 10],
	["Торговый договор", 10, 65, 12, 14.0, 14.0, 12],
	["Гуманитарный конвой", -40, 35, 14, 18.0, 0.0, 8],
	["Спор о тарифах", -24, 34, -12, 0.0, -9.0, 8],
	["Взаимная высылка дипломатов", -65, 9, -15, -8.0, -8.0, 10],
	["Военные учения на границе", -100, 9, -13, 28.0, 0.0, 9],
	["Спонсирование пиратов", -100, -25, -18, 0.0, -24.0, 10],
	["Переброска резервов", -100, -45, -8, 16.0, 0.0, 9],
	["Переговоры о перемирии", -100, -35, 35, 0.0, 0.0, 0],
]
const PIRATE_EVENT := 7
const RESERVE_EVENT := 8

var relations: Dictionary[Vector2i, int] = {}
var pressure: Dictionary[int, Dictionary] = {}
var modifiers: Array[Dictionary] = []
var campaigns: Dictionary[int, Dictionary] = {}
var mobilization: Dictionary[int, int] = {}
var losses: Dictionary[int, Dictionary] = {}
var news: Array[String] = []
var innovations: Dictionary[int, int] = {}
var influence: Array[PackedFloat32Array] = []
var _local_autonomy := PackedFloat32Array()
var _falloff: Dictionary[int, PackedFloat32Array] = {}


func initialize(world, saved := {}) -> void:
	relations.assign(saved.get("relations", {}))
	pressure.assign(saved.get("pressure", {}))
	modifiers.assign(saved.get("modifiers", []))
	campaigns.assign(saved.get("campaigns", {}))
	mobilization.assign(saved.get("mobilization", {}))
	losses.assign(saved.get("losses", {}))
	news.assign(saved.get("news", []))
	innovations.assign(saved.get("innovations", {}))
	if not saved.has("relations"):
		for first: int in world.empire_count:
			for second in range(first + 1, world.empire_count):
				relations[Vector2i(first, second)] = posmod(hash([world.seed_text, first, second, "relations"]), 116) - 60
	_falloff.clear()
	for source: int in world.systems.size():
		var star: Dictionary = world.systems[source]
		if star.station.is_empty():
			continue
		var point: Vector2 = star.map
		var weights := PackedFloat32Array()
		for target: Dictionary in world.systems:
			var squared := point.distance_squared_to(target.map)
			weights.append(1.0 / squared if squared > 0.000001 else 1.0)
		_falloff[source] = weights
	refresh(world)


func checkpoint() -> Dictionary:
	return {"relations": relations, "pressure": pressure, "modifiers": modifiers, "campaigns": campaigns,
		"mobilization": mobilization, "losses": losses, "news": news, "innovations": innovations}


func unlock_innovation(world, owner: int) -> void:
	if owner < 0 or owner >= world.empire_count or innovations.has(owner):
		return
	innovations[owner] = world.day
	report(world.day, "%s начинает оснащать флот импульсными лазерами." % world.EMPIRES[owner])


func firepower(owner: int) -> float:
	return INNOVATION_POWER if innovations.has(owner) else 1.0


func relation(first: int, second: int) -> int:
	return relations.get(Vector2i(mini(first, second), maxi(first, second)), 0)


func change_relation(first: int, second: int, amount: int) -> void:
	var pair := Vector2i(mini(first, second), maxi(first, second))
	if relations.has(pair):
		relations[pair] = clampi(relations[pair] + amount, -100, 100)


func relation_label(score: int) -> String:
	if score <= WAR_RELATION:
		return "Враждебность"
	if score < -10:
		return "Напряжённость"
	if score < 15:
		return "Нейтралитет"
	if score < 45:
		return "Сотрудничество"
	return "Дружественные отношения"


func output(star: Dictionary) -> float:
	if star.station.is_empty():
		return 0.0
	return CAPITAL_OUTPUT if star.get("capital", false) else STATION_OUTPUT[int(star.tier)]


func refresh(world) -> void:
	var sources: Array[Dictionary] = []
	for source in _falloff:
		var star: Dictionary = world.systems[source]
		if not world.station_destroyed(source):
			sources.append({"owner": star.owner, "output": output(star), "weights": _falloff[source]})
	influence.resize(world.systems.size())
	_local_autonomy.resize(influence.size())
	for sector in influence.size():
		var scores := PackedFloat32Array()
		scores.resize(world.empire_count)
		var autonomy := 0.0
		for source in sources:
			var power := float(source.output) * float(source.weights[sector])
			if source.owner >= 0:
				scores[int(source.owner)] += power
			else:
				autonomy = maxf(autonomy, power)
		influence[sector] = scores
		_local_autonomy[sector] = autonomy
	for entry in modifiers:
		var scores := influence[int(entry.sector)]
		scores[entry.actor] += float(entry.actor_power)
		scores[entry.rival] += float(entry.rival_power)
		influence[int(entry.sector)] = scores
	for entry in modifiers:
		var scores := influence[int(entry.sector)]
		scores[entry.actor] = maxf(0.0, scores[entry.actor])
		scores[entry.rival] = maxf(0.0, scores[entry.rival])
		influence[int(entry.sector)] = scores


func control(world, sector: int) -> Dictionary:
	var star: Dictionary = world.systems[sector]
	var scores := influence[sector]
	var owner_power := scores[int(star.owner)] if star.owner >= 0 else _local_autonomy[sector]
	var rival := -1
	var rival_power := 0.0
	for empire in scores.size():
		if empire != star.owner and scores[empire] > rival_power:
			rival = empire
			rival_power = scores[empire]
	return {"owner_power": owner_power, "rival": rival, "rival_power": rival_power}


func advance(world) -> void:
	modifiers = modifiers.filter(func(entry: Dictionary) -> bool: return entry.until > world.day)
	for sector in losses.keys():
		if losses[sector].until <= world.day:
			losses.erase(sector)
	for sector in mobilization.keys():
		if mobilization[sector] <= world.day:
			mobilization.erase(sector)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.seed_text, world.day, "politics"])
	if world.day % 3 == 0:
		_roll_event(world, _borders(world), rng)
	_resolve_campaigns(world, rng)
	refresh(world)
	_advance_control(world)
	if world.day % 4 == 0:
		_start_campaign(world, _borders(world), rng)


func _advance_control(world) -> void:
	var transfers: Dictionary[int, int] = {}
	for sector in world.systems.size():
		var contest := control(world, sector)
		if contest.rival_power <= contest.owner_power + 0.0001:
			pressure.erase(sector)
			continue
		var previous: Dictionary = pressure.get(sector, {})
		var days := int(previous.get("days", 0)) + 1 if previous.get("rival") == contest.rival else 1
		pressure[sector] = {"rival": contest.rival, "days": days}
		if days >= TRANSFER_DAYS:
			transfers[sector] = contest.rival
	for sector in transfers:
		world.change_control(sector, transfers[sector], "Мирный переход")
	if not transfers.is_empty():
		refresh(world)


# A border exists when systems of two states share a normal jump.
func _borders(world) -> Dictionary:
	var borders := {}
	for sector: int in world.systems.size():
		var owner: int = world.systems[sector].owner
		if owner < 0:
			continue
		for other: int in world._links[sector]:
			if other <= sector:
				continue
			var rival: int = world.systems[other].owner
			if rival < 0 or owner == rival:
				continue
			var pair := Vector2i(mini(owner, rival), maxi(owner, rival))
			if not borders.has(pair):
				borders[pair] = []
			borders[pair].append(Vector2i(sector, other))
	return borders


func _roll_event(world, borders: Dictionary, rng: RandomNumberGenerator) -> void:
	if borders.is_empty():
		return
	var pairs := borders.keys()
	var pair: Vector2i = pairs[rng.randi_range(0, pairs.size() - 1)]
	var score := relation(pair.x, pair.y)
	var candidates := PackedInt32Array()
	for index in EVENTS.size():
		if score >= EVENTS[index][1] and score <= EVENTS[index][2]:
			candidates.append(index)
	var systems: Array = borders[pair]
	var edge: Vector2i = systems[rng.randi_range(0, systems.size() - 1)]
	var reverse := rng.randf() < 0.5
	var source := edge.y if reverse else edge.x
	var sector := edge.x if reverse else edge.y
	var kind := candidates[rng.randi_range(0, candidates.size() - 1)]
	apply_event(world, kind, source, sector)


func apply_event(world, kind: int, source: int, sector: int) -> void:
	var actor: int = world.systems[source].owner
	var rival: int = world.systems[sector].owner
	var event: Array = EVENTS[kind]
	var previous := relation(actor, rival)
	change_relation(actor, rival, event[3])
	if int(event[6]) > 0:
		# Renew an ongoing event for this border instead of stacking the same effect.
		modifiers = modifiers.filter(func(entry: Dictionary) -> bool:
			return entry.kind != kind or entry.sector != sector or entry.actor != actor or entry.rival != rival)
		modifiers.append({"kind": kind, "sector": sector, "source": source, "actor": actor, "rival": rival,
			"actor_power": event[4], "rival_power": event[5], "until": world.day + int(event[6])})
	report(world.day, "%s · %s и %s · %s · отношения %+d (%+d)" % [
		event[0], world.EMPIRES[actor], world.EMPIRES[rival], world.systems[sector].name,
		relation(actor, rival), relation(actor, rival) - previous])


func pirate_pressure(sector: int, owner: int) -> bool:
	return modifiers.any(func(entry: Dictionary) -> bool:
		return entry.kind == PIRATE_EVENT and entry.sector == sector and entry.rival == owner)


func garrison(world, sector: int) -> int:
	var star: Dictionary = world.systems[sector]
	if star.station.is_empty() or star.owner < 0 or world.station_destroyed(sector):
		return 0
	var ships := 0
	if star.get("capital", false):
		ships = 10
	elif star.get("tier", 0) == 2:
		ships = 4 + posmod(hash([world.seed_text, sector]), 2)
	for operation in campaigns.values():
		if operation.source == sector and operation.actor == star.owner:
			ships -= int(operation.ships) - int(operation.get("reserves", 0))
	return maxi(0, ships - int(losses.get(sector, {}).get("ships", 0)))


func lose_ships(world, sector: int, ships: int) -> void:
	if ships > 0:
		var previous := int(losses.get(sector, {}).get("ships", 0))
		losses[sector] = {"ships": previous + ships, "until": world.day + 12}


func _start_campaign(world, borders: Dictionary, rng: RandomNumberGenerator) -> void:
	var best := {}
	var best_value := 0.0
	for pair: Vector2i in borders:
		var score := relation(pair.x, pair.y)
		if score > WAR_RELATION:
			continue
		var edges: Array = borders[pair]
		var rival_sectors := {pair.x: {}, pair.y: {}}
		for edge: Vector2i in edges:
			rival_sectors[world.systems[edge.x].owner][edge.x] = true
			rival_sectors[world.systems[edge.y].owner][edge.y] = true
		for actor: int in [pair.x, pair.y]:
			if mobilization.has(actor):
				continue
			var rival := pair.y if actor == pair.x else pair.x
			var origin := _fleet_base(world, actor, edges)
			if origin < 0:
				continue
			var ships := ceili(garrison(world, origin) * 0.6)
			var reserves := modifiers.any(func(entry: Dictionary) -> bool:
				return entry.kind == RESERVE_EVENT and entry.actor == actor)
			if reserves:
				ships += 2
			var relief := PackedInt32Array()
			for threatened: int in rival_sectors[actor]:
				if pressure.get(threatened, {}).get("rival") == rival:
					relief.append(threatened)
			for target: int in rival_sectors[rival]:
				if campaigns.has(target):
					continue
				var distance: Vector2 = world.systems[origin].map - world.systems[target].map
				var support := influence[target][actor]
				var defense := _defense_power(world, target)
				var value := float(ships) * firepower(actor) + minf(support * 0.10, 4.0) - defense * 0.70 - distance.length() * 0.14
				if innovations.has(actor):
					value += 1.5
				if not world.systems[target].station.is_empty() and not world.station_destroyed(target):
					value += 2.0
				value += 4.0 if not relief.is_empty() else 0.0
				value += rng.randf_range(-1.0, 1.0) + float(-score - 45) * 0.06
				if value > best_value:
					best_value = value
					best = {"source": origin, "target": target, "actor": actor, "rival": rival,
						"ships": ships, "reserves": 2 if reserves else 0,
						"relief": relief}
	if best.is_empty():
		return
	var route: PackedInt32Array = world.itinerary(best.source, best.target)
	if route.is_empty():
		return
	best.arrival = world.day + route.size() + 1
	campaigns[best.target] = best
	mobilization[best.actor] = best.arrival + (6 if innovations.has(best.actor) else 10)
	report(world.day, "%s · %s направляет %d кораблей в %s · прибытие в день %d" % [
		"Ответное наступление" if not best.relief.is_empty() else "Наступление", world.EMPIRES[best.actor],
		best.ships, world.systems[best.target].name, best.arrival])


func _fleet_base(world, actor: int, edges: Array) -> int:
	var best := -1
	var best_value := 0.0
	for sector: int in _falloff:
		if world.systems[sector].owner != actor:
			continue
		var ships := garrison(world, sector)
		if ships < 3 or campaigns.has(sector):
			continue
		var point: Vector2 = world.systems[sector].map
		var nearest := INF
		for edge: Vector2i in edges:
			var friendly: int = edge.x if world.systems[edge.x].owner == actor else edge.y
			var border: Vector2 = world.systems[friendly].map
			nearest = minf(nearest, point.distance_squared_to(border))
		var value := float(ships) - sqrt(nearest) * 0.32
		if value > best_value:
			best = sector
			best_value = value
	return best


func _defense_power(world, sector: int) -> float:
	var star: Dictionary = world.systems[sector]
	var station_power := 0.0
	if not star.station.is_empty() and not world.station_destroyed(sector):
		var state: Dictionary = world.defenses.get(sector, {})
		if not state.get("surrendered", false) and not state.get("burned", false):
			station_power = [1.0, 2.5, 5.0][int(star.tier)]
	var regional_support := minf(4.0, influence[sector][int(star.owner)] * 0.05)
	return 1.5 + float(garrison(world, sector)) * firepower(star.owner) + station_power + regional_support


func _resolve_campaigns(world, rng: RandomNumberGenerator) -> void:
	for sector in campaigns.keys():
		var operation := campaigns[sector]
		var source: int = operation.source
		if world.systems[sector].owner != operation.rival or world.systems[source].owner != operation.actor \
				or world.station_destroyed(source) or relation(operation.actor, operation.rival) > WAR_RELATION:
			report(world.day, "Наступление на %s отменено." % world.systems[sector].name)
			campaigns.erase(sector)
			continue
		if operation.arrival > world.day:
			continue
		campaigns.erase(sector)
		var reserves: int = operation.get("reserves", 0)
		var ships := mini(operation.ships, garrison(world, source) + reserves)
		var defense := _defense_power(world, sector)
		var attack := float(ships) * firepower(operation.actor) * rng.randf_range(0.65, 1.28)
		var casualties := mini(ships, maxi(1, roundi(defense * (0.28 if attack > defense else 0.50))))
		lose_ships(world, source, mini(casualties, ships - reserves))
		change_relation(operation.actor, operation.rival, -10)
		if attack > defense:
			world.change_control(sector, operation.actor, "Военный захват")
			lose_ships(world, sector, ceili(float(garrison(world, sector)) * 0.5))
			for threatened: int in operation.get("relief", []):
				if world.systems[threatened].owner == operation.actor:
					modifiers.append({"kind": -1, "sector": threatened, "actor": operation.actor, "rival": operation.rival,
						"actor_power": 32.0, "rival_power": 0.0, "until": world.day + TRANSFER_DAYS})
		else:
			lose_ships(world, sector, mini(garrison(world, sector), roundi(float(ships) * 0.25)))
			report(world.day, "%s отбила атаку на %s." % [world.EMPIRES[operation.rival], world.systems[sector].name])


func report(day: int, message: String) -> void:
	news.push_front("День %d · %s" % [day, message])
	if news.size() > NEWS_LIMIT:
		news.resize(NEWS_LIMIT)
