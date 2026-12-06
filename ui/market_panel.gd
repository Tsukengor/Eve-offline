extends PanelContainer

const Voyage = preload("res://flight/voyage_state.gd")
const Chart = preload("res://ui/market_chart.gd")

signal dismissed
signal order_placed(index: int, buying: bool)

var _voyage: Voyage
var _chart: Chart
var _entries: VBoxContainer
var _symbol: Label
var _balance: Label
var _position: Label
var _buy: Button
var _sell: Button
var _selected := 0
var _rows: Array[Dictionary] = []


func _ready() -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var heading := _label("Галактическая биржа", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_balance = _label("", 16)
	header.add_child(_balance)
	header.add_child(_button("Закрыть", dismissed.emit))
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	layout.add_child(content)
	var watch := VBoxContainer.new()
	watch.custom_minimum_size.x = 280
	content.add_child(watch)
	watch.add_child(_label("ТИКЕР / СЕКТОР", 12))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	watch.add_child(scroll)
	_entries = VBoxContainer.new()
	_entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_entries)
	var viewport := VBoxContainer.new()
	viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(viewport)
	var toolbar := HBoxContainer.new()
	viewport.add_child(toolbar)
	_symbol = _label("", 18)
	_symbol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_symbol)
	var period := OptionButton.new()
	for days in [7, 30, 90, 240]:
		period.add_item("%d дн." % days, days)
	period.select(1)
	period.item_selected.connect(func(index: int) -> void:
		_chart.days = period.get_item_id(index)
		_chart.queue_redraw())
	toolbar.add_child(period)
	var unit := OptionButton.new()
	unit.add_item("Цена")
	unit.add_item("%")
	unit.item_selected.connect(func(index: int) -> void:
		_chart.percent = index == 1
		_chart.queue_redraw())
	toolbar.add_child(unit)
	_chart = Chart.new()
	viewport.add_child(_chart)
	var trade := HBoxContainer.new()
	viewport.add_child(trade)
	_position = _label("", 15)
	_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade.add_child(_position)
	_buy = _button("Купить", func() -> void: order_placed.emit(_selected, true))
	_sell = _button("Продать", func() -> void: order_placed.emit(_selected, false))
	trade.add_child(_buy)
	trade.add_child(_sell)


func present(voyage: Voyage) -> void:
	_voyage = voyage
	var world := voyage.galaxy
	var market := world.economy
	if market.companies.size() != _rows.size():
		_build_rows(market.companies)
	_balance.text = "%d \uE000" % world.credits
	_selected = clampi(_selected, 0, market.companies.size() - 1)
	for index in _rows.size():
		var company := market.companies[index]
		var row := _rows[index]
		row.track.set_pressed_no_signal(index in market.tracked)
		row.quote.set_pressed_no_signal(index == _selected)
		row.quote.text = "%s   %d \uE000  %+d\n%s" % [company.ticker, company.price, company.trend, company.sector]
		var tick := Color("#6de1a9") if company.trend > 0 else (Color("#ff8b97") if company.trend < 0 else Color("#d5e5f3"))
		row.quote.add_theme_color_override("font_color", tick)
		row.quote.tooltip_text = company.title
	_chart.exchange = market
	_chart.day = world.day
	_chart.queue_redraw()
	_refresh_order()


func _build_rows(companies: Array[Dictionary]) -> void:
	for child in _entries.get_children():
		_entries.remove_child(child)
		child.queue_free()
	_rows.clear()
	for index in companies.size():
		var row := HBoxContainer.new()
		_entries.add_child(row)
		var check := CheckBox.new()
		check.modulate = Chart.PALETTE[index % Chart.PALETTE.size()]
		check.tooltip_text = "Отслеживать на графике"
		check.toggled.connect(_track.bind(index))
		row.add_child(check)
		var quote := _button("", _select.bind(index))
		quote.toggle_mode = true
		quote.alignment = HORIZONTAL_ALIGNMENT_LEFT
		quote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(quote)
		_rows.append({"track": check, "quote": quote})


func _track(enabled: bool, index: int) -> void:
	_voyage.galaxy.economy.set_tracking(index, enabled)
	_chart.queue_redraw()


func _select(index: int) -> void:
	_selected = index
	present(_voyage)


func _refresh_order() -> void:
	var world := _voyage.galaxy
	var company := world.economy.companies[_selected]
	var owned: int = world.economy.shares.get(_selected, 0)
	_symbol.text = "%s · %s" % [company.ticker, company.title]
	_position.text = "В портфеле %d из %d · %d \uE000" % [owned, company.issued, owned * company.price]
	_buy.text = "Купить · %d \uE000" % company.price
	_sell.text = "Продать · %d \uE000" % maxi(1, company.price - 1)
	var can_trade := _voyage.galaxy_save_blocker().is_empty()
	_buy.disabled = not can_trade or company.price > world.credits or owned >= company.issued
	_sell.disabled = not can_trade or owned == 0


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 34
	button.pressed.connect(callback)
	return button
