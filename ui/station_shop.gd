extends VBoxContainer

const Voyage = preload("res://flight/voyage_state.gd")

signal recruit_hired(id: int)
signal refit_bought(key: String)
signal weapon_fitted(index: int)
signal relic_fitted(index: int)
signal archo_fitted

var crew_only := false
var _voyage: Voyage
var _items: VBoxContainer
var _heading: Label


func _ready() -> void:
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 21)
	_heading.text = "Найм экипажа" if crew_only else "Модули и вооружение"
	add_child(_heading)
	_items = VBoxContainer.new()
	add_child(_items)


func present(voyage: Voyage) -> void:
	_voyage = voyage
	for item in _items.get_children():
		_items.remove_child(item)
		item.queue_free()
	if crew_only:
		_crew_offers(voyage.galaxy, voyage.current_system)
	else:
		_equipment_offers(voyage.galaxy, voyage.current_system)


func _crew_offers(world: Voyage.Galaxy, sector: int) -> void:
	var candidates := world.recruits(sector, Voyage.DeckSimulation.SPECIALTIES.size())
	for candidate in candidates:
		var specialty: String = Voyage.DeckSimulation.SPECIALTIES[candidate.role].role
		var rank: String = ["Стажёр", "Специалист", "Ветеран"][candidate.rank]
		var button := _button("Нанять %s · %s · %s · %d \uE000" % [candidate.name, specialty, rank, candidate.price],
			recruit_hired.emit.bind(candidate.id))
		button.disabled = world.credits < candidate.price or not _voyage.deck.available_berth()
		_items.add_child(button)
	if candidates.is_empty():
		var empty := Label.new()
		empty.text = "Свободных кандидатов на станции нет."
		_items.add_child(empty)


func _equipment_offers(world: Voyage.Galaxy, sector: int) -> void:
	var titles := {"thrusters": "Маневровые сопла", "reactor": "Реактор", "shield": "Генератор щита"}
	var stock := world.module_stock(sector)
	for key in stock:
		var level: int = world.refits[key]
		var price := (level + 1) * 90
		var line := "%s · установлен %d · в продаже до %d" % [titles[key], level, stock[key]]
		if level < stock[key]:
			line += " · %d \uE000" % price
		var button := _button(line, refit_bought.emit.bind(key))
		button.disabled = world.credits < price or level >= stock[key]
		_items.add_child(button)
	var weapons := world.weapons_for_sale(sector)
	for profile in world.weapon_stock:
		if profile not in weapons:
			weapons.append(profile)
	for profile in weapons:
		if profile < 0 or profile >= Voyage.TEST_WEAPONS.size():
			continue
		var price: int = maxi(85, Voyage.Catalog.price(profile))
		var owned := profile in world.weapon_stock
		var option := "Установить" if owned else "Купить и установить · %d \uE000" % price
		var button := _button("%s · %s" % [Voyage.TEST_WEAPONS[profile].title,
			"установлено" if world.fitted_weapon == profile and world.fitted_relic < 0 else option], weapon_fitted.emit.bind(profile))
		button.disabled = world.fitted_weapon == profile and world.fitted_relic < 0 or not owned and world.credits < price
		button.tooltip_text = Voyage.TEST_WEAPONS[profile].description
		button.icon = Voyage.TEST_WEAPONS[profile].icon
		_items.add_child(button)

	if world.derelict.stage == Voyage.Galaxy.CloakedDerelict.Stage.CLAIMED:
		var archo := _button("Архолазер", archo_fitted.emit)
		archo.disabled = world.fitted_weapon == Voyage.ARCHO_INDEX and world.fitted_relic < 0
		archo.icon = Voyage.Catalog.ARCHO.icon
		archo.tooltip_text = Voyage.Catalog.ARCHO.description
		_items.add_child(archo)

	if world.expeditions.restored:
		for index in Voyage.Relics.TITLES.size():
			var button := _button("%s · %d Э" % [Voyage.Relics.TITLES[index], int(Voyage.Relics.ENERGY[index])],
				relic_fitted.emit.bind(index))
			button.disabled = index == world.fitted_relic
			_items.add_child(button)


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 36
	button.pressed.connect(action)
	return button
