extends RefCounted

const GOODS := ["Топливные блоки", "Сплавы", "Электроника"]
const BASE_PRICES := [6, 12, 20]
const CARGO_LIMIT := 12
const METAL_SAMPLE_PRICE := 48
const DIVIDEND_PERIOD := 7
const MAX_NEWS := 30
const HISTORY_DAYS := 240
const ISSUERS := [
	{"ticker": "VLT", "title": "Вольные перевозчики", "sector": "Перевозки", "good": -1},
	{"ticker": "CRV", "title": "Караван Веги", "sector": "Перевозки", "good": -1},
	{"ticker": "ORB", "title": "Орбитальный экспресс", "sector": "Перевозки", "good": -1},
	{"ticker": "BAS", "title": "Бастион", "sector": "Вооружение", "good": 2},
	{"ticker": "RUD", "title": "Рудные горизонты", "sector": "Горное дело", "good": 0},
	{"ticker": "FRG", "title": "Кузницы Наоса", "sector": "Металлургия", "good": 1},
	{"ticker": "LUM", "title": "Люмен Системс", "sector": "Электроника", "good": 2},
]

var inventories: Dictionary[int, PackedInt32Array] = {}
var companies: Array[Dictionary] = []
var shipments: Array[Dictionary] = []
var shares: Dictionary[int, int] = {}
var cargo := PackedInt32Array([0, 0, 0])
var metal_samples := 0
var news: Array[String] = []
var tracked := PackedInt32Array([0])


func generate(systems: Array[Dictionary]) -> void:
	inventories.clear()
	companies.clear()
	shipments.clear()
	shares.clear()
	cargo.fill(0)
	metal_samples = 0
	news.clear()
	for index in systems.size():
		if not systems[index].station.is_empty():
			var inventory := PackedInt32Array([24, 24, 24])
			inventory[product(index)] = 70
			inventories[index] = inventory
	tracked = PackedInt32Array([0])
	for index in ISSUERS.size():
		var company := _new_company(index)
		for station in inventories:
			var owner: int = systems[station].owner
			if (index < 3 and posmod(owner + 1, 3) == index) or (index >= 3 and product(station) == company.good):
				company.hubs.append(station)
		companies.append(company)


func _new_company(index: int, day := 1) -> Dictionary:
	var company: Dictionary = ISSUERS[index].duplicate()
	var price := 24 + index * 3
	company.merge({"hubs": PackedInt32Array(), "cash": 800 + index * 76,
		"price": price, "issued": 40, "trend": 0, "profit": 0, "history": Array([[day, price]])})
	return company


func _record_price(company: Dictionary, day: int) -> void:
	var history: Array = company.history
	if not history.is_empty() and history[-1][0] == day:
		history[-1][1] = company.price
	else:
		history.append([day, company.price])
	if history.size() > HISTORY_DAYS:
		history.pop_front()


func set_tracking(index: int, enabled: bool) -> void:
	if index < 0 or index >= companies.size():
		return
	var position := tracked.find(index)
	if enabled and position < 0:
		tracked.append(index)
	elif not enabled and position >= 0:
		tracked.remove_at(position)


func product(station: int) -> int:
	return station % GOODS.size()


func unit_price(station: int, kind: int) -> int:
	return maxi(2, roundi(float(BASE_PRICES[kind]) * clampf(1.48 - float(inventories[station][kind]) / 85.0, 0.6, 2.0)))


func trade_good(station: int, kind: int, buying: bool, credits: int) -> int:
	if not inventories.has(station) or kind < 0 or kind >= GOODS.size():
		return 0
	var inventory := inventories[station]
	var price := unit_price(station, kind)
	if buying and inventory[kind] > 0 and credits >= price and cargo_used() < CARGO_LIMIT:
		inventory[kind] -= 1
		cargo[kind] += 1
		inventories[station] = inventory
		return -price
	if not buying and cargo[kind] > 0:
		inventory[kind] += 1
		cargo[kind] -= 1
		inventories[station] = inventory
		return maxi(1, price - 2)
	return 0


func cargo_used() -> int:
	var used := 0
	for quantity in cargo:
		used += quantity
	return used


func trade_share(index: int, buying: bool, credits: int) -> int:
	if index < 0 or index >= companies.size():
		return 0
	var company := companies[index]
	var owned: int = shares.get(index, 0)
	if buying and credits >= company.price and owned < company.issued:
		shares[index] = owned + 1
		return -company.price
	if not buying and owned > 0:
		shares[index] = owned - 1
		return maxi(1, company.price - 1)
	return 0


func advance(day: int, seed_text: String, systems: Array[Dictionary], route_finder: Callable,
		local_system: int) -> int:
	for station in inventories:
		var stock := inventories[station]
		var output := product(station)
		var input := posmod(output - 1, GOODS.size())
		for kind in GOODS.size():
			stock[kind] = maxi(0, stock[kind] - 1)
		if output == 0 or stock[input] > 0:
			stock[output] = mini(110, stock[output] + 8)
			if output != 0:
				stock[input] -= 1
		inventories[station] = stock
	var local_delivery := false
	for index in range(shipments.size() - 1, -1, -1):
		var shipment := shipments[index]
		if shipment.arrival > day:
			continue
		if shipment.target == local_system and shipment.arrival == day and not local_delivery:
			shipment.local_approach = true
			local_delivery = true
			continue
		_finish_shipment(index)
	var dividend := 0
	for index in companies.size():
		var company := companies[index]
		var old_price: int = company.price
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_text, day, index])
		if index < 3:
			_dispatch(company, index, day, systems, rng, route_finder)
		else:
			_collect_sector_revenue(company, rng)
		var event := rng.randi_range(0, 15)
		var adjustment := 0
		if event == 0 and company.hubs.size() > 0:
			var hub: int = company.hubs[rng.randi_range(0, company.hubs.size() - 1)]
			var stock := inventories[hub]
			var good := product(hub)
			stock[good] /= 2
			inventories[hub] = stock
			company.cash = maxi(0, company.cash - 120)
			adjustment = -6
			_report("День %d · Авария на станции %s. Котировки компании «%s» снизились." %
				[day, systems[hub].station, company.title])
		elif event == 1:
			company.cash += 150
			adjustment = 7
			_report("День %d · Компания «%s» получила контракт на снабжение. Котировки выросли." % [day, company.title])
		var valuation := roundi(lerpf(old_price, 15.0 + float(company.cash) / company.issued, 0.18))
		if adjustment < 0:
			valuation = mini(valuation, old_price)
		elif adjustment > 0:
			valuation = maxi(valuation, old_price)
		company.price = maxi(4, valuation + adjustment)
		company.trend = company.price - old_price
		_record_price(company, day)
		if day % DIVIDEND_PERIOD == 0 and company.profit > 0:
			var per_share := mini(floori(float(company.profit) / company.issued), floori(float(company.cash) / company.issued))
			if per_share > 0:
				dividend += per_share * shares.get(index, 0)
				company.cash -= per_share * company.issued
			company.profit = 0
	if dividend > 0:
		_report("День %d · На ваш счёт поступили дивиденды: %d \uE000" % [day, dividend])
	return dividend


func publish_archive(day: int) -> void:
	if not companies.is_empty():
		var index := 1 if companies.size() > 1 else 0
		var company := companies[index]
		var cause: int = mini(8, company.price - 4)
		company.price -= cause
		company.cash = maxi(0, company.cash - 120)
		company.trend = -cause
		_record_price(company, day)
		_report("День %d · Расследование аварий компании «%s». Котировки изменились на %d \uE000" %
			[day, company.title, -cause])


func shipment_index(shipment: Dictionary) -> int:
	if shipment.is_empty():
		return -1
	for index in shipments.size():
		if shipments[index].id == shipment.get("id", ""):
			return index
	return -1


func deliver_shipment(shipment: Dictionary, system: int) -> bool:
	var index := shipment_index(shipment)
	if index < 0 or shipments[index].target != system:
		return false
	_finish_shipment(index)
	return true


func _finish_shipment(index: int) -> void:
	var shipment := shipments[index]
	shipments.remove_at(index)
	if not inventories.has(shipment.target):
		return
	var company := companies[shipment.company]
	var stock := inventories[shipment.target]
	var income: int = shipment.quantity * unit_price(shipment.target, shipment.good)
	stock[shipment.good] += shipment.quantity
	inventories[shipment.target] = stock
	company.cash += income
	company.profit += income - shipment.cost


func adjust_manifest(shipment: Dictionary, amount: int, credits: int) -> void:
	var index := shipment_index(shipment)
	if index < 0:
		return
	var manifest := shipments[index]
	manifest.quantity = maxi(0, manifest.quantity + amount)
	companies[manifest.company].cash += credits
	companies[manifest.company].profit += credits


func restore_routes(route_finder: Callable, day: int) -> void:
	for index in shipments.size():
		var shipment := shipments[index]
		if shipment.has("route"):
			continue
		var route: PackedInt32Array = route_finder.call(shipment.source, shipment.target)
		route.insert(0, shipment.source)
		shipment.route = route
		shipment.departure = maxi(1, int(shipment.arrival) - route.size() + 1)
		shipment.departure = mini(day, shipment.departure)
		shipment.id = "legacy:%d:%d:%d:%d" % [shipment.company, shipment.source, shipment.target, index]


func open_starting_route(systems: Array[Dictionary], route_finder: Callable, day := 1) -> void:
	if not inventories.has(0):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 132790
	_dispatch(companies[0], 0, day, systems, rng, route_finder, 0)


func lose_shipment(shipment: Dictionary, day: int) -> void:
	var index := shipment_index(shipment)
	if index < 0:
		return
	shipments.remove_at(index)
	var company := companies[shipment.company]
	var previous: int = company.price
	company.price = maxi(4, previous - 4)
	company.trend = company.price - previous
	_record_price(company, day)
	_report("День %d · Компания «%s» потеряла груз в пути." % [day, company.title])


func lose_station(station: int, station_name: String, day: int) -> void:
	inventories.erase(station)
	for company in companies:
		var hubs: PackedInt32Array = company.hubs
		if station in hubs:
			hubs.remove_at(hubs.find(station))
			company.hubs = hubs
			company.cash = maxi(0, company.cash - 110)
			var old_price: int = company.price
			company.price = maxi(4, old_price - 5)
			company.trend = company.price - old_price
			_record_price(company, day)
	for index in range(shipments.size() - 1, -1, -1):
		if shipments[index].target == station:
			shipments.remove_at(index)
	_report("День %d · Станция «%s» уничтожена. Поставки отменены." % [day, station_name])


func _collect_sector_revenue(company: Dictionary, rng: RandomNumberGenerator) -> void:
	var hubs: PackedInt32Array = company.hubs
	if hubs.is_empty():
		return
	var source: int = hubs[rng.randi_range(0, hubs.size() - 1)]
	var good: int = company.good
	var stock := inventories[source]
	var margin := mini(19, floori(float(stock[good]) / 5.0)) - rng.randi_range(4, 12)
	company.cash = maxi(0, company.cash + margin)
	company.profit += margin


func _dispatch(company: Dictionary, index: int, day: int, systems: Array[Dictionary],
		rng: RandomNumberGenerator, route_finder: Callable, forced_source := -1) -> void:
	if company.hubs.is_empty():
		return
	var source: int = company.hubs[rng.randi_range(0, company.hubs.size() - 1)] if forced_source < 0 else forced_source
	var good := product(source)
	var stock := inventories[source]
	if stock[good] < 14:
		return
	var destination := -1
	var distance := INF
	for target in inventories:
		if target == source or inventories[target][good] >= 34:
			continue
		var separation: float = systems[source].map.distance_to(systems[target].map)
		if separation < distance:
			distance = separation
			destination = target
	if destination < 0:
		return
	var route: PackedInt32Array = route_finder.call(source, destination)
	if route.is_empty():
		return
	route.insert(0, source)
	var id := "%d:%d:%d:%d" % [index, day, source, destination]
	if shipment_index({"id": id}) >= 0:
		return
	var amount := mini(12, floori(float(stock[good]) / 3.0))
	var cost := amount * unit_price(source, good)
	if cost > company.cash or unit_price(destination, good) * amount <= cost:
		return
	stock[good] -= amount
	inventories[source] = stock
	company.cash -= cost
	shipments.append({"id": id,
		"company": index, "source": source, "target": destination, "good": good, "route": route,
		"quantity": amount, "cost": cost, "departure": day, "arrival": day + route.size() - 1})


func _report(message: String) -> void:
	news.push_front(message)
	if news.size() > MAX_NEWS:
		news.resize(MAX_NEWS)


func checkpoint() -> Dictionary:
	return {"stocks": inventories, "companies": companies, "shipments": shipments, "shares": shares,
		"cargo": cargo, "metal_samples": metal_samples, "news": news, "tracked": tracked}


func restore(saved: Dictionary, day: int, systems: Array[Dictionary]) -> void:
	inventories.assign(saved.stocks)
	companies.assign(saved.companies)
	shipments.assign(saved.shipments)
	shares.assign(saved.shares)
	cargo = saved.cargo
	metal_samples = maxi(0, int(saved.get("metal_samples", 0)))
	news.assign(saved.news)
	for index in news.size():
		news[index] = news[index].replace(" кр.", " \uE000")
	tracked = saved.get("tracked", PackedInt32Array([0]))
	for index in companies.size():
		var company := companies[index]
		if not company.has("ticker"):
			if index < ISSUERS.size():
				company.merge(ISSUERS[index], true)
			else:
				var profile: Dictionary = ISSUERS[3 + posmod(index - 3, ISSUERS.size() - 3)]
				company.ticker = "%s%d" % [profile.ticker, index]
				company.sector = profile.sector
				company.good = profile.good
				company.title = "%s · %s" % [profile.sector, company.owner + 1]
		if not company.has("history"):
			company.history = [[day, company.price]]
	for index in range(companies.size(), ISSUERS.size()):
		var company := _new_company(index, day)
		for station in inventories:
			var owner: int = systems[station].owner
			if (index < 3 and posmod(owner + 1, 3) == index) or (index >= 3 and product(station) == company.good):
				company.hubs.append(station)
		companies.append(company)
