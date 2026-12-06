extends Control

const Settings = preload("res://ui/game_settings.gd")
@onready var _settings: Settings = get_node("/root/GameSettings")

const Run = preload("res://flight/run.gd")
const Galaxy = preload("res://flight/galaxy.gd")
const RUN := preload("res://flight/run.tscn")
const SHIP := preload("res://assets/flight/rescue_ship.png")
const STARS := preload("res://assets/flight/starfield.png")
const INK := Color("#e3edf6")
const MINT := Color("#78ead0")
const DIM := Color("#a1b4c9")

var _panel: VBoxContainer
var _binding_buttons: Dictionary = {}
var _capturing := ""
var _status: Label
var _remove_updates: Button
var _page := "main"
var settings_only := false
signal settings_closed
signal settings_escaped


func _ready() -> void:
	if settings_only:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_show_settings()
	else:
		get_tree().paused = false
		_remove_updates = _menu_button(self, "Удалить обновления", _confirm_remove_updates, Vector2(214, 36))
		_remove_updates.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_remove_updates.offset_left = -281
		_remove_updates.offset_top = -50
		_remove_updates.offset_right = -67
		_remove_updates.offset_bottom = -14
		_show_main()


func _draw() -> void:
	draw_texture_rect(STARS, Rect2(Vector2.ZERO, size), false, Color("#526e8d"))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.06, 0.10, 0.60))
	if is_instance_valid(_panel):
		var bounds := Rect2(_panel.position - Vector2(18, 14), _panel.size + Vector2(36, 28))
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(0.045, 0.090, 0.145, 0.88)
		plate.border_color = Color("#365674")
		plate.set_border_width_all(1)
		plate.set_corner_radius_all(8)
		draw_style_box(plate, bounds)
	if _page in ["main", "campaign"]:
		var center := size * Vector2(0.71, 0.53)
		var accent := Color("#344b63")
		draw_circle(center, 148, accent, false, 1, true)
		draw_circle(center, 198, Color(accent, 0.6), false, 1, true)
		draw_line(center - Vector2(216, 0), center + Vector2(216, 0), accent)
		draw_line(center - Vector2(0, 216), center + Vector2(0, 216), accent)
		var texture_size := SHIP.get_size()
		var extent := texture_size / maxf(texture_size.x, texture_size.y) * 282.0
		draw_set_transform(center, PI * 0.28)
		draw_texture_rect(SHIP, Rect2(-extent / 2.0, extent), false)
		draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(66, size.y - 56), Vector2(size.x - 66, size.y - 56), Color("#31465a"))


func _new_panel(page: String, title: String, width := 385.0) -> void:
	_page = page
	if is_instance_valid(_remove_updates):
		_remove_updates.visible = page == "main"
		_remove_updates.disabled = not get_node("/root/AppUpdater").can_remove_downloads()
	_capturing = ""
	_binding_buttons.clear()
	if is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
	_panel = VBoxContainer.new()
	_panel.position = Vector2(66, 85)
	_panel.size.x = width
	_panel.add_theme_constant_override("separation", 9)
	add_child(_panel)
	_panel.resized.connect(queue_redraw)
	_panel.add_child(_text(title, 44, INK))
	queue_redraw()


func _show_main() -> void:
	_new_panel("main", "Eve Offline")
	_menu_button(_panel, "Кампания", _show_campaign)
	_menu_button(_panel, "Приключение", _show_adventure)
	_menu_button(_panel, "Свободный полёт", _show_galaxy)
	_menu_button(_panel, "Обучение", _start.bind(Run.Session.TRAINING))
	_menu_button(_panel, "Полигон", _start.bind(Run.Session.ARENA))
	_menu_button(_panel, "Настройки", _show_settings)
	_menu_button(_panel, "Выход", get_tree().quit)


func _confirm_remove_updates() -> void:
	var updater := get_node("/root/AppUpdater")
	var dialog := ConfirmationDialog.new()
	dialog.title = "Удалить обновления"
	dialog.dialog_text = "Удалить сохранённые копии обновлений? Запущенная версия и сохранения игры будут сохранены."
	dialog.ok_button_text = "Удалить"
	dialog.cancel_button_text = "Отмена"
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(func() -> void:
		var removed: bool = updater.remove_downloads()
		_remove_updates.disabled = not updater.can_remove_downloads()
		dialog.queue_free()
		var result := AcceptDialog.new()
		result.title = "Обновления"
		result.dialog_text = "Сохранённые обновления удалены." if removed else "Часть файлов обновлений удалить не удалось."
		result.confirmed.connect(result.queue_free)
		add_child(result)
		result.popup_centered())
	add_child(dialog)
	dialog.popup_centered()


func _show_campaign() -> void:
	_new_panel("campaign", "Кампания", 480.0)
	_menu_button(_panel, "Спасение станции «Каскад»", _start.bind(Run.Session.CAMPAIGN))
	_menu_button(_panel, "Назад", _show_main)


func _show_adventure() -> void:
	_new_panel("adventure", "Приключение", 460.0)
	var saved := FileAccess.file_exists(Run.Voyage.Adventure.SAVE_PATH)
	var resume := _menu_button(_panel, "Продолжить", _start.bind(Run.Session.ADVENTURE, true))
	resume.disabled = not saved
	var begin := _confirm_new_adventure if saved else _start.bind(Run.Session.ADVENTURE)
	_menu_button(_panel, "Новый рейс", begin)
	_menu_button(_panel, "Назад", _show_main)


func _confirm_new_adventure() -> void:
	_new_panel("adventure_reset", "Новый рейс", 490.0)
	_panel.add_child(_text("Новый рейс заменит сохранение приключения.", 17, DIM))
	_menu_button(_panel, "Начать новый рейс", _start.bind(Run.Session.ADVENTURE))
	_menu_button(_panel, "Назад", _show_adventure)


func _show_galaxy() -> void:
	_new_panel("galaxy", "Свободный полёт", 720.0)
	_menu_button(_panel, "Новая партия", _setup_galaxy, Vector2(200, 42))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 312
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	var saves := Galaxy.slots()
	if saves.is_empty():
		entries.add_child(_text("Сохранений пока нет.", 17, DIM))
	for saved in saves:
		var button := _menu_button(entries, Galaxy.slot_label(saved), _start_galaxy.bind(saved), Vector2(200, 40))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = button.text
	_menu_button(_panel, "Назад", _show_main, Vector2(200, 42))


func _setup_galaxy() -> void:
	_new_panel("galaxy_setup", "Новая галактика", 514.0)
	var title := LineEdit.new()
	title.placeholder_text = "Пограничный рейс"
	title.max_length = 40
	_galaxy_setting("Название партии", title)
	var seed_field := LineEdit.new()
	seed_field.placeholder_text = "Случайный, если оставить пустым"
	seed_field.max_length = 64
	_galaxy_setting("Сид", seed_field)
	var stars := SpinBox.new()
	stars.min_value = Galaxy.MIN_SYSTEMS
	stars.max_value = Galaxy.MAX_SYSTEMS
	stars.value = Galaxy.DEFAULT_SYSTEMS
	_galaxy_setting("Звёздных систем", stars)
	var empires := SpinBox.new()
	empires.min_value = 2
	empires.max_value = Galaxy.MAX_EMPIRES
	empires.value = Galaxy.DEFAULT_EMPIRES
	_galaxy_setting("Империй", empires)
	var form := OptionButton.new()
	for name in Galaxy.FORM_NAMES:
		form.add_item(name)
	_galaxy_setting("Форма галактики", form)
	_menu_button(_panel, "Начать полёт", func() -> void:
		stars.apply()
		empires.apply()
		var world := Galaxy.new()
		world.generate(seed_field.text, int(stars.value), int(empires.value), form.selected, title.text)
		_start_galaxy({}, world)
	)
	_menu_button(_panel, "Назад", _show_galaxy, Vector2(200, 42))


func _galaxy_setting(title: String, input: Control) -> void:
	var row := HBoxContainer.new()
	_panel.add_child(row)
	var label := _text(title, 18, INK)
	label.custom_minimum_size.x = 174
	row.add_child(label)
	input.custom_minimum_size.y = 38
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)


func _start_galaxy(saved: Dictionary, world: Galaxy = null) -> void:
	var game: Run = RUN.instantiate()
	game.session = Run.Session.GALAXY
	if world == null:
		world = Galaxy.new()
		world.restore_world(saved)
	game.galaxy_world = world
	game.galaxy_ship = saved.get("ship", {})
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	queue_free()


func _show_settings() -> void:
	_new_panel("settings", "Настройки", 970.0)
	var rows := HBoxContainer.new()
	rows.add_theme_constant_override("separation", 30)
	_panel.add_child(rows)
	var keyboard := VBoxContainer.new()
	keyboard.custom_minimum_size.x = 490
	rows.add_child(keyboard)
	keyboard.add_child(_text("Клавиатура и мышь", 24, MINT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(490, 335)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	keyboard.add_child(scroll)
	var bindings := VBoxContainer.new()
	bindings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(bindings)
	for action in Settings.LABELS:
		var row := HBoxContainer.new()
		bindings.add_child(row)
		var label := _text(Settings.LABELS[action], 16, INK)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_binding_buttons[action] = _menu_button(row, _settings.key_label(action), _capture.bind(action), Vector2(118, 36))
	_menu_button(keyboard, "Сбросить клавиши", _reset_keys, Vector2(100, 38))
	var sound := VBoxContainer.new()
	sound.custom_minimum_size.x = 340
	sound.add_theme_constant_override("separation", 11)
	rows.add_child(sound)
	sound.add_child(_text("Звук", 24, MINT))
	for bus in Settings.BUSES:
		var label := _text("", 17, INK)
		label.text = "%s   %d%%" % [Settings.BUSES[bus], roundi(_settings.volumes[bus] * 100)]
		sound.add_child(label)
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = _settings.volumes[bus]
		slider.value_changed.connect(_volume_changed.bind(bus, label))
		sound.add_child(slider)
	var scale_label := _text("Размер текста · %d%%" % roundi(_settings.text_scale * 100), 17, INK)
	sound.add_child(scale_label)
	var text_scale := HSlider.new()
	text_scale.min_value = 0.90
	text_scale.max_value = 1.15
	text_scale.step = 0.05
	text_scale.value = _settings.text_scale
	text_scale.value_changed.connect(func(value: float) -> void:
		_settings.set_text_scale(value)
		scale_label.text = "Размер текста · %d%%" % roundi(value * 100)
		_settings.save_settings())
	sound.add_child(text_scale)
	_status = _text("Выбери действие, затем нажми клавишу или кнопку мыши.", 15, DIM)
	_panel.add_child(_status)
	_menu_button(_panel, "Назад", _close_settings, Vector2(130, 42)).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _close_settings() -> void:
	if settings_only:
		settings_closed.emit()
	else:
		_show_main()


func _volume_changed(value: float, bus: String, label: Label) -> void:
	_settings.set_volume(bus, value)
	_settings.save_settings()
	label.text = "%s   %d%%" % [Settings.BUSES[bus], roundi(value * 100)]


func _capture(action: String) -> void:
	_capturing = action
	_status.text = "Назначить «%s». Нажми клавишу или кнопку мыши. Esc отменяет." % Settings.LABELS[action]


func _reset_keys() -> void:
	_capturing = ""
	_settings.reset_keyboard()
	_settings.save_settings()
	_show_settings()
	_status.text = "Клавиши восстановлены."


func is_binding_key() -> bool:
	return not _capturing.is_empty()


func _input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	var mouse: bool = event is InputEventMouseButton and event.pressed
	if not key and not mouse:
		return
	if not _capturing.is_empty():
		get_viewport().set_input_as_handled()
		var code: int = event.physical_keycode if key else -event.button_index
		if code == KEY_ESCAPE:
			_capturing = ""
			_status.text = "Назначение отменено."
			return
		var error := _settings.rebind(_capturing, code)
		if not error.is_empty():
			_status.text = error + " Выбери другую клавишу."
			return
		_binding_buttons[_capturing].text = _settings.key_label(_capturing)
		_capturing = ""
		_status.text = "Назначение сохранено."
		_settings.save_settings()
	elif key and event.physical_keycode == KEY_ESCAPE and _page != "main":
		get_viewport().set_input_as_handled()
		if settings_only:
			settings_escaped.emit()
		elif _page == "galaxy_setup":
			_show_galaxy()
		elif _page == "adventure_reset":
			_show_adventure()
		else:
			_close_settings()


func _start(session: Run.Session, resume := false) -> void:
	var game: Run = RUN.instantiate()
	game.session = session
	game.continue_adventure = resume
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	queue_free()


func _text(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	_settings.control_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _menu_button(parent: Control, title: String, action: Callable, extent := Vector2(200, 54)) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = extent
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_settings.control_font(button, 18)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#122438") if state == "normal" else Color("#203c52")
		style.border_color = Color("#365570") if state == "normal" else MINT
		style.set_border_width_all(1)
		style.set_corner_radius_all(5)
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
