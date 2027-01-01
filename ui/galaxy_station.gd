extends PanelContainer

signal dismissed
signal service_requested(service: int)
signal delivery_turned_in
signal delivery_cancelled
signal expedition_resolved(site: int, choice: int)
signal scientist_consulted
signal fleet_hired(option: int)
signal market_opened
signal good_traded(kind: int, buying: bool)

const Voyage = preload("res://flight/voyage_state.gd")
const Galaxy = Voyage.Galaxy
const DerelictEncounter = preload("res://ui/derelict_encounter.gd")
const StationShop = preload("res://ui/station_shop.gd")
const SERVICE_NAMES := ["Заправка", "Ремонт", "Лечение"]

var _voyage: Voyage
var station_mode := false
var expedition_site := -1
var derelict_mode := false
var _derelict_tab: ScrollContainer
var _derelict: DerelictEncounter
var _diagnosis: Button
var _lab_status: Label
var _lab_button: Button
var _lab_action := ""
var _expedition: VBoxContainer
var _expedition_text: Label
var _expedition_choices: Array[Button] = []
var _research_log: Label
var _consult: Button
var _journal: VBoxContainer
var _journal_tab: ScrollContainer
var _expedition_tab: ScrollContainer
var _journal_jobs: VBoxContainer
var _journal_sort := 0
var _journal_kind := -1
var _orders_tab: ScrollContainer
var _quest_history: CheckButton
var _orders_history: CheckButton
var _turn_in: Button
var _cancel_delivery: Button
var _heading: Label
var _status: Label
var _tabs: TabContainer
var _dock: VBoxContainer
var _specialty: Label
var _buttons: Array[Button] = []
var _services_tab: ScrollContainer
var _market_tab: ScrollContainer
var _contracts_tab: ScrollContainer
var _contracts: VBoxContainer
var _expanded_contracts: Dictionary[int, bool] = {}
var _crew_shop: StationShop
var _gear_shop: StationShop
var _station_news: Label
var _fleet_buttons: Array[Button] = []
var _trade: VBoxContainer
var _trade_rows: Array[Dictionary] = []
var _sample_row: HBoxContainer
var _sample_description: Label
var _sample_sale: Button
var _news: RichTextLabel
var _diplomacy: RichTextLabel
var _diplomatic_state := ""


func _ready() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	add_child(rows)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 25)
	rows.add_child(_heading)
	_status = Label.new()
	rows.add_child(_status)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_tabs)
	_build_journal()
	_build_expedition()
	_derelict = DerelictEncounter.new()
	_derelict_tab = _add_scroll_tab("Корабль", _derelict)
	_build_trade()
	_build_services()
	_build_fleet()
	_contracts = VBoxContainer.new()
	_contracts_tab = _add_scroll_tab("Доска заказов", _contracts)
	_news = RichTextLabel.new()
	_news.name = "Новости"
	_news.custom_minimum_size.y = 220
	_tabs.add_child(_news)
	_diplomacy = RichTextLabel.new()
	_diplomacy.name = "Дипломатия"
	_tabs.add_child(_diplomacy)
	var back := _button("Закрыть", dismissed.emit)
	rows.add_child(back)


func _add_scroll_tab(title: String, content: VBoxContainer) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_tabs.add_child(scroll)
	return scroll


func _build_journal() -> void:
	_journal = VBoxContainer.new()
	_journal_tab = _add_scroll_tab("Квесты", _journal)
	_quest_history = CheckButton.new()
	_quest_history.text = "Показать завершённые"
	_quest_history.toggled.connect(func(_value: bool) -> void: _present_journal(_voyage.galaxy))
	_journal.add_child(_quest_history)
	_research_log = Label.new()
	_research_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_journal.add_child(_research_log)

	var orders := VBoxContainer.new()
	_orders_tab = _add_scroll_tab("Заказы", orders)
	var filters := HBoxContainer.new()
	orders.add_child(filters)
	_journal_filter(filters, ["По статусу", "Сначала ценные", "Ближайшие"], func(index: int) -> void: _journal_sort = index)
	var types: Array = ["Все типы"]
	types.append_array(Galaxy.CONTRACT_TITLES)
	_journal_filter(filters, types, func(index: int) -> void: _journal_kind = index - 1)
	_orders_history = CheckButton.new()
	_orders_history.text = "Показать завершённые"
	_orders_history.toggled.connect(func(_value: bool) -> void: _present_journal_contracts())
	orders.add_child(_orders_history)
	_journal_jobs = VBoxContainer.new()
	orders.add_child(_journal_jobs)
	_turn_in = _button("Сдать груз", delivery_turned_in.emit)
	orders.add_child(_turn_in)
	_cancel_delivery = _button("Отказаться от доставки", delivery_cancelled.emit)
	orders.add_child(_cancel_delivery)


func _journal_filter(parent: HBoxContainer, labels: Array, selected: Callable) -> void:
	var filter := OptionButton.new()
	filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label: String in labels:
		filter.add_item(label)
	filter.item_selected.connect(func(index: int) -> void:
		selected.call(index)
		_present_journal_contracts())
	parent.add_child(filter)


func _build_expedition() -> void:
	_expedition = VBoxContainer.new()
	_expedition_tab = _add_scroll_tab("Обследование", _expedition)
	_expedition_text = Label.new()
	_expedition_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_expedition.add_child(_expedition_text)


func _build_services() -> void:
	_dock = VBoxContainer.new()
	_services_tab = _add_scroll_tab("Услуги", _dock)
	_diagnosis = _button("Передать повреждённое оружие учёным", func() -> void: _voyage.deliver_derelict_weapon())
	_dock.add_child(_diagnosis)
	_lab_status = Label.new()
	_lab_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock.add_child(_lab_status)
	_lab_button = _button("", func() -> void: _voyage.continue_derelict_order(_lab_action))
	_dock.add_child(_lab_button)
	_consult = _button("Получить консультацию учёного", scientist_consulted.emit)
	_dock.add_child(_consult)
	_specialty = Label.new()
	_dock.add_child(_specialty)
	for index in SERVICE_NAMES.size():
		var button := _button("", service_requested.emit.bind(index))
		_dock.add_child(button)
		_buttons.append(button)
	_dock.add_child(HSeparator.new())


func _build_fleet() -> void:
	_section_heading(_dock, "Флот")
	for index in Voyage.FLEET_PRICES.size():
		var title: String = ["Нанять эскорт · 240 \uE000", "Нанять флот вторжения · 4500 \uE000",
			"Запросить имперский флот"][index]
		var button := _button(title, fleet_hired.emit.bind(index))
		_dock.add_child(button)
		_fleet_buttons.append(button)
	_dock.add_child(HSeparator.new())
	_section_heading(_dock, "Новости")
	_station_news = Label.new()
	_station_news.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock.add_child(_station_news)


func _build_trade() -> void:
	_trade = VBoxContainer.new()
	_market_tab = _add_scroll_tab("Рынок", _trade)
	_trade.add_child(_button("Открыть биржу", market_opened.emit))
	_crew_shop = StationShop.new()
	_crew_shop.crew_only = true
	_crew_shop.recruit_hired.connect(func(id: int) -> void: _voyage.hire_galaxy_recruit(id))
	_trade.add_child(_crew_shop)
	_trade.add_child(HSeparator.new())
	_gear_shop = StationShop.new()
	_gear_shop.refit_bought.connect(func(key: String) -> void: _voyage.buy_galaxy_refit(key))
	_gear_shop.weapon_fitted.connect(func(index: int) -> void: _voyage.fit_galaxy_weapon(index))
	_gear_shop.archo_fitted.connect(func() -> void: _voyage.fit_galaxy_archo())
	_gear_shop.relic_fitted.connect(func(index: int) -> void: _voyage.fit_relic(index))
	_trade.add_child(_gear_shop)
	_trade.add_child(HSeparator.new())
	_section_heading(_trade, "Товары")
	for kind in Galaxy.Economy.GOODS.size():
		var row := HBoxContainer.new()
		_trade.add_child(row)
		var description := Label.new()
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(description)
		var buy := _button("Купить", good_traded.emit.bind(kind, true))
		row.add_child(buy)
		var sell := _button("Продать", good_traded.emit.bind(kind, false))
		row.add_child(sell)
		_trade_rows.append({"description": description, "buy": buy, "sell": sell})
	_sample_row = HBoxContainer.new()
	_trade.add_child(_sample_row)
	_sample_description = Label.new()
	_sample_description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sample_row.add_child(_sample_description)
	_sample_sale = _button("", func() -> void: _voyage.sell_metal_samples())
	_sample_row.add_child(_sample_sale)


func open(voyage: Voyage, at_station: bool, site := -1, derelict := false) -> void:
	_expanded_contracts.clear()
	station_mode = at_station
	expedition_site = site
	derelict_mode = derelict
	_quest_history.set_pressed_no_signal(false)
	_orders_history.set_pressed_no_signal(false)
	present(voyage)
	if derelict_mode:
		_derelict.open(voyage)
		_tabs.current_tab = _derelict_tab.get_index()
	elif expedition_site >= 0:
		_tabs.current_tab = _expedition_tab.get_index()
	else:
		_tabs.current_tab = _services_tab.get_index() if station_mode else _journal_tab.get_index()
	show()


func present(voyage: Voyage) -> void:
	_voyage = voyage
	var world := voyage.galaxy
	var sector := voyage.current_system
	var star := voyage.system_data(sector)
	var owner: int = star.owner
	var station := station_mode and voyage.station_access()
	_heading.text = "Станция «%s»" % star.station if station else "Журнал свободного полёта"
	var standing := ""
	if owner >= 0:
		standing = " · %s (%+d)" % [Galaxy.STANDING_NAMES[world.standing(owner)], world.reputation.get(owner, 0)]
	_status.text = "%s%s · %d \uE000" % [world.control_name(sector), standing, world.credits]
	var journal := not station_mode and expedition_site < 0 and not derelict_mode
	_tabs.set_tab_hidden(_journal_tab.get_index(), not journal)
	_tabs.set_tab_hidden(_orders_tab.get_index(), not journal)
	_tabs.set_tab_hidden(_expedition_tab.get_index(), expedition_site < 0)
	_tabs.set_tab_hidden(_derelict_tab.get_index(), not derelict_mode)
	_tabs.set_tab_hidden(_diplomacy.get_index(), derelict_mode)
	if derelict_mode:
		_heading.text = Galaxy.CloakedDerelict.TITLE
	if expedition_site >= 0:
		_present_expedition(world.expeditions)
	_tabs.set_tab_hidden(_services_tab.get_index(), not station)
	_tabs.set_tab_hidden(_contracts_tab.get_index(), not station)
	if station:
		for index in _fleet_buttons.size():
			var blocker := _voyage.fleet_hire_blocker(index)
			_fleet_buttons[index].disabled = not blocker.is_empty()
			_fleet_buttons[index].tooltip_text = blocker
	_present_services(owner, station)
	_present_market(world, sector, station)
	_diagnosis.visible = station and _voyage.can_deliver_derelict_weapon()
	var lab := _voyage.derelict_lab_action() if station else {}
	_lab_action = lab.get("action", "")
	_lab_status.visible = not lab.is_empty()
	_lab_status.text = lab.get("text", "")
	_lab_button.visible = not _lab_action.is_empty()
	_lab_button.text = lab.get("button", {"resume": "Возобновить диагностику", "supplies": "Забрать образцы"}.get(_lab_action, ""))
	_lab_button.disabled = not lab.get("enabled", true)
	_consult.visible = station and _voyage.can_consult_scientist()
	if journal:
		_present_journal(world)
		_present_journal_contracts()
	if _tabs.current_tab == _diplomacy.get_index():
		_present_diplomacy(world)
	if station:
		_present_contracts()


func _present_diplomacy(world: Galaxy) -> void:
	var politics := world.politics
	var lines := PackedStringArray(["Отношения держав"])
	for pair in politics.relations:
		var score := politics.relations[pair]
		lines.append("%s / %s · %s (%+d)" % [
			Galaxy.EMPIRES[pair.x], Galaxy.EMPIRES[pair.y], politics.relation_label(score), score])
	if not politics.campaigns.is_empty():
		lines.append("\nВоенные операции")
		for target in politics.campaigns:
			var operation := politics.campaigns[target]
			lines.append("%s → %s · %d кораблей · прибытие в день %d" % [
				Galaxy.EMPIRES[operation.actor], world.systems[target].name, operation.ships, operation.arrival])
	if not politics.news.is_empty():
		lines.append("\nХроника")
		lines.append_array(politics.news)
	var updated := "\n".join(lines)
	if updated != _diplomatic_state:
		_diplomatic_state = updated
		_diplomacy.text = updated


func _present_expedition(story: Galaxy.Expeditions) -> void:
	var site := expedition_site
	var definition := story.definition(site)
	_heading.text = definition.title
	var result: int = story.results.get(site, -1)
	var options: Array = definition.choices
	_expedition_text.text = definition.intro if result < 0 else options[result].outcome
	while _expedition_choices.size() < options.size():
		var index := _expedition_choices.size()
		var button := _button("", func() -> void: expedition_resolved.emit(expedition_site, index))
		_expedition.add_child(button)
		_expedition_choices.append(button)
	for index in _expedition_choices.size():
		var button := _expedition_choices[index]
		button.visible = index < options.size() and story.choice_available(site, options[index])
		if button.visible:
			var blocker := _voyage.expedition_choice_blocker(site, index)
			button.text = options[index].label
			button.disabled = not blocker.is_empty()
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.tooltip_text = blocker


func _present_journal(world: Galaxy) -> void:
	var story := world.expeditions
	var entries := PackedStringArray()
	var derelict := world.derelict
	if derelict.stage != Galaxy.CloakedDerelict.Stage.UNKNOWN and (not derelict.finished() or _quest_history.button_pressed):
		entries.append("%s · %s\n%s" % [Galaxy.CloakedDerelict.TITLE, _voyage.system_data(derelict.system).name, derelict.summary()])
		if derelict.stage == Galaxy.CloakedDerelict.Stage.DELIVER_WEAPON:
			var labs := PackedStringArray()
			for system in world.quest_labs():
				if not world.station_destroyed(system):
					labs.append(_voyage.system_data(system).station)
			if not labs.is_empty():
				entries.append("Станции с учёными: %s." % ", ".join(labs))
		var lab := world.quest_lab()
		if derelict.stage in [Galaxy.CloakedDerelict.Stage.DIAGNOSIS, Galaxy.CloakedDerelict.Stage.OFFER,
				Galaxy.CloakedDerelict.Stage.MATERIALS, Galaxy.CloakedDerelict.Stage.REPAIR, Galaxy.CloakedDerelict.Stage.READY] and lab >= 0:
			entries.append("Лаборатория · %s · %s" % [world.systems[lab].name, world.systems[lab].station])
		if derelict.supply_sector >= 0:
			var supply := world.systems[derelict.supply_sector]
			entries.append("Образцы · %s · %s" % [supply.name, supply.station])
	if story.results.has(Galaxy.Expeditions.Site.DEVICE) and not story.restored:
		for system in story.labs:
			if system not in story.consultants:
				entries.append("Нужна консультация учёного · %s" % _voyage.system_data(system).station)
	if _quest_history.button_pressed:
		for site in story.results:
			var system := _voyage.system_data(story.sites[site])
			entries.append("%s · %s · изучено" % [story.title(site), system.name])
		for finding: String in story.research.values():
			entries.append("Исследование · %s" % finding)
	_research_log.text = "\n\n".join(entries) if not entries.is_empty() else "Нет квестов."
	_turn_in.visible = _voyage.can_turn_in_delivery()
	_cancel_delivery.visible = not world.delivery.is_empty() and not _turn_in.visible
	_cancel_delivery.disabled = not _voyage.galaxy_save_blocker().is_empty()


func _present_journal_contracts() -> void:
	for child in _journal_jobs.get_children():
		_journal_jobs.remove_child(child)
		child.queue_free()
	var jobs := _voyage.journal_contracts()
	var reachable := {}
	if _journal_sort == 2:
		for job in jobs:
			if not reachable.has(job.target):
				var route := _voyage.galaxy.itinerary(_voyage.current_system, job.target)
				reachable[job.target] = route.size()
	jobs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if _journal_sort == 1 and a.reward != b.reward:
			return a.reward > b.reward
		if _journal_sort == 2 and reachable[a.target] != reachable[b.target]:
			return reachable[a.target] < reachable[b.target]
		return not a.has("finished_day") and b.has("finished_day"))
	for job in jobs:
		var finished := job.has("finished_day")
		if _journal_kind >= 0 and job.kind != _journal_kind:
			continue
		if finished and not _orders_history.button_pressed:
			continue
		var issue := _voyage.system_data(job.source)
		var destination := _voyage.system_data(job.target)
		var item := Label.new()
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.text = "%s · %s · %d \uE000 · %s\nВыдано на станции «%s»" % [
			Galaxy.CONTRACT_TITLES[job.kind], job.result, job.reward, destination.name, issue.station]
		if job.kind == Galaxy.Contract.DELIVERY:
			item.text += " · Пункт сдачи: «%s»" % destination.station
			if _voyage.galaxy.station_destroyed(job.target):
				item.text += " уничтожена"
		_journal_jobs.add_child(item)
		if not finished and job.get("ready", false) and job.source == _voyage.current_system and _voyage.station_access():
			_journal_jobs.add_child(_button("Сдать заказ", _voyage.interact_with_contract.bind(job.kind)))
		_journal_jobs.add_child(HSeparator.new())
	if _journal_jobs.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "Нет заказов."
		_journal_jobs.add_child(empty)


func _present_services(owner: int, station: bool) -> void:
	_specialty.text = Galaxy.SPECIALTIES[owner % Galaxy.SPECIALTIES.size()] if owner >= 0 else ""
	_specialty.visible = station and owner >= 0
	for index in _buttons.size():
		var button := _buttons[index]
		button.visible = station
		if not station:
			continue
		var quote := _voyage.station_quote(index)
		button.disabled = quote.y <= 0
		if quote.x == 0:
			button.text = "%s · не требуется" % SERVICE_NAMES[index]
		elif quote.y == 0:
			button.text = "%s · недостаточно кредитов" % SERVICE_NAMES[index]
		else:
			var price := "%d \uE000" % (quote.y * quote.z) if quote.z > 0 else "бесплатно"
			button.text = "%s · %s · %s" % [SERVICE_NAMES[index],
				"полностью" if quote.x == quote.y else "частично (%d/%d)" % [quote.y, quote.x], price]


func _present_contracts() -> void:
	for child in _contracts.get_children():
		_contracts.remove_child(child)
		child.queue_free()
	var jobs := _voyage.station_contracts()
	if jobs.is_empty():
		_section_heading(_contracts, "На станции сейчас нет доступных заказов.")
	for job in jobs:
		var kind: int = job.kind
		var target := _voyage.system_data(job.target)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_contracts.add_child(row)
		for value: String in [Galaxy.CONTRACT_TITLES[kind], target.name, "%d \uE000" % job.reward]:
			var cell := Label.new()
			cell.text = value
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(cell)
		var detail := _button("Подробности", Callable())
		detail.toggle_mode = true
		detail.button_pressed = _expanded_contracts.get(kind, false)
		row.add_child(detail)
		var action := "Взять заказ"
		if job.ready:
			action = "Сдать груз" if kind == Galaxy.Contract.DELIVERY else "Сдать заказ"
		row.add_child(_button(action, _voyage.interact_with_contract.bind(kind)))
		var description := Label.new()
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.text = [
			"Доставьте груз на станцию «%s» и сдайте его по прибытии." % target.station,
			"Войдите в систему %s, найдите торговый транспорт и прикройте его до завершения перелёта." % target.name,
			"Обезвредьте оба пиратских корабля в системе %s." % target.name,
			"Подойдите к системе %s на расстояние прыжка. Включите сканер секторов в борткомпьютере и наведите курсор на систему на карте." % target.name,
		][kind]
		if kind != Galaxy.Contract.DELIVERY:
			description.text += " Отчитайтесь на станции «%s»." % _voyage.system_data(job.source).station
		description.visible = detail.button_pressed
		detail.toggled.connect(func(expanded: bool) -> void:
			_expanded_contracts[kind] = expanded
			description.visible = expanded)
		_contracts.add_child(description)
		_contracts.add_child(HSeparator.new())


func _section_heading(parent: VBoxContainer, title: String) -> void:
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 21)
	parent.add_child(heading)


func _present_market(world: Galaxy, sector: int, station: bool) -> void:
	var market := world.economy
	_tabs.set_tab_hidden(_market_tab.get_index(), not station)
	_sample_row.visible = station and market.metal_samples > 0
	_sample_description.text = "Образцы редких металлов · %d" % market.metal_samples
	var sellable := _voyage.sellable_metal_samples()
	_sample_sale.disabled = sellable == 0
	_sample_sale.text = "Для заказа учёных" if sellable == 0 else "Продать за %d \uE000" % (sellable * Galaxy.Economy.METAL_SAMPLE_PRICE)
	_tabs.set_tab_hidden(_news.get_index(), station or expedition_site >= 0 or not _voyage.station_access() and not _voyage.computer.enabled("news"))
	if station:
		_crew_shop.present(_voyage)
		_gear_shop.present(_voyage)
		for kind in _trade_rows.size():
			var row := _trade_rows[kind]
			var count: int = market.inventories[sector][kind]
			var price := market.unit_price(sector, kind)
			row.description.text = "%s · запас %d · в трюме %d" % [Galaxy.Economy.GOODS[kind], count, market.cargo[kind]]
			row.buy.text = "Купить %d \uE000" % price
			row.sell.text = "Продать %d \uE000" % maxi(1, price - 2)
			row.buy.disabled = world.credits < price or count == 0 or market.cargo_used() >= Galaxy.Economy.CARGO_LIMIT
			row.sell.disabled = market.cargo[kind] == 0
	_news.text = "\n\n".join(market.news) if not market.news.is_empty() else "На этот день новостей нет."
	_station_news.text = _news.text


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 33
	if action.is_valid():
		button.pressed.connect(action)
	return button
