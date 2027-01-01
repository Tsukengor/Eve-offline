extends RefCounted

const Traffic = preload("res://flight/galaxy_traffic.gd")
const CloakedDerelict = preload("res://flight/cloaked_derelict.gd")
const Expeditions = preload("res://flight/expeditions.gd")
const Economy = preload("res://flight/galaxy_economy.gd")
const Catalog = preload("res://flight/weapon_catalog.gd")
const Politics = preload("res://flight/galaxy_politics.gd")

const FORM_NAMES := ["Спираль", "Млечный Путь", "Круговой кластер"]
const DEFAULT_SYSTEMS := 320
const DEFAULT_EMPIRES := 6
const MIN_SYSTEMS := 50
const MAX_SYSTEMS := 600
const MAX_EMPIRES := 16
const RANGE := 8.0
const FUEL_CAPACITY := 20
const FUEL_DISTANCE := 2.5
const SAVE_DIR := "user://galaxies"
const SAVE_VERSION := 1
enum Hazard { QUIET, ASTEROIDS, ION, GRAVITY, ACTIVE }
const HAZARDS := ["Спокойная система", "Плотный пояс астероидов", "Ионная буря", "Гравитационная аномалия", "Активная звезда"]

enum Service { FUEL, REPAIR, MEDICINE }
enum Standing { WANTED, UNWELCOME, NEUTRAL, TRUSTED, ALLIED }

const STANDING_NAMES := ["Разыскиваемый преступник", "Нежелательный гость", "Нейтрал",
	"Доверенный капитан", "Союзный наёмник"]
const LAWS := ["Требуется разрешение на ввоз археотехнологий.",
	"Требуется транзитный пропуск.", "Требуется манифест коммерческого груза.",
	"Запрещено гражданское использование взломщиков."]
const SPECIALTIES := ["Промышленность: скидка на ремонт", "Снабжение: скидка на топливо",
	"Медицина: скидка на лечение", "Военные: усиленная охрана"]
const SERVICE_PRICES := [3, 4, 2]
const STARTING_CREDITS := 180
const DELIVERY_REPUTATION := 12

const EMPIRES := ["Союз Ориона", "Директорат Веги", "Лига Семи Маяков", "Конкордат Наоса",
	"Дом Персея", "Авроральный Пакт", "Республика Парусов", "Трон Эридана",
	"Содружество Верфи", "Договор Цефея", "Эскадры Арго", "Венец Форнакса",
	"Граница Талассы", "Союз Трёх Лун", "Лига Лебедя", "Атласская Директория"]
const SYSTEM_NAMES := ["Альта", "Веста", "Денеб", "Зенит", "Кеплер", "Лира", "Наос", "Ригель",
	"Сарос", "Таласса", "Фарос", "Цефей", "Эра", "Юта", "Арго", "Гелиос", "Меридиан",
	"Нереида", "Паллада", "Селена", "Феб", "Астер", "Эридан", "Кассиопея"]

var party := ""
var title := ""
var seed_text := ""
var shape := 0
var empire_count := DEFAULT_EMPIRES
var systems: Array[Dictionary] = []
var visited: Dictionary[int, bool] = {}
var elapsed := 0.0
var map_extent := Vector2.ONE
var territorial_seats: Dictionary[int, Vector2] = {}
var territory_cells: Array[PackedVector2Array] = []
var territory_edges: Array[Dictionary] = []
var crew_hires: Dictionary[int, Array] = {}
var refits := {"thrusters": 0, "reactor": 0, "shield": 0}
var weapon_stock: Array[int] = [0]
var fitted_weapon := 0
var fitted_relic := -1
var fleet: Array[Dictionary] = []
var beacon_calls := 0
var credits := STARTING_CREDITS
var reputation: Dictionary[int, int] = {}
var surveys: Dictionary[int, Dictionary] = {}
var defenses: Dictionary[int, Dictionary] = {}
enum Contract { DELIVERY, ESCORT, HUNT, SURVEY }
const CONTRACT_TITLES := ["Доставка", "Сопровождение", "Уничтожение", "Исследование"]

var delivery: Dictionary = {}
var contracts: Dictionary[int, Dictionary] = {}
var contract_history: Dictionary[Vector2i, Dictionary] = {}
var day := 1
var economy := Economy.new()
var expeditions := Expeditions.new()
var derelict := CloakedDerelict.new()
var traffic := Traffic.new()
var politics := Politics.new()
var _links: Array[PackedInt32Array] = []


func generate(seed_value: String, count: int, empires: int, form: int, party_title: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	party = "%d-%08x" % [int(Time.get_unix_time_from_system() * 1000), rng.randi()]
	title = party_title.strip_edges().substr(0, 40)
	if title.is_empty():
		title = "Пограничный рейс"
	seed_text = seed_value.strip_edges()
	if seed_text.is_empty():
		seed_text = str(rng.randi())
	rng.seed = seed_text.hash()
	shape = clampi(form, 0, FORM_NAMES.size() - 1)
	empire_count = clampi(empires, 2, MAX_EMPIRES)
	count = clampi(count, MIN_SYSTEMS, MAX_SYSTEMS)
	systems.clear()
	visited.clear()
	elapsed = 0.0
	beacon_calls = 0
	credits = STARTING_CREDITS
	reputation.clear()
	surveys.clear()
	defenses.clear()
	delivery.clear()
	contracts.clear()
	contract_history.clear()
	day = 1
	crew_hires.clear()
	refits = {"thrusters": 0, "reactor": 0, "shield": 0}
	weapon_stock.assign([0])
	fitted_weapon = 0
	fitted_relic = -1
	fleet.clear()
	var points := PackedVector2Array()
	for index in count:
		points.append(_sample_point(rng))
	# Keep the entire layout connected under the drive's normal range.
	var gap := _connection_gap(points)
	var scale := minf(3.1 * sqrt(count), RANGE * 0.94 / maxf(gap, 0.001))
	var capitals := PackedVector2Array()
	for index in empire_count:
		capitals.append(points[roundi(float(index) * count / empire_count)])
	var border := INF
	var home := 0
	for index in count:
		var point := points[index]
		var first := INF
		var second := INF
		var owner := -1
		for empire in empire_count:
			var distance := point.distance_squared_to(capitals[empire])
			if distance < first:
				second = first
				first = distance
				owner = empire
			elif distance < second:
				second = distance
		var balance := (second - first) + point.length_squared() * 0.05
		if first > 0.0 and balance < border:
			border = balance
			home = index
		var position := Vector2(560, 230) + Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100))
		var code := "%02d" % (index / SYSTEM_NAMES.size() + 1)
		var has_station := first == 0.0 or rng.randf() < 0.27
		systems.append({"name": "%s %s" % [SYSTEM_NAMES[index % SYSTEM_NAMES.size()], code],
			"station": "Причал %s-%03d" % [code, index + 1] if has_station else "",
			"map": point * scale, "position": position, "arrival": position + Vector2(-430, 88),
			"owner": owner if first == 0.0 or rng.randf() > 0.12 else -1, "star": rng.randi_range(0, 2),
			"capital": first == 0.0, "tier": 2 if first == 0.0 else (0 if index % 4 == 0 else 1),
			"hazard": Hazard.QUIET if first == 0.0 or index % 3 != 0 else 1 + index % 4})
	var start := systems[home]
	start.name = "Перекрёсток"
	start.station = "Вольный маяк"
	start.owner = -1
	start.tier = 1
	start.hazard = Hazard.QUIET
	systems[home] = systems[0]
	systems[0] = start
	_rebuild_links()
	visited[0] = true
	_ensure_starting_trade_port()
	_designate_forts()
	politics.initialize(self)
	economy.generate(systems)
	economy.open_starting_route(systems, itinerary)
	expeditions.generate(systems, seed_text)
	derelict = CloakedDerelict.new()
	derelict.place(systems, expeditions.sites, seed_text)
	traffic.visits.clear()


func _ensure_starting_trade_port() -> void:
	var nearest := -1
	var distance := INF
	var origin: Vector2 = systems[0].map
	for index in _links[0]:
		var station := systems[index]
		if not station.station.is_empty() and economy.product(index) != economy.product(0):
			return
		if economy.product(index) == economy.product(0):
			continue
		var separation := origin.distance_squared_to(station.map)
		if separation < distance:
			distance = separation
			nearest = index
	if nearest >= 0 and systems[nearest].station.is_empty():
		systems[nearest].station = "Причал %03d" % (nearest + 1)


func _designate_forts() -> void:
	var frontier := {}
	for sector in range(1, systems.size()):
		var star := systems[sector]
		if star.owner < 0 or star.station.is_empty() or star.capital:
			continue
		var point: Vector2 = star.map
		var nearest := INF
		for other in _links[sector]:
			var rival := systems[other]
			if rival.owner >= 0 and rival.owner != star.owner:
				nearest = minf(nearest, point.distance_squared_to(rival.map))
		if nearest < INF:
			if not frontier.has(star.owner):
				frontier[star.owner] = []
			frontier[star.owner].append(Vector2(nearest, sector))
	for candidates: Array in frontier.values():
		candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool:
			return a.x < b.x or (a.x == b.x and a.y < b.y))
		for index in mini(2, candidates.size()):
			systems[int(candidates[index].y)].tier = 2


func _sample_point(rng: RandomNumberGenerator) -> Vector2:
	var radius := sqrt(rng.randf())
	if shape == 2:
		return Vector2.from_angle(rng.randf_range(0, TAU)) * radius
	if shape == 1:
		var along := rng.randf_range(-1.0, 1.0)
		var thickness := lerpf(0.048, 0.19, exp(-along * along * 7.0))
		return Vector2(along, clampf(rng.randfn(0, thickness), -0.5, 0.5)).rotated(-0.15)
	var bearing := rng.randi_range(0, 2) * TAU / 3.0 + 5.2 * radius
	var jitter := Vector2(rng.randfn(0.0, 0.042), rng.randfn(0.0, 0.042))
	return Vector2.from_angle(bearing) * radius + jitter


func _connection_gap(points: PackedVector2Array) -> float:
	var used := PackedByteArray()
	used.resize(points.size())
	var edges := PackedFloat64Array()
	edges.resize(points.size())
	edges.fill(INF)
	edges[0] = 0.0
	var longest := 0.0
	for step in points.size():
		var nearest := -1
		for index in points.size():
			if not used[index] and (nearest < 0 or edges[index] < edges[nearest]):
				nearest = index
		longest = maxf(longest, edges[nearest])
		used[nearest] = 1
		for index in points.size():
			if not used[index]:
				edges[index] = minf(edges[index], points[nearest].distance_squared_to(points[index]))
	return sqrt(longest)


func _rebuild_links() -> void:
	map_extent = Vector2.ONE
	for star in systems:
		var point: Vector2 = star.map
		map_extent = map_extent.max(point.abs())
	_rebuild_territorial_seats()
	_rebuild_territory_cells()
	_links.clear()
	for source in systems.size():
		var nearby := PackedInt32Array()
		for destination in systems.size():
			if cost(source, destination) > 0:
				nearby.append(destination)
		_links.append(nearby)


func _rebuild_territorial_seats() -> void:
	territorial_seats.clear()
	for star in systems:
		var owner: int = star.owner
		if owner >= 0 and (not territorial_seats.has(owner) or star.get("capital", false)):
			territorial_seats[owner] = star.map


func _rebuild_territory_cells() -> void:
	territory_cells.clear()
	territory_edges.clear()
	var extent := map_extent * 1.14 + Vector2.ONE
	var outline := PackedVector2Array([-extent, Vector2(extent.x, -extent.y), extent, Vector2(-extent.x, extent.y)])
	for star in systems:
		var point: Vector2 = star.map
		var cell := outline
		for other in systems:
			var delta: Vector2 = other.map - point
			if not delta.is_zero_approx():
				cell = _clip_territory(cell, point + delta * 0.5, delta)
		territory_cells.append(cell)
	for sector in territory_cells.size():
		var cell := territory_cells[sector]
		var site: Vector2 = systems[sector].map
		for index in cell.size():
			var start := cell[index]
			var finish := cell[(index + 1) % cell.size()]
			if start.is_equal_approx(finish):
				continue
			var middle := (start + finish) * 0.5
			var distance := middle.distance_squared_to(site)
			var error := maxf(0.00001, distance * 0.00002)
			var neighbor := -1
			for other in systems.size():
				if other == sector:
					continue
				var separation := absf(middle.distance_squared_to(systems[other].map) - distance)
				if separation < error:
					error = separation
					neighbor = other
			if neighbor < 0 or sector < neighbor:
				territory_edges.append({"start": start, "finish": finish, "sector": sector, "neighbor": neighbor})


func _clip_territory(polygon: PackedVector2Array, middle: Vector2, normal: Vector2) -> PackedVector2Array:
	var boundary := PackedVector2Array()
	if polygon.is_empty():
		return boundary
	var previous := polygon[-1]
	var before := (previous - middle).dot(normal)
	for point in polygon:
		var after := (point - middle).dot(normal)
		if (before > 0) != (after > 0):
			boundary.append(previous.lerp(point, before / (before - after)))
		if after <= 0.0:
			boundary.append(point)
		previous = point
		before = after
	return boundary


func recruits(system: int, role_count: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_text, system, "crew"])
	var tier: int = systems[system].get("tier", 1)
	var count := rng.randi_range(1, 2 + tier)
	var names := ["Ада", "Рен", "Кай", "Лина", "Вера", "Нами", "Тео", "Юна", "Марк"]
	var candidates: Array[Dictionary] = []
	for index in count:
		var rank := rng.randi_range(tier, 2)
		var role := rng.randi_range(0, role_count - 1)
		var name: String = names[rng.randi_range(0, names.size() - 1)]
		if index not in crew_hires.get(system, []):
			candidates.append({"id": index, "name": name, "role": role, "rank": rank, "price": 55 + rank * 30})
	return candidates


func module_stock(system: int) -> Dictionary:
	var tier: int = systems[system].get("tier", 1)
	var rotation := posmod(hash([seed_text, system, "outfitting"]), 3)
	var modules := {}
	for index in mini(3, tier + 1):
		var key: String = refits.keys()[(index + rotation) % 3]
		modules[key] = 2 if tier == 2 else 1 + (rotation + index) % 2
	return modules


func weapons_for_sale(system: int) -> Array[int]:
	var tier: int = systems[system].get("tier", 1)
	var rotation := posmod(hash([seed_text, system, "weapon"]), 4)
	var offers: Array[int] = []
	for index in tier + 1:
		offers.append(1 + (index + rotation) % 4)
	var variant := posmod(hash([seed_text, system, "variants"]), Catalog.VARIANTS.size())
	for index in tier + 1:
		offers.append(Catalog.BASE.size() + (variant + index * 7) % Catalog.VARIANTS.size())
	return offers


func quest_labs() -> PackedInt32Array:
	var result := PackedInt32Array()
	for sector in expeditions.labs:
		if valid_system(sector) and systems[sector].owner >= 0 and not station_destroyed(sector):
			result.append(sector)
	if not result.is_empty():
		return result
	for sector in systems.size():
		if systems[sector].owner >= 0 and not systems[sector].station.is_empty() and not station_destroyed(sector):
			result.append(sector)
	return result


func quest_lab() -> int:
	var labs := quest_labs()
	if derelict.lab in labs and standing(systems[derelict.lab].owner) >= Standing.NEUTRAL:
		return derelict.lab
	for sector in labs:
		if standing(systems[sector].owner) >= Standing.NEUTRAL:
			return sector
	return labs[0] if not labs.is_empty() else -1


func assign_derelict_lab(origin: int) -> void:
	if derelict.stage != CloakedDerelict.Stage.DELIVER_WEAPON:
		return
	var labs := quest_labs()
	if derelict.lab in labs and standing(systems[derelict.lab].owner) >= Standing.NEUTRAL:
		return
	var accessible := PackedInt32Array()
	for sector in labs:
		if standing(systems[sector].owner) >= Standing.NEUTRAL:
			accessible.append(sector)
	var nearest := _nearest_reachable(origin, accessible)
	derelict.lab = nearest if nearest >= 0 else quest_lab()


func derelict_supply_port(origin: int) -> int:
	var candidates := PackedInt32Array()
	for sector in systems.size():
		if sector != origin and not systems[sector].station.is_empty() and not station_destroyed(sector) \
				and standing(systems[sector].owner) >= Standing.NEUTRAL:
			candidates.append(sector)
	return _nearest_reachable(origin, candidates)


func _nearest_reachable(origin: int, candidates: PackedInt32Array) -> int:
	if not valid_system(origin) or candidates.is_empty():
		return -1
	if origin in candidates:
		return origin
	var seen := {origin: true}
	var frontier := PackedInt32Array([origin])
	while not frontier.is_empty():
		var next := PackedInt32Array()
		var best := -1
		var distance := INF
		for sector in frontier:
			for neighbor in _links[sector]:
				if seen.has(neighbor):
					continue
				seen[neighbor] = true
				next.append(neighbor)
				if neighbor not in candidates:
					continue
				var separation: float = systems[neighbor].map.distance_squared_to(systems[origin].map)
				if separation < distance:
					best = neighbor
					distance = separation
		if best >= 0:
			return best
		frontier = next
	return -1


func cost(source: int, destination: int) -> int:
	if source == destination or not valid_system(source) or not valid_system(destination):
		return 0
	var distance: float = systems[source].map.distance_to(systems[destination].map)
	return maxi(1, ceili(distance / FUEL_DISTANCE)) if distance <= RANGE else 0


func valid_system(index: int) -> bool:
	return index >= 0 and index < systems.size()


func control_name(index: int) -> String:
	var owner: int = systems[index].owner
	return EMPIRES[owner] if owner >= 0 else "Независимый сектор"


func standing(owner: int) -> Standing:
	var score: int = reputation.get(owner, 0)
	if score <= -65:
		return Standing.WANTED
	if score <= -25:
		return Standing.UNWELCOME
	if score >= 65:
		return Standing.ALLIED
	if score >= 25:
		return Standing.TRUSTED
	return Standing.NEUTRAL


func change_standing(owner: int, amount: int) -> void:
	if owner >= 0 and owner < empire_count:
		reputation[owner] = clampi(reputation.get(owner, 0) + amount, -100, 100)


func unit_price(owner: int, service: int) -> int:
	if standing(owner) == Standing.ALLIED:
		return 0
	var base: int = SERVICE_PRICES[service]
	var specialty := [1, 0, 2]
	return base - 1 if owner >= 0 and owner % SPECIALTIES.size() == specialty[service] else base


func advance_day(local_system := -1) -> void:
	day += 1
	derelict.advance(self)
	politics.advance(self)
	assign_derelict_lab(local_system)
	credits += economy.advance(day, seed_text, systems, itinerary, local_system)


func change_control(sector: int, owner: int, reason: String, refresh := false) -> void:
	var former: int = systems[sector].owner
	if former == owner:
		return
	var before := control_name(sector)
	systems[sector].owner = owner
	politics.pressure.erase(sector)
	politics.losses.erase(sector)
	politics.campaigns.erase(sector)
	if not station_destroyed(sector):
		# A station's damage carries over. Its former owner's combat alert does not.
		var state: Dictionary = defenses.get(sector, {})
		if not state.is_empty():
			state.aggressed = false
			state.surrendered = false
			state.damage_received = 0.0
	politics.report(day, "%s · %s · %s → %s" % [reason, systems[sector].name, before, control_name(sector)])
	_rebuild_territorial_seats()
	if refresh:
		politics.refresh(self)


func contract_diplomacy(job: Dictionary, kind: int) -> void:
	var sponsor: int = job.owner
	var recipient: int = job.get("target_owner", systems[job.target].owner)
	if sponsor < 0 or recipient < 0 or sponsor == recipient:
		return
	var change: int = [8, 10, 6, 4][kind]
	if kind == Contract.SURVEY and politics.relation(sponsor, recipient) < 0:
		change = -6
	politics.change_relation(sponsor, recipient, change)
	politics.report(day, "Выполнено задание «%s» · %s и %s · отношения %+d" % [
		CONTRACT_TITLES[kind], EMPIRES[sponsor], EMPIRES[recipient], politics.relation(sponsor, recipient)])


func local_law(owner: int) -> String:
	return LAWS[owner % LAWS.size()] if owner >= 0 else ""


func delivery_offer(source: int) -> Dictionary:
	if _contract_closed(source, Contract.DELIVERY):
		return {}
	var candidates := PackedInt32Array()
	for target in _links[source]:
		var station := systems[target]
		if not station.station.is_empty() and not station_destroyed(target) and standing(station.owner) >= Standing.NEUTRAL:
			candidates.append(target)
	if candidates.is_empty():
		return {}
	var target := candidates[posmod(hash([seed_text, source]), candidates.size())]
	return {"source": source, "target": target, "reward": 35 + 12 * cost(source, target), "owner": systems[source].owner, "target_owner": systems[target].owner}


func contract_offer(source: int, kind: int) -> Dictionary:
	if kind == Contract.DELIVERY:
		return delivery_offer(source)
	if _contract_closed(source, kind):
		return {}
	var candidates := PackedInt32Array()
	if kind == Contract.SURVEY:
		var reached := {source: true}
		var frontier := PackedInt32Array([source])
		for distance in range(1, 4):
			var next := PackedInt32Array()
			for system in frontier:
				for neighbor in _links[system]:
					if not reached.has(neighbor):
						reached[neighbor] = true
						next.append(neighbor)
			if distance >= 2:
				candidates.append_array(next)
			frontier = next
	else:
		for target in _links[source]:
			if systems[target].station.is_empty():
				candidates.append(target)
	if candidates.is_empty():
		return {}
	var target := candidates[posmod(hash([seed_text, source, kind]), candidates.size())]
	var distance: Vector2 = systems[target].map - systems[source].map
	var reward: int = [0, 150, 210, 105][kind] + 8 * ceili(distance.length() / FUEL_DISTANCE)
	return {"source": source, "target": target, "owner": systems[source].owner,
		"reward": reward, "remaining": 2, "ready": false, "target_owner": systems[target].owner}


func _contract_closed(source: int, kind: int) -> bool:
	return contract_history.has(Vector2i(source, kind))


func close_contract(kind: int, job: Dictionary, result: String) -> void:
	var record := job.duplicate(true)
	record.kind = kind
	record.result = result
	record.finished_day = day
	contract_history[Vector2i(record.source, kind)] = record
	if result == "Сдано":
		contract_diplomacy(job, kind)


func station_destroyed(index: int) -> bool:
	return defenses.has(index) and defenses[index].integrity <= 0.0


func finish_delivery(system: int) -> int:
	if delivery.is_empty() or system != delivery.target:
		return 0
	var reward: int = delivery.reward
	credits += reward
	change_standing(delivery.owner, DELIVERY_REPUTATION)
	var receiving_owner: int = systems[system].owner
	if receiving_owner != delivery.owner:
		change_standing(receiving_owner, DELIVERY_REPUTATION / 2)
	close_contract(Contract.DELIVERY, delivery, "Сдано")
	delivery.clear()
	return reward


func itinerary(source: int, destination: int) -> PackedInt32Array:
	var route := PackedInt32Array()
	if source == destination or not valid_system(source) or not valid_system(destination):
		return route
	if cost(source, destination) > 0:
		return PackedInt32Array([destination])
	var costs := PackedInt32Array()
	costs.resize(systems.size())
	costs.fill(2147483647)
	costs[source] = 0
	var via := PackedInt32Array()
	via.resize(systems.size())
	via.fill(-1)
	var visited_nodes := PackedByteArray()
	visited_nodes.resize(systems.size())
	while true:
		var nearest := -1
		for index in systems.size():
			if not visited_nodes[index] and (nearest < 0 or costs[index] < costs[nearest]):
				nearest = index
		if nearest < 0 or costs[nearest] == 2147483647:
			return route
		if nearest == destination:
			break
		visited_nodes[nearest] = 1
		for next in _links[nearest]:
			var candidate := costs[nearest] + cost(nearest, next)
			if candidate < costs[next]:
				costs[next] = candidate
				via[next] = nearest
	var step := destination
	while step != source:
		route.append(step)
		step = via[step]
	route.reverse()
	return route


func itinerary_cost(source: int, route: PackedInt32Array) -> int:
	var total := 0
	for destination in route:
		total += cost(source, destination)
		source = destination
	return total


func write_slot(ship: Dictionary, automatic: bool) -> Error:
	var directory := ProjectSettings.globalize_path(SAVE_DIR.path_join(party))
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return error
	var stamp := Time.get_unix_time_from_system()
	var slot := "auto" if automatic else str(int(stamp * 1000000))
	var path := directory.path_join(slot + ".save")
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({"version": SAVE_VERSION, "party": party, "title": title, "seed": seed_text,
		"shape": shape, "empires": empire_count, "systems": systems, "visited": visited, "elapsed": elapsed,
		"updated": stamp, "automatic": automatic, "beacon_calls": beacon_calls,
		"credits": credits, "reputation": reputation, "surveys": surveys, "delivery": delivery, "contracts": contracts, "contract_history": contract_history, "defenses": defenses,
		"crew_hires": crew_hires, "refits": refits, "weapon_stock": weapon_stock, "fitted_weapon": fitted_weapon, "fitted_relic": fitted_relic, "fleet": fleet, "day": day, "economy": economy.checkpoint(), "expeditions": expeditions.checkpoint(), "derelict": derelict.checkpoint(), "traffic": traffic.checkpoint(), "politics": politics.checkpoint(), "system_name": systems[ship.system].name, "ship": ship})
	error = file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(temp, path)


func restore_world(data: Dictionary) -> void:
	party = data.party
	title = data.title
	seed_text = data.seed
	shape = data.shape
	empire_count = data.empires
	systems.assign(data.systems)
	if not data.has("politics"):
		for star in systems:
			star["capital"] = star.get("tier", 0) == 2
	visited.assign(data.visited)
	elapsed = data.elapsed
	beacon_calls = data.get("beacon_calls", 0)
	credits = data.get("credits", STARTING_CREDITS)
	reputation.assign(data.get("reputation", {}))
	surveys.assign(data.get("surveys", {}))
	defenses.assign(data.get("defenses", {}))
	delivery = data.get("delivery", {}).duplicate()
	contracts.assign(data.get("contracts", {}))
	contract_history.assign(data.get("contract_history", {}))
	crew_hires.assign(data.get("crew_hires", {}))
	refits = data.get("refits", {"thrusters": 0, "reactor": 0, "shield": 0}).duplicate()
	weapon_stock.assign(data.get("weapon_stock", [0]))
	fitted_weapon = data.get("fitted_weapon", 0)
	fitted_relic = data.get("fitted_relic", -1)
	fleet.assign(data.get("fleet", []))
	day = data.get("day", 1)
	traffic.restore(data.get("traffic", {}))
	if data.has("economy"):
		economy.restore(data.economy, day, systems)
	else:
		economy.generate(systems)
	if data.has("expeditions"):
		expeditions.restore(data.expeditions, systems, seed_text)
	else:
		expeditions.generate(systems, seed_text)
	derelict = CloakedDerelict.new()
	if data.has("derelict"):
		derelict.restore(data.derelict)
	else:
		derelict.place(systems, expeditions.sites, seed_text)
	_rebuild_links()
	if not data.has("politics"):
		_designate_forts()
	politics.initialize(self, data.get("politics", {}))
	assign_derelict_lab(data.get("ship", {}).get("system", derelict.system))
	economy.restore_routes(itinerary, day)


static func read_slot(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = file.get_var()
	if not data is Dictionary or data.get("version") != SAVE_VERSION:
		return {}
	var ship: Variant = data.get("ship")
	var stars: Variant = data.get("systems")
	if not ship is Dictionary or not stars is Array or stars.is_empty():
		return {}
	var index: int = ship.get("system", -1)
	if index < 0 or index >= stars.size():
		return {}
	data.path = path
	return data


static func slots(party_filter := "") -> Array[Dictionary]:
	var saves: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return saves
	for directory in DirAccess.get_directories_at(SAVE_DIR):
		if not party_filter.is_empty() and directory != party_filter:
			continue
		var parent := SAVE_DIR.path_join(directory)
		for filename in DirAccess.get_files_at(parent):
			if filename.get_extension() != "save":
				continue
			var data := read_slot(parent.path_join(filename))
			if not data.is_empty():
				saves.append(data)
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.updated > b.updated)
	return saves


static func remove_slot(saved: Dictionary) -> Error:
	var path: String = saved.get("path", "")
	var party_id: String = saved.get("party", "")
	var filename := path.get_file()
	var slot := filename.get_basename()
	if party_id.is_empty() or party_id != party_id.get_file() or party_id in [".", ".."] \
			or filename.get_extension() != "save" or (slot != "auto" and not slot.is_valid_int()):
		return ERR_INVALID_PARAMETER
	var directory := SAVE_DIR.path_join(party_id)
	if path != directory.path_join(filename):
		return ERR_INVALID_PARAMETER
	var root := DirAccess.open(SAVE_DIR)
	if root == null:
		return ERR_FILE_NOT_FOUND
	var party_dir := DirAccess.open(directory)
	if root.is_link(party_id) or party_dir == null or party_dir.is_link(filename):
		return ERR_INVALID_PARAMETER
	var current := read_slot(path)
	if current.is_empty():
		return ERR_FILE_NOT_FOUND
	if current.get("party") != party_id or current.get("updated") != saved.get("updated"):
		return ERR_BUSY
	return party_dir.remove(filename)


static func slot_label(data: Dictionary) -> String:
	var minutes := int(data.elapsed / 60.0)
	var timestamp := Time.get_datetime_string_from_unix_time(int(data.updated), true).substr(0, 16)
	return "%s · %s · Спасательный · %d ч %02d мин · %s UTC%s" % [
		data.title, data.system_name, minutes / 60, minutes % 60, timestamp, " · авто" if data.automatic else ""]
