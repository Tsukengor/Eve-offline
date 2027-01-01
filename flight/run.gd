extends Node2D

const SaveActions = preload("res://ui/galaxy_save_actions.gd")
const ScanWindow = preload("res://ui/scan_window.gd")
const ShipHud = preload("res://ui/ship_hud.gd")
const Voyage = preload("res://flight/voyage_state.gd")
const SpaceDisplay = preload("res://flight/space_display.gd")
const DeckDisplay = preload("res://deck/deck_view.gd")
const ComputerPanel = preload("res://ui/computer_panel.gd")
const MarketPanel = preload("res://ui/market_panel.gd")
const GalaxyStation = preload("res://ui/galaxy_station.gd")
const AdventurePanel = preload("res://ui/adventure_panel.gd")
const Training = preload("res://flight/training.gd")
const SHOT_SOUND := preload("res://assets/audio/shot.wav")
const LASER_SOUND := preload("res://assets/audio/laser.wav")
const SHOT_SOUNDS := {
	Voyage.WeaponProfile.Kind.KINETIC: SHOT_SOUND,
	Voyage.WeaponProfile.Kind.MISSILE: preload("res://assets/audio/missile_launch.wav"),
	Voyage.WeaponProfile.Kind.EMP: preload("res://assets/audio/emp_discharge.wav"),
	Voyage.WeaponProfile.Kind.RAIL: preload("res://assets/audio/rail_discharge.wav"),
}

enum Mode { FLIGHT, DECK, MAP }
enum Session { CAMPAIGN, TRAINING, ARENA, ADVENTURE, GALAXY, FLEET_ARENA }

@onready var voyage: Voyage = $Voyage
@onready var space: SpaceDisplay = $Space
@onready var deck: DeckDisplay = $Deck

var session := Session.CAMPAIGN
var continue_adventure := false
var galaxy_world: Voyage.Galaxy
var galaxy_ship := {}
var _galaxy_station: GalaxyStation
var _market: MarketPanel
var _market_button: Button
var _map_search: LineEdit
var _map_search_results: ItemList
var _station_button: Button
var _ship_hud: ShipHud
var _scan_window: ScanWindow
var _mission_journal: PanelContainer
var _mission_text: Label
var _merchant_panel: PanelContainer
var _merchant_offer: Label
var _merchant_buy: Button
var _merchant_sell: Button
var _merchant_was_paused := false
var _map_toolbar: HBoxContainer
var _map_legend: MenuButton
var _market_parent := false
var _screen_history: Array[Mode] = []
var _capture_select: OptionButton
var _capture_button: Button
var _galaxy_load: PanelContainer
var _galaxy_slots: VBoxContainer
var _galaxy_save_button: Button
var _galaxy_save_status: Label
var adventure_save_path := Voyage.Adventure.SAVE_PATH
var _adventure_panel: AdventurePanel
var _journal_button: Button
var _slot_button: Button
var _adventure_was_paused := false
var _defeat_panel: PanelContainer
var _defeat_title: Label
var _defeat_retry: Button
var mode := Mode.FLIGHT
var _training: Training
var _shot_audio: Dictionary[int, AudioStreamPlayer] = {}
var _laser_audio: AudioStreamPlayer
var _paused_before_map := false
var _nav: Dictionary[int, Button] = {}
var _space_pause: Button
var _slow_button: Button
var _action: Button
var _pause_overlay: ColorRect
var _computer_panel: ComputerPanel
var _computer_was_paused := false
var _pause_was_paused := false
var _settings_overlay: Control
var _computer_button: Button
var _spawn_missile_fighter: Button
var _spawn_swarm: Button
var _spawn_interceptor: Button
var _scan_button: Button
var _scan_next: Button
var _fleet_panel: VBoxContainer
var _fleet_side: OptionButton
var _fleet_weapon: OptionButton
var _fleet_environment: OptionButton
var _fleet_policy: OptionButton
var _fleet_start: Button
var _fleet_camera_dragging := false
var _fleet_status: Label
var _test_panel: Control
var _weapon_select: OptionButton
var _test_mass_value: Label
var _test_thrust_value: Label
var _spawn_drill: Button
var _spawn_fighter: Button
var _clear_targets: Button
var _alert_scroll: ScrollContainer
var _alert_stack: VBoxContainer
var _alerts: Array[Dictionary] = []
var _dismissed_alerts := {}
var _recruit_role: OptionButton
var _hire_test_crew: Button
var _remove_test_crew: Button
const HackingPanel = preload("res://ui/hacking_panel.gd")
var _hack_button: Button
var _hack_panel: HackingPanel
var _hack_was_paused := false
var _slow_motion := false
var _threat_announced := false
var _threat_system := -1
var _debug_console: Control
@onready var _bindings = get_node("/root/GameSettings")


func _ready() -> void:
	if "--debug-console" in OS.get_cmdline_user_args():
		var console = preload("res://ui/debug_console.gd").new()
		console.voyage = voyage
		console.position = Vector2(135, 120)
		console.size = Vector2(850, 470)
		console.z_index = 100
		console.add_theme_stylebox_override("panel", _overlay_style())
		_debug_console = console
		add_child(_debug_console)
	_ship_hud = ShipHud.new()
	_ship_hud.voyage = voyage
	_ship_hud.z_index = 2
	add_child(_ship_hud)
	_nav[Mode.DECK] = _button("Палуба", Vector2(494, 7), Vector2(128, 42), _navigate.bind(Mode.DECK), true)
	_nav[Mode.MAP] = _button("Карта", Vector2(627, 7), Vector2(118, 42), _navigate.bind(Mode.MAP), true)
	_space_pause = _button("Пауза", Vector2(750, 7), Vector2(174, 42), _toggle_pause)
	_slow_button = _button("0,25×", Vector2(930, 7), Vector2(134, 42), _toggle_slow, true)
	_action = _button("Стыковка", Vector2(846, 565), Vector2(252, 40), _interact)
	_computer_button = _button("Бортовой компьютер", Vector2(429, 678), Vector2(226, 34), _open_computer)
	_scan_button = _button("Сканер", Vector2(659, 678), Vector2(156, 34), _toggle_scan)
	_scan_next = _button("Другая цель", Vector2(819, 678), Vector2(136, 34), _cycle_scan)
	_weapon_select = OptionButton.new()
	_weapon_select.position = Vector2(817, 525)
	_weapon_select.size = Vector2(288, 34)
	_weapon_select.focus_mode = Control.FOCUS_NONE
	for profile in Voyage.TEST_WEAPONS:
		_weapon_select.add_icon_item(profile.icon, profile.title)
		_weapon_select.get_popup().set_item_tooltip(_weapon_select.item_count - 1, profile.description)
	for title in Voyage.Relics.TITLES:
		_weapon_select.add_item(title)
	_weapon_select.add_icon_item(Voyage.Catalog.ARCHO.icon, Voyage.Catalog.ARCHO.title)
	_weapon_select.item_selected.connect(voyage.select_test_weapon)
	add_child(_weapon_select)
	_build_test_panel()
	_build_run_overlays()
	_alert_scroll = ScrollContainer.new()
	_alert_scroll.position = Vector2(15, 82)
	_alert_scroll.size.x = 269.0
	_alert_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_alert_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_alert_scroll.z_index = 11
	_alert_scroll.hide()
	add_child(_alert_scroll)
	_alert_stack = VBoxContainer.new()
	_alert_stack.custom_minimum_size.x = 36.0
	_alert_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_scroll.add_child(_alert_stack)
	_alert_stack.minimum_size_changed.connect(_size_alerts)
	deck.simulation.damage_alert.connect(_show_alert)
	deck.simulation.security_alert.connect(_show_security_alert)
	_build_security_controls()
	voyage.in_arena = session in [Session.ARENA, Session.FLEET_ARENA]
	voyage.fleet_arena = session == Session.FLEET_ARENA
	if voyage.fleet_arena:
		_build_fleet_panel()
	voyage.in_training = session == Session.TRAINING
	deck.simulation.auto_crew = not voyage.in_training
	for kind in SHOT_SOUNDS:
		var audio := AudioStreamPlayer.new()
		audio.bus = &"Weapons"
		audio.stream = SHOT_SOUNDS[kind]
		audio.max_polyphony = 8
		_shot_audio[kind] = audio
		add_child(audio)
	_laser_audio = AudioStreamPlayer.new()
	_laser_audio.bus = &"Weapons"
	var loop := LASER_SOUND.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_laser_audio.stream = loop
	add_child(_laser_audio)
	voyage.weapon_fired.connect(_play_shot)
	space.voyage = voyage
	space.destination_selected.connect(_select_destination)
	deck.reset_requested.connect(_reset)
	voyage.changed.connect(_refresh)
	voyage.defeat_started.connect(_show_defeat)
	voyage.configure(deck.simulation)
	if session == Session.ADVENTURE:
		voyage.adventure_save_path = adventure_save_path
		voyage.start_adventure(continue_adventure)
	if session == Session.GALAXY:
		voyage.start_galaxy(galaxy_world, galaxy_ship)
	if voyage.in_training:
		_training = Training.new()
		_training.reset(voyage)
	_bindings.refresh_text_tree(self)
	_apply_mode()


func _navigate(destination: Mode) -> void:
	if voyage.fleet_arena:
		return
	if not voyage.battle_result.is_empty() or (destination == Mode.MAP and (voyage.in_arena or voyage.in_training)):
		return
	_close_modes()
	voyage.scan_enemy = false
	if mode == destination:
		_return_to_flight()
		return
	if destination in _screen_history:
		_screen_history.resize(_screen_history.find(destination))
	else:
		_screen_history.append(mode)
	_switch_screen(destination)


func _back_screen() -> void:
	var previous: Mode = Mode.FLIGHT if _screen_history.is_empty() else _screen_history.pop_back()
	_switch_screen(previous)


func _switch_screen(destination: Mode) -> void:
	if mode == Mode.MAP and destination != Mode.MAP:
		_leave_map(destination)
		return
	if destination == Mode.MAP:
		_paused_before_map = get_tree().paused
		space.select_system(-1)
		get_tree().paused = true
	mode = destination
	_apply_mode()


func _leave_map(destination: Mode) -> void:
	mode = destination
	get_tree().paused = _paused_before_map
	_apply_mode()


func _close_modes() -> void:
	if is_instance_valid(_settings_overlay):
		_close_settings()
	if _pause_overlay.visible:
		_close_pause()
	_close_journal()
	_close_merchant()
	_close_computer()
	_close_hacking()


func _return_to_flight() -> void:
	_screen_history.clear()
	_close_modes()
	voyage.scan_enemy = false
	if mode == Mode.MAP:
		_leave_map(Mode.FLIGHT)
	else:
		mode = Mode.FLIGHT
		_apply_mode()


func _apply_mode() -> void:
	deck.visible = mode == Mode.DECK
	space.visible = mode != Mode.DECK
	space.map_open = mode == Mode.MAP
	voyage.manual_control = mode == Mode.FLIGHT
	for index in _nav:
		_nav[index].set_pressed_no_signal(index == mode)
	_action.visible = mode in [Mode.FLIGHT, Mode.MAP] and not voyage.in_arena
	_nav[Mode.MAP].disabled = voyage.in_arena or voyage.in_training
	if not voyage.manual_control:
		voyage.stop_laser()
	deck._refresh()
	_refresh()


func _refresh() -> void:
	var crew_loss := not voyage.battle_result.is_empty() and not voyage.defeat_hull
	deck.crew_loss_progress = voyage.defeat_elapsed if crew_loss else -1.0
	if crew_loss and mode == Mode.DECK and voyage.defeat_elapsed >= 1.0:
		mode = Mode.FLIGHT
		_apply_mode()
		return
	if crew_loss and deck.visible:
		deck.queue_redraw()
	var show_search := galaxy_world != null and mode == Mode.MAP and voyage.battle_result.is_empty() \
		and not _galaxy_station.visible and not _computer_panel.visible and not _pause_overlay.visible
	_map_search.visible = show_search
	_map_legend.visible = show_search
	if not show_search:
		_map_search.release_focus()
		_map_search_results.hide()
	space.survey_input = show_search
	space.refresh()
	_ship_hud.visible = not voyage.fleet_arena and mode in [Mode.FLIGHT, Mode.DECK] and (not voyage.in_arena or mode == Mode.FLIGHT)
	_ship_hud.show_speed = mode == Mode.FLIGHT
	_ship_hud.queue_redraw()
	if _merchant_panel.visible:
		_refresh_merchant()
	if voyage.deck != null:
		_check_low_health()
		_check_threats()
		_refresh_security_controls()
	_set_shortcut(_nav[Mode.DECK], "Палуба", "toggle_deck")
	_set_shortcut(_nav[Mode.MAP], "Карта", "toggle_map")
	_set_shortcut(_space_pause, "Продолжить" if get_tree().paused and mode != Mode.MAP else "Пауза", "tactical_pause")
	_set_shortcut(_slow_button, "0,25×", "slow_time")
	_slow_button.set_pressed_no_signal(_slow_motion)
	_slow_button.hide()
	_set_shortcut(_computer_button, "Бортовой компьютер", "toggle_computer")
	_space_pause.disabled = mode == Mode.MAP
	var lost := not voyage.battle_result.is_empty()
	_defeat_panel.visible = lost and voyage.defeat_elapsed >= Voyage.DEFEAT_SECONDS
	if _defeat_panel.visible:
		_defeat_title.text = "Корпус разрушен" if voyage.defeat_hull else "Экипаж погиб"
		_defeat_retry.text = "С сохранения" if voyage.adventure != null or galaxy_world != null else "Заново"
	_space_pause.disabled = lost or mode == Mode.MAP
	_slow_button.disabled = lost
	for index in _nav:
		_nav[index].disabled = lost or (index == Mode.MAP and (voyage.in_arena or voyage.in_training))
	_journal_button.visible = not voyage.in_arena and mode in [Mode.MAP, Mode.FLIGHT] and not lost
	_refresh_capture_controls(lost)
	if _galaxy_station.visible:
		_galaxy_station.present(voyage)
	if _market.visible:
		_market.present(voyage)
	_market_button.visible = galaxy_world != null and voyage.has_galaxy_exchange() and mode == Mode.FLIGHT and not lost

	var journal_title := "Журнал"
	if voyage.docked and mode == Mode.FLIGHT:
		journal_title = "Верфь" if galaxy_world == null else "Журнал"
	_set_shortcut(_journal_button, journal_title, "toggle_journal")
	_station_button.visible = galaxy_world != null and voyage.station_access() and mode == Mode.FLIGHT and not lost
	_map_toolbar.visible = galaxy_world != null and mode == Mode.MAP and not lost
	var galaxy_map := galaxy_world != null and mode == Mode.MAP
	_action.position = Vector2(924, 674) if galaxy_map else Vector2(846, 565)
	_action.size = Vector2(176, 36) if galaxy_map else Vector2(252, 40)

	_slot_button.visible = voyage.adventure != null and mode == Mode.FLIGHT and not lost
	if _slot_button.visible:
		_set_shortcut(_slot_button, "%d · %s" % [voyage.adventure.equipped + 1, voyage.weapon.title], "cycle_weapon")
	_computer_button.visible = mode == Mode.FLIGHT and not lost
	_scan_button.visible = mode == Mode.FLIGHT and not lost and voyage.scanner_available() and is_instance_valid(voyage.enemy)
	_set_shortcut(_scan_button, "Скрыть сканер" if voyage.scan_enemy else "Сканер", "toggle_scanner")
	_scan_window.visible = _scan_button.visible and voyage.scan_enemy
	_scan_window.queue_redraw()
	_scan_next.visible = _scan_window.visible and voyage.enemies.size() > 1
	_test_panel.visible = mode == Mode.FLIGHT and voyage.in_arena and not voyage.fleet_arena and not lost
	if voyage.fleet_arena:
		_refresh_fleet_panel()
		for nav_button in _nav.values():
			nav_button.hide()
		_computer_button.hide()
		_scan_button.hide()
		_scan_next.hide()
		_scan_window.hide()
	_weapon_select.visible = _test_panel.visible
	_weapon_select.select(voyage.test_weapon)
	_spawn_drill.disabled = voyage.enemies.size() >= Voyage.MAX_TEST_ENEMIES
	_spawn_fighter.disabled = _spawn_drill.disabled
	_spawn_missile_fighter.disabled = _spawn_drill.disabled
	_spawn_swarm.disabled = _spawn_drill.disabled
	_spawn_interceptor.disabled = _spawn_drill.disabled
	_clear_targets.disabled = voyage.enemies.is_empty() and voyage.drones.is_empty() and voyage.projectiles.is_empty() and voyage.wrecks.is_empty()
	_action.visible = mode in [Mode.FLIGHT, Mode.MAP] and not voyage.in_arena and not lost
	if mode == Mode.DECK or lost:
		return
	_action.tooltip_text = ""
	if mode == Mode.MAP:
		_set_shortcut(_action, "Прыжок", "confirm_jump")
		var plotting := voyage.jump_target >= 0 or not voyage.jump_route.is_empty()
		if plotting:
			_action.text = "Прервать маршрут"
		elif space.plotted.size() > 1:
			_set_shortcut(_action, "Лететь по маршруту", "confirm_jump")
		_action.disabled = not plotting and not space.can_depart()
	else:
		if voyage.jump_target >= 0 or not voyage.jump_route.is_empty():
			_action.text = "Прервать маршрут"
			_action.disabled = get_tree().paused
			return
		if voyage.merchant_contact():
			_set_shortcut(_action, "Связаться с торговцем", "dock_ship")
			_action.disabled = get_tree().paused
			return
		if voyage.derelict_contact():
			_set_shortcut(_action, "Связаться с кораблём", "dock_ship")
			_action.disabled = get_tree().paused
			return
		if voyage.expedition_contact() >= 0:
			_set_shortcut(_action, "Обследовать", "dock_ship")
			_action.disabled = get_tree().paused
			return
		if voyage.station_loot_available():
			_set_shortcut(_action, "Собрать добычу", "dock_ship")
			_action.disabled = get_tree().paused
			return
		if voyage.beacon_available():
			_set_shortcut(_action, "Ожидаем ответа" if voyage.beacon_remaining > 0.0 else "Аварийный маяк", "dock_ship")
			_action.disabled = get_tree().paused or voyage.beacon_remaining > 0.0
			return
		if voyage.docking_time > 0.0:
			_action.text = "Идёт стыковка"
		else:
			_set_shortcut(_action, "Отстыковка" if voyage.docked else "Стыковка", "dock_ship")
		var item := voyage.salvage_contact()
		if item != null:
			_set_shortcut(_action, "Подобрать", "dock_ship")
			_action.disabled = get_tree().paused or voyage.velocity.length() > Voyage.Adventure.PICKUP_SPEED
		else:
			var blocker := voyage.dock_blocker()
			if not blocker.is_empty():
				_action.tooltip_text += "\n" + blocker
			_action.disabled = get_tree().paused or not blocker.is_empty()


func _select_destination(destination: int) -> void:
	if mode == Mode.MAP:
		space.select_system(destination)
		_refresh()


func _interact() -> void:
	if _merchant_panel.visible:
		_close_merchant()
		return
	if _galaxy_station.visible and (_galaxy_station.expedition_site >= 0 or _galaxy_station.derelict_mode):
		_close_journal()
		return
	if _adventure_panel.visible or _galaxy_station.visible or _market.visible or _mission_journal.visible or _computer_panel.visible or _pause_overlay.visible:
		return
	if voyage.jump_target >= 0 or not voyage.jump_route.is_empty():
		voyage.cancel_jump()
	elif mode == Mode.MAP:
		if voyage.request_jump(space.selected, space.plotted):
			_screen_history.clear()
			_leave_map(Mode.FLIGHT)
	elif mode == Mode.FLIGHT and not get_tree().paused:
		if voyage.merchant_contact():
			_open_merchant()
			return
		if voyage.derelict_contact():
			_open_galaxy_panel(false, -1, true)
			return
		var site := voyage.expedition_contact()
		if site >= 0:
			_open_galaxy_panel(false, site)
		else:
			voyage.interact()


func _toggle_pause() -> void:
	if mode != Mode.MAP and voyage.battle_result.is_empty() and not _adventure_panel.visible and not _computer_panel.visible and not _hack_panel.visible and not _pause_overlay.visible \
			and not _galaxy_station.visible and not _mission_journal.visible and not _market.visible \
			and not _merchant_panel.visible:
		get_tree().paused = not get_tree().paused
		if get_tree().paused:
			voyage.stop_laser()
		deck._refresh()
		_refresh()


func _build_run_overlays() -> void:
	_computer_panel = ComputerPanel.new()
	_computer_panel.position = Vector2(218, 125)
	_computer_panel.z_index = 10
	_computer_panel.size = Vector2(684, 415)
	_computer_panel.add_theme_stylebox_override("panel", _overlay_style())
	_computer_panel.assigned.connect(voyage.set_computer)
	_computer_panel.dismissed.connect(_close_computer)
	_computer_panel.hide()
	add_child(_computer_panel)
	_journal_button = _button("Журнал", Vector2(429, 638), Vector2(190, 34), _open_journal)
	_station_button = _button("Станция", Vector2(624, 638), Vector2(150, 34), _open_station)
	_map_toolbar = HBoxContainer.new()
	_map_toolbar.position = Vector2(16, 674)
	_map_toolbar.add_theme_constant_override("separation", 6)
	add_child(_map_toolbar)
	for item in [["−", func() -> void: space.change_map_zoom(-1)], ["+", func() -> void: space.change_map_zoom(1)],
			["Обзор", space.reset_map_zoom]]:
		var control := _button(item[0], Vector2.ZERO, Vector2(80, 36), item[1])
		control.custom_minimum_size = Vector2(80, 36)
		control.reparent(_map_toolbar, false)
	_map_legend = MenuButton.new()
	_map_legend.text = "Легенда"
	_map_legend.flat = false
	_map_legend.custom_minimum_size = Vector2(106, 36)
	_map_toolbar.add_child(_map_legend)
	var layers := _map_legend.get_popup()
	layers.hide_on_checkable_item_selection = false
	for layer: String in SpaceDisplay.MAP_LAYERS:
		layers.add_check_item(SpaceDisplay.MAP_LAYERS[layer])
		var item := layers.item_count - 1
		layers.set_item_metadata(item, layer)
		layers.set_item_checked(item, space.map_layer_visible(layer))
		if SpaceDisplay.STATION_COLORS.has(layer):
			var swatch := GradientTexture2D.new()
			swatch.width = 12
			swatch.height = 12
			swatch.gradient = Gradient.new()
			var tint: Color = SpaceDisplay.STATION_COLORS[layer]
			swatch.gradient.colors = PackedColorArray([tint, tint])
			layers.set_item_icon(item, swatch)
	layers.index_pressed.connect(_toggle_map_layer)
	_map_toolbar.hide()
	_map_search = LineEdit.new()
	_map_search.position = Vector2(181, 8)
	_map_search.size = Vector2(300, 34)
	_map_search.placeholder_text = "Система или станция"
	_map_search.clear_button_enabled = true
	_map_search.text_changed.connect(_search_systems)
	_map_search.text_submitted.connect(func(_query: String) -> void: _choose_search_result(0))
	_map_search.mouse_entered.connect(space._set_galaxy_hover.bind(-1))
	_map_search.hide()
	add_child(_map_search)
	_map_search_results = ItemList.new()
	_map_search_results.position = Vector2(181, 43)
	_map_search_results.size = Vector2(420, 40)
	_map_search_results.z_index = 9
	_map_search_results.item_clicked.connect(func(index: int, _at: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			_choose_search_result(index))
	_map_search_results.mouse_entered.connect(space._set_galaxy_hover.bind(-1))
	_map_search_results.hide()
	add_child(_map_search_results)
	_galaxy_station = GalaxyStation.new()
	_galaxy_station.position = Vector2(128, 99)
	_galaxy_station.size = Vector2(864, 491)
	_galaxy_station.z_index = 10
	_galaxy_station.add_theme_stylebox_override("panel", _overlay_style())
	_galaxy_station.dismissed.connect(_close_journal)
	_galaxy_station.service_requested.connect(voyage.buy_station_service)
	_galaxy_station.delivery_turned_in.connect(voyage.turn_in_galaxy_delivery)
	_galaxy_station.delivery_cancelled.connect(voyage.cancel_galaxy_delivery)
	_galaxy_station.expedition_resolved.connect(voyage.resolve_expedition)
	_galaxy_station.fleet_hired.connect(voyage.hire_fleet)
	_galaxy_station.good_traded.connect(voyage.trade_galaxy_good)
	_galaxy_station.hide()
	add_child(_galaxy_station)
	_galaxy_station.market_opened.connect(_open_market)
	_market = MarketPanel.new()
	_market.position = Vector2(40, 77)
	_market.size = Vector2(1040, 566)
	_market.z_index = 10
	_market.add_theme_stylebox_override("panel", _overlay_style())
	_market.dismissed.connect(_close_market)
	_market.order_placed.connect(voyage.trade_galaxy_share)
	_market.hide()
	add_child(_market)
	_market_button = _button("Биржа", Vector2(778, 638), Vector2(120, 34), _open_market)
	_slot_button = _button("", Vector2(778, 638), Vector2(318, 34), voyage.cycle_weapon)
	_slot_button.tooltip_text = "Сменить активное орудие"
	_adventure_panel = AdventurePanel.new()
	_adventure_panel.position = Vector2(54, 111)
	_adventure_panel.size = Vector2(1012, 500)
	_adventure_panel.add_theme_stylebox_override("panel", _overlay_style())
	_adventure_panel.dismissed.connect(_close_journal)
	_adventure_panel.hide()
	add_child(_adventure_panel)

	_defeat_panel = PanelContainer.new()
	_defeat_panel.position = Vector2(253, 414)
	_defeat_panel.size = Vector2(298, 170)
	_defeat_panel.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_defeat_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	_defeat_panel.add_child(content)
	_defeat_title = Label.new()
	_defeat_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_defeat_title.add_theme_font_size_override("font_size", 26)
	content.add_child(_defeat_title)
	_defeat_retry = _button("Заново", Vector2.ZERO, Vector2.ZERO, _reset)
	_defeat_retry.reparent(content, false)
	_defeat_retry.custom_minimum_size.y = 34
	var menu := _button("В меню", Vector2.ZERO, Vector2.ZERO, _return_to_menu)
	menu.reparent(content, false)
	menu.custom_minimum_size.y = 34
	_defeat_panel.hide()
	_scan_window = ScanWindow.new()
	_scan_window.position = Vector2(43, 360)
	_scan_window.size = Vector2(344, 210)
	_scan_window.z_index = 8
	_scan_window.voyage = voyage
	_scan_window.hide()
	add_child(_scan_window)
	_build_mission_journal()
	_build_merchant_panel()
	_build_capture_controls()
	_build_pause()
	if session == Session.GALAXY:
		_build_galaxy_load()


func _build_merchant_panel() -> void:
	_merchant_panel = PanelContainer.new()
	_merchant_panel.position = Vector2(310, 202)
	_merchant_panel.size = Vector2(500, 247)
	_merchant_panel.z_index = 10
	_merchant_panel.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_merchant_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 9)
	_merchant_panel.add_child(rows)
	_label("Торговый транспорт", Vector2.ZERO, 23, rows)
	_merchant_offer = Label.new()
	rows.add_child(_merchant_offer)
	_merchant_buy = _button("Купить", Vector2.ZERO, Vector2.ZERO, voyage.trade_merchant.bind(true))
	_merchant_sell = _button("Продать", Vector2.ZERO, Vector2.ZERO, voyage.trade_merchant.bind(false))
	var close := _button("Закрыть", Vector2.ZERO, Vector2.ZERO, _close_merchant)
	for button in [_merchant_buy, _merchant_sell, close]:
		button.reparent(rows, false)
		button.custom_minimum_size.y = 36
	_merchant_panel.hide()


func _open_merchant() -> void:
	if _merchant_panel.visible:
		_close_merchant()
		return
	_merchant_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_refresh_merchant()
	_merchant_panel.show()


func _refresh_merchant() -> void:
	if not voyage.merchant_contact():
		_merchant_buy.disabled = true
		_merchant_sell.disabled = true
		return
	var world := voyage.galaxy
	var offer := voyage.merchant_state
	var cargo := world.economy.cargo
	var price := voyage.merchant_price()
	_merchant_offer.text = "%s · в наличии %d · у вас %d · баланс %d \uE000" % [
		Voyage.Galaxy.Economy.GOODS[offer.good], offer.stock, cargo[offer.good], world.credits]
	var shipment: Dictionary = offer.shipment
	if not shipment.is_empty():
		_merchant_offer.text += "\nПоставка · %s → %s" % [
			voyage.system_data(shipment.source).name, voyage.system_data(shipment.target).name]
	if voyage._port_protects(voyage.merchant.position):
		_merchant_offer.text += "\nВ зоне охраны станции"
	_merchant_buy.text = "Купить за %d \uE000" % price
	_merchant_sell.text = "Продать за %d \uE000" % (price - 4)
	_merchant_buy.disabled = offer.stock <= 0 or world.credits < price or world.economy.cargo_used() >= Voyage.Galaxy.Economy.CARGO_LIMIT
	_merchant_sell.disabled = cargo[offer.good] <= 0


func _close_merchant() -> void:
	if not _merchant_panel.visible:
		return
	_merchant_panel.hide()
	get_tree().paused = _merchant_was_paused
	_refresh()


func _build_mission_journal() -> void:
	_mission_journal = PanelContainer.new()
	_mission_journal.position = Vector2(296, 177)
	_mission_journal.size = Vector2(528, 294)
	_mission_journal.z_index = 10
	_mission_journal.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_mission_journal)
	var rows := VBoxContainer.new()
	_mission_journal.add_child(rows)
	_label("Журнал рейса", Vector2.ZERO, 23, rows)
	_mission_text = Label.new()
	_mission_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mission_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_mission_text)
	var close := _button("Закрыть", Vector2.ZERO, Vector2.ZERO, _close_journal)
	close.reparent(rows, false)
	close.custom_minimum_size.y = 36
	_mission_journal.hide()


func _open_market() -> void:
	if _market.visible:
		_close_market()
		return
	if not voyage.has_galaxy_exchange():
		return
	_market_parent = _galaxy_station.visible
	if _market_parent:
		_galaxy_station.hide()
	else:
		_close_modes()
		_adventure_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_market.present(voyage)
	_market.show()


func _close_market() -> void:
	if _market_parent:
		_market.hide()
		_market_parent = false
		_galaxy_station.present(voyage)
		_galaxy_station.show()
	else:
		_close_journal()


func _build_capture_controls() -> void:
	_capture_select = OptionButton.new()
	_capture_select.position = Vector2(730, 598)
	_capture_select.size = Vector2(170, 32)
	add_child(_capture_select)
	_capture_button = _button("Передать станцию", Vector2(908, 598), Vector2(193, 32), _transfer_station)


func _refresh_capture_controls(lost: bool) -> void:
	var visible := not lost and mode == Mode.FLIGHT
	var recipients := voyage.capture_recipients()
	var remembered := _capture_select.get_selected_id()
	_capture_select.clear()
	for owner in recipients:
		_capture_select.add_item(Voyage.Galaxy.EMPIRES[owner], owner)
	if remembered in recipients:
		_capture_select.select(recipients.find(remembered))
	elif not recipients.is_empty():
		_capture_select.select(0)
	_capture_select.visible = visible and not recipients.is_empty()
	_capture_button.visible = _capture_select.visible


func _transfer_station() -> void:
	voyage.transfer_station(_capture_select.get_selected_id())


func _build_pause() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.025, 0.045, 0.07, 0.78)
	_pause_overlay.z_index = 20
	add_child(_pause_overlay)
	_resize_pause()
	get_viewport().size_changed.connect(_resize_pause)
	var center := CenterContainer.new()
	_pause_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 300
	panel.add_theme_stylebox_override("panel", _overlay_style())
	center.add_child(panel)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	panel.add_child(buttons)
	var title := Label.new()
	title.text = "Пауза"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	buttons.add_child(title)
	var entries := [
		["Продолжить [Esc]", _close_pause],
		["Загрузить" if session in [Session.ADVENTURE, Session.GALAXY] else "Сброс", _reset],
		["Настройки", _open_settings],
		["Главное меню", _return_to_menu],
		["Выйти из игры", get_tree().quit],
	]
	if session == Session.GALAXY:
		entries.insert(1, ["Сохранить", _save_galaxy])
	for item in entries:
		var button := _button(item[0], Vector2.ZERO, Vector2.ZERO, item[1])
		button.custom_minimum_size.y = 42
		button.reparent(buttons, false)
		if session == Session.GALAXY and item[0] == "Сохранить":
			_galaxy_save_button = button
	if session == Session.GALAXY:
		_galaxy_save_status = Label.new()
		_galaxy_save_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		buttons.add_child(_galaxy_save_status)
	_pause_overlay.hide()


func _build_galaxy_load() -> void:
	_galaxy_load = PanelContainer.new()
	_galaxy_load.position = Vector2(180, 130)
	_galaxy_load.size = Vector2(760, 420)
	_galaxy_load.z_index = 21
	_galaxy_load.add_theme_stylebox_override("panel", _overlay_style())
	add_child(_galaxy_load)
	var content := VBoxContainer.new()
	_galaxy_load.add_child(content)
	var heading := Label.new()
	heading.text = "Сохранения партии"
	heading.add_theme_font_size_override("font_size", 25)
	content.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 300
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_galaxy_slots = VBoxContainer.new()
	_galaxy_slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_galaxy_slots)
	var back := _button("Назад", Vector2.ZERO, Vector2.ZERO, _galaxy_load.hide)
	back.reparent(content, false)
	back.custom_minimum_size.y = 36
	_galaxy_load.hide()


func _save_galaxy() -> void:
	var result := voyage.save_galaxy()
	_galaxy_save_status.text = "Партия сохранена." if result == OK else "Ошибка сохранения: %s" % error_string(result)


func _show_galaxy_load() -> void:
	for child in _galaxy_slots.get_children():
		_galaxy_slots.remove_child(child)
		child.queue_free()
	var saves := Voyage.Galaxy.slots(galaxy_world.party)
	if saves.is_empty():
		var empty := Label.new()
		empty.text = "Сохранений партии пока нет."
		_galaxy_slots.add_child(empty)
	for saved in saves:
		var row := HBoxContainer.new()
		_galaxy_slots.add_child(row)
		var button := _button(Voyage.Galaxy.slot_label(saved), Vector2.ZERO, Vector2.ZERO, _load_galaxy.bind(saved))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = button.text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.reparent(row, false)
		button.custom_minimum_size.y = 39
		var remove := _button("Удалить", Vector2.ZERO, Vector2.ZERO, SaveActions.confirm_removal.bind(self, saved, _show_galaxy_load))
		remove.reparent(row, false)
		remove.custom_minimum_size = Vector2(120, 39)
	_galaxy_load.show()


func _load_galaxy(saved: Dictionary) -> void:
	get_tree().paused = false
	var game: Node2D = load("res://flight/run.tscn").instantiate()
	game.session = Session.GALAXY
	var world := Voyage.Galaxy.new()
	world.restore_world(saved)
	game.galaxy_world = world
	game.galaxy_ship = saved.ship
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	queue_free()


func _resize_pause() -> void:
	_pause_overlay.size = get_viewport_rect().size
	if is_instance_valid(_hack_panel):
		_hack_panel.size = _pause_overlay.size
	if is_instance_valid(_settings_overlay):
		_settings_overlay.size = _pause_overlay.size


func _open_pause() -> void:
	if galaxy_world != null:
		_galaxy_save_status.text = voyage.galaxy_save_blocker()
		_galaxy_save_button.disabled = not _galaxy_save_status.text.is_empty()
	_pause_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_pause_overlay.show()
	_refresh()


func _close_pause() -> void:
	_pause_overlay.hide()
	get_tree().paused = _pause_was_paused
	_refresh()


func _open_settings() -> void:
	if is_instance_valid(_settings_overlay):
		return
	_settings_overlay = load("res://ui/main_menu.tscn").instantiate()
	_settings_overlay.set("settings_only", true)
	_settings_overlay.z_index = 21
	_settings_overlay.connect("settings_closed", _close_settings)
	_settings_overlay.connect("settings_escaped", _close_settings)
	add_child(_settings_overlay)
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_resize_pause()
	_pause_overlay.hide()


func _close_settings() -> void:
	remove_child(_settings_overlay)
	_settings_overlay.queue_free()
	_settings_overlay = null
	_pause_overlay.show()


func _overlay_style() -> StyleBoxFlat:
	var style := _style(Color("#101b29"), Color("#46637b"))
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 18.0)
	return style


func _search_systems(query: String) -> void:
	_map_search_results.clear()
	var term := query.strip_edges().to_lower()
	if term.is_empty() or voyage.galaxy == null:
		_map_search_results.hide()
		return
	var matches: Array[Dictionary] = []
	for index in voyage.system_count():
		var star := voyage.system_data(index)
		var system_name: String = star.name
		var station_name: String = "" if voyage.galaxy.station_destroyed(index) else star.station
		var by_system := _search_rank(system_name.to_lower(), term)
		var by_station := _search_rank(station_name.to_lower(), term)
		var rank := mini(by_system, by_station)
		if rank < 3:
			var label := system_name
			if not station_name.is_empty():
				label = "%s · %s" % [station_name, system_name] if by_station < by_system else "%s · %s" % [system_name, station_name]
			matches.append({"sector": index, "rank": rank, "label": label})
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank != b.rank:
			return a.rank < b.rank
		var order := String(a.label).naturalnocasecmp_to(b.label)
		return a.sector < b.sector if order == 0 else order < 0)
	for result in matches:
		_map_search_results.add_item(result.label)
		_map_search_results.set_item_metadata(_map_search_results.item_count - 1, result.sector)
	if matches.is_empty():
		_map_search_results.add_item("Системы и станции не найдены")
		_map_search_results.set_item_disabled(0, true)
	_map_search_results.size.y = minf(_map_search_results.item_count * 27.0 + 10.0, 205.0)
	_map_search_results.show()


func _search_rank(name: String, term: String) -> int:
	if name == term:
		return 0
	if name.begins_with(term):
		return 1
	return 2 if term in name else 3


func _toggle_map_layer(item: int) -> void:
	var layers := _map_legend.get_popup()
	var layer: String = layers.get_item_metadata(item)
	var enabled := not space.map_layer_visible(layer)
	_bindings.map_layers[layer] = enabled
	layers.set_item_checked(item, enabled)
	_bindings.save_settings()
	space.queue_redraw()


func _choose_search_result(index: int) -> void:
	if index >= _map_search_results.item_count or _map_search_results.is_item_disabled(index):
		return
	var system: int = _map_search_results.get_item_metadata(index)
	_map_search_results.hide()
	_map_search.text = voyage.system_data(system).name
	_map_search.release_focus()
	space.center_on_system(system)
	_select_destination(system)


func _open_station() -> void:
	if _galaxy_station.visible and _galaxy_station.station_mode:
		_close_journal()
		return
	if not voyage.station_access():
		return
	_close_modes()
	_open_galaxy_panel(true)


func _open_galaxy_panel(at_station: bool, site := -1, derelict := false) -> void:
	_adventure_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_galaxy_station.open(voyage, at_station, site, derelict)
	_refresh()


func _open_journal() -> void:
	if _galaxy_station.visible and not _galaxy_station.station_mode and _galaxy_station.expedition_site < 0 and not _galaxy_station.derelict_mode \
			or _adventure_panel.visible or _mission_journal.visible:
		_close_journal()
		return
	_close_modes()
	if galaxy_world != null:
		if _galaxy_station.visible or not voyage.battle_result.is_empty():
			return
		_open_galaxy_panel(false)
		return
	if voyage.adventure == null and not voyage.in_arena and not _mission_journal.visible:
		_adventure_was_paused = get_tree().paused
		get_tree().paused = true
		voyage.stop_laser()
		_mission_text.text = voyage.mission_line()
		if not voyage.in_training:
			_mission_text.text += "\n\nНа карте выберите систему, прыгните к станции и сбавьте скорость для стыковки."
		_mission_journal.show()
		return
	if voyage.adventure == null or _adventure_panel.visible or not voyage.battle_result.is_empty():
		return
	_adventure_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_adventure_panel.present(voyage, voyage.docked and mode == Mode.FLIGHT)


func _close_journal() -> void:
	if not _adventure_panel.visible and not _galaxy_station.visible and not _market.visible and not _mission_journal.visible:
		return
	_adventure_panel.hide()
	_mission_journal.hide()
	voyage.recall_away_team()
	_galaxy_station.hide()
	_market.hide()
	_market_parent = false
	get_tree().paused = _adventure_was_paused
	_refresh()


func _show_defeat() -> void:
	_close_modes()
	get_tree().paused = false
	if voyage.defeat_hull or mode != Mode.DECK:
		_screen_history.clear()
		mode = Mode.FLIGHT
	_apply_mode()


func _open_computer() -> void:
	if _computer_panel.visible:
		_close_computer()
		return
	_close_modes()
	_computer_was_paused = get_tree().paused
	get_tree().paused = true
	voyage.stop_laser()
	_computer_panel.present(voyage.computer, galaxy_world != null)
	_refresh()


func _close_computer() -> void:
	if not _computer_panel.visible:
		return
	_computer_panel.hide()
	get_tree().paused = _computer_was_paused
	_refresh()


func _toggle_scan() -> void:
	if not voyage.scanner_available() or _computer_panel.visible:
		return
	voyage.scan_enemy = not voyage.scan_enemy
	_refresh()


func _cycle_scan() -> void:
	if not voyage.enemies.is_empty():
		voyage.scan_index = (voyage.scan_index + 1) % voyage.enemies.size()
		_refresh()


func _build_fleet_panel() -> void:
	_fleet_panel = VBoxContainer.new()
	_fleet_panel.position = Vector2(825, 84)
	_fleet_panel.custom_minimum_size.x = 265
	_fleet_panel.add_theme_constant_override("separation", 6)
	add_child(_fleet_panel)
	var label := Label.new()
	label.text = "ЛКМ — поставить корабль\nКамера — перетаскивание СКМ или тачпад"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fleet_panel.add_child(label)
	_fleet_side = _choices(Vector2.ZERO, 265.0)
	for index in Voyage.FLEET_COLORS.size():
		_fleet_side.add_item("Сторона %d" % (index + 1))
	_fleet_side.reparent(_fleet_panel, false)
	_fleet_weapon = _choices(Vector2.ZERO, 265.0)
	for profile in Voyage.TEST_WEAPONS:
		_fleet_weapon.add_item(profile.title)
	_fleet_weapon.add_separator("Специализированные корабли")
	for index in Voyage.FLEET_SPECIAL_SHIPS.size():
		_fleet_weapon.add_item(Voyage.FLEET_SPECIAL_SHIPS[index], Voyage.TEST_WEAPONS.size() + index)
	_fleet_weapon.reparent(_fleet_panel, false)
	_fleet_environment = _choices(Vector2.ZERO, 265.0)
	_fleet_environment.tooltip_text = "Условия поля боя"
	for environment in Voyage.FLEET_ENVIRONMENTS:
		_fleet_environment.add_item(environment)
	_fleet_environment.item_selected.connect(voyage.set_fleet_environment)
	_fleet_environment.reparent(_fleet_panel, false)
	_fleet_policy = _choices(Vector2.ZERO, 265.0)
	_fleet_policy.tooltip_text = "Версия ИИ выбранной стороны"
	_fleet_policy.add_item("ИИ: исходные веса")
	_fleet_policy.add_item("ИИ: генетический отбор")
	_fleet_policy.add_item("ИИ: расширенные стратагемы")
	_fleet_policy.item_selected.connect(func(index: int) -> void:
		if index == 2:
			voyage.fleet_computer.select_expanded_genes(_fleet_side.get_selected_id())
		else:
			voyage.fleet_computer.select_genes(_fleet_side.get_selected_id(), index == 1))
	_fleet_policy.reparent(_fleet_panel, false)
	_fleet_side.item_selected.connect(func(_index: int) -> void: _refresh_fleet_panel())
	_fleet_start = _button("Начать бой", Vector2.ZERO, Vector2.ZERO, voyage.toggle_fleet_battle)
	_fleet_start.reparent(_fleet_panel, false)
	var clear := _button("Очистить поле", Vector2.ZERO, Vector2.ZERO, voyage.clear_test_enemies)
	clear.reparent(_fleet_panel, false)
	var recenter := _button("К центру поля", Vector2.ZERO, Vector2.ZERO, func() -> void:
		space.flight_field.fleet_camera_offset = Vector2.ZERO
		space.flight_field.queue_redraw())
	recenter.reparent(_fleet_panel, false)
	_fleet_status = Label.new()
	_fleet_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fleet_panel.add_child(_fleet_status)


func _refresh_fleet_panel() -> void:
	if not is_instance_valid(_fleet_panel):
		return
	_fleet_start.text = "Остановить бой" if voyage.fleet_running else "Начать бой"
	var sides := {}
	for ship in voyage.enemies:
		if not ship.disabled():
			sides[ship.body.fleet_side] = true
	_fleet_start.disabled = not voyage.fleet_running and sides.size() < 2
	_fleet_side.disabled = voyage.fleet_running
	_fleet_weapon.disabled = voyage.fleet_running
	_fleet_environment.disabled = voyage.fleet_running
	_fleet_policy.disabled = voyage.fleet_running
	_fleet_policy.select(voyage.fleet_computer.policy_index(_fleet_side.get_selected_id()))
	var summary := PackedStringArray()
	for side in Voyage.FLEET_COLORS.size():
		var count := voyage.enemies.filter(func(ship: Voyage.EnemyShip) -> bool:
			return ship.body.fleet_side == side and not ship.disabled()).size()
		if count > 0:
			var order: Dictionary = voyage.fleet_computer.orders.get(side, {})
			var plan := Voyage.FleetTactics.title(order.plan, order.pattern) if not order.is_empty() else "Расстановка"
			var target: Variant = order.get("target")
			var goal := " → %s" % target.call_sign if is_instance_valid(target) else ""
			summary.append("%d · %d кораблей · %s%s" % [side + 1, count, plan, goal])
	_fleet_status.text = "\n".join(summary)


func _build_test_panel() -> void:
	_test_panel = Control.new()
	_test_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_test_panel)
	_spawn_drill = _test_button("+ Бур", Vector2(816, 177), Vector2(120, 33),
		voyage.add_test_enemy.bind(Voyage.Opponent.DRILL))
	_spawn_fighter = _test_button("+ Истребитель", Vector2(946, 177), Vector2(122, 33),
		voyage.add_test_enemy.bind(Voyage.Opponent.FIGHTER))
	_spawn_missile_fighter = _test_button("+ Ракетный", Vector2(816, 216), Vector2(163, 30),
		voyage.add_test_enemy.bind(Voyage.Opponent.MISSILE_FIGHTER))
	_spawn_swarm = _test_button("+ Роевик", Vector2(986, 216), Vector2(82, 30),
		voyage.add_test_enemy.bind(Voyage.Opponent.SWARM))
	_spawn_interceptor = _test_button("+ Перехватчик", Vector2(816, 251), Vector2(136, 30),
		voyage.add_test_enemy.bind(Voyage.Opponent.INTERCEPTOR))
	_clear_targets = _test_button("Убрать всех", Vector2(958, 251), Vector2(110, 30), voyage.clear_test_enemies)
	_damage_check("Урон игроку", 282, true)
	_damage_check("Урон противникам", 310, false)
	_test_mass_value = _label("", Vector2(816, 348), 15, _test_panel)
	_test_slider(373, 0.5, 3.0, true)
	_test_thrust_value = _label("Тяга  1.00×", Vector2(816, 410), 15, _test_panel)
	_test_slider(440, 0.25, 2.0, false)
	_test_button("+ Союзные истребители", Vector2(816, 471), Vector2(252, 29),
		voyage.add_test_fleet.bind(Voyage.Opponent.FIGHTER))
	_test_button("+ Союзные ракетчики", Vector2(816, 503), Vector2(252, 29),
		voyage.add_test_fleet.bind(Voyage.Opponent.MISSILE_FIGHTER))
	_weapon_select.position.y = 570
	_update_test_physics_labels()


func _build_security_controls() -> void:
	_recruit_role = _choices(Vector2(32, 683), 202.0)
	for profile in Voyage.DeckSimulation.SPECIALTIES:
		_recruit_role.add_item(profile.role)
	_recruit_role.select(Voyage.DeckSimulation.FIGHTER)
	_hire_test_crew = _button("Нанять", Vector2(242, 683), Vector2(100, 28), _hire_on_range)
	_remove_test_crew = _button("Удалить выбранного", Vector2(352, 683), Vector2(194, 28), _remove_on_range)
	_hack_button = _button("Взлом систем", Vector2(803, 529), Vector2(200, 34), _open_hacking)
	_hack_panel = HackingPanel.new()
	_hack_panel.z_index = 18
	add_child(_hack_panel)
	_hack_panel.size = get_viewport_rect().size
	_hack_panel.build(_overlay_style())
	_hack_panel.dismissed.connect(_close_hacking)
	_hack_panel.hide()


func _choices(at: Vector2, width: float) -> OptionButton:
	var choices := OptionButton.new()
	choices.position = at
	choices.custom_minimum_size.x = width
	choices.size = Vector2(width, 28)
	choices.fit_to_longest_item = false
	choices.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choices.focus_mode = Control.FOCUS_NONE
	add_child(choices)
	return choices


func _hire_on_range() -> void:
	if voyage.in_arena:
		var specialty := _recruit_role.selected
		voyage.deck.hire_member(Voyage.DeckSimulation.SPECIALTIES[specialty].role, specialty)


func _remove_on_range() -> void:
	if voyage.in_arena and mode == Mode.DECK and voyage.battle_result.is_empty():
		voyage.deck.remove_member(deck.selected_member())


func _refresh_security_controls() -> void:
	var on_deck := mode == Mode.DECK and voyage.battle_result.is_empty()
	_recruit_role.visible = on_deck and voyage.in_arena
	_hire_test_crew.visible = _recruit_role.visible
	_hire_test_crew.disabled = not voyage.deck.available_berth()
	_remove_test_crew.visible = _recruit_role.visible
	_remove_test_crew.disabled = voyage.deck.crew.is_empty()
	_hack_button.visible = on_deck and voyage.deck.has_hacker()


func _open_hacking() -> void:
	if _hack_panel.visible:
		_close_hacking()
		return
	if not voyage.deck.has_hacker():
		return
	_close_modes()
	_hack_was_paused = get_tree().paused
	get_tree().paused = true
	_hack_panel.open(voyage)


func _close_hacking() -> void:
	if _hack_panel == null or not _hack_panel.visible:
		return
	_hack_panel.hide()
	get_tree().paused = _hack_was_paused


func _test_button(title: String, at: Vector2, size: Vector2, action: Callable) -> Button:
	var button := _button(title, at, size, action)
	button.reparent(_test_panel)
	button.add_theme_font_size_override("font_size", 14)
	return button


func _damage_check(title: String, y: float, player: bool) -> void:
	var box := CheckButton.new()
	box.position = Vector2(816, y)
	box.size = Vector2(252, 28)
	box.text = title
	box.button_pressed = true
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(func(enabled: bool) -> void:
		if player:
			voyage.set_test_damage(enabled, voyage.enemy_damage)
		else:
			voyage.set_test_damage(voyage.player_damage, enabled))
	_test_panel.add_child(box)


func _test_slider(y: float, lower: float, upper: float, mass: bool) -> void:
	var slider := HSlider.new()
	slider.position = Vector2(818, y)
	slider.size = Vector2(247, 24)
	slider.min_value = lower
	slider.max_value = upper
	slider.step = 0.05
	slider.value = 1.0
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value: float) -> void:
		if mass:
			voyage.set_test_physics(value, voyage.test_thrust)
		else:
			voyage.set_test_physics(voyage.test_mass, value)
		_update_test_physics_labels())
	_test_panel.add_child(slider)


func _update_test_physics_labels() -> void:
	_test_mass_value.text = "Масса  %.2f×  (%.1f)" % [voyage.test_mass, Voyage.RESCUE_MODEL.mass * voyage.test_mass]
	_test_thrust_value.text = "Тяга  %.2f×" % voyage.test_thrust


func _label(value: String, at: Vector2, font_size: int, parent: Node) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _set_shortcut(button: Button, title: String, action: String) -> void:
	button.text = title
	button.tooltip_text = "%s · %s" % [title, _bindings.key_label(action)]


func _show_alert(tile: Vector2i, breach: bool, message: String) -> void:
	var interior := voyage.deck
	var room: int = interior.hull.room_at.get(tile, -1)
	if message.begins_with("ЭМИ"):
		_notify(message, "emp", func() -> bool: return not interior.emp_timers.is_empty() or interior.emp_recovery_time > 0.0)
	elif breach:
		_notify(message, "breach:%d" % room, func() -> bool:
			for cell in interior.hull.breaches:
				if interior.hull.room_at.get(cell, -1) == room:
					return true
			return false)
		_notify("Повреждение — " + interior.ROOM_NAMES[interior.tile_kind(tile)].capitalize(), "damage:%d" % room,
			func() -> bool: return interior.hull.condition(tile) < 1.0)
	else:
		_notify(message, "damage:%d" % room, func() -> bool: return interior.hull.condition(tile) < 1.0)


func _show_security_alert(kind: String, subject: Variant, message: String) -> void:
	_notify(message, "%s:%s" % [kind, str(subject)], _security_alert_active.bind(kind, subject))


func _security_alert_active(kind: String, subject: Variant) -> bool:
	match kind:
		"boarding": return voyage._boarded()
		"computer": return voyage.deck.computer_interrupted()
		"room": return voyage.deck.hacked(subject)
		"door": return voyage.deck.doors.has(subject) and voyage.deck.doors[subject].lock_time > 0.0
	return false


func _notify(message: String, key := "", active := Callable()) -> void:
	if key.is_empty():
		key = message
	if _dismissed_alerts.has(key):
		return
	for entry in _alerts:
		if entry.key == key:
			if entry.text != message:
				entry.text = message
				entry.label.text = message
			return
	var line := Label.new()
	line.text = message
	line.position = Vector2(36, 7)
	line.size = Vector2(211, 38)
	line.modulate.a = 0.0
	line.add_theme_font_size_override("font_size", 13)
	line.add_theme_color_override("font_color", Color("#ffcfaa"))
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(36, 39)
	panel.clip_contents = true
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_to_group("alert_panels")
	panel.gui_input.connect(_dismiss_alert.bind(key))
	var outline := _style(Color(0.067, 0.112, 0.174, 0.93), Color("#945d5b"))
	outline.set_corner_radius_all(7)
	panel.add_theme_stylebox_override("panel", outline)
	var icon := Label.new()
	icon.text = "!" if key.begins_with("threat") else ("✚" if key.begins_with("crew") else "◈")
	icon.position = Vector2(11, 6)
	icon.add_theme_color_override("font_color", Color("#ffbb91"))
	icon.add_theme_font_size_override("font_size", 18)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)
	panel.add_child(line)
	panel.mouse_entered.connect(_expand_alert.bind(panel, line, true))
	panel.mouse_exited.connect(_expand_alert.bind(panel, line, false))
	_alert_stack.add_child(panel)
	_alerts.append({"key": key, "text": message, "node": panel, "label": line, "active": active})
	_size_alerts()


func _expand_alert(panel: Panel, line: Label, expanded: bool) -> void:
	var previous: Variant = panel.get_meta("hover_tween", null)
	if previous is Tween and previous.is_valid():
		previous.kill()
	var height := maxf(39.0, line.get_line_count() * 18.0 + 14.0)
	var tween := panel.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	panel.set_meta("hover_tween", tween)
	tween.tween_property(panel, "custom_minimum_size:x", 255.0 if expanded else 36.0, 0.18)
	tween.tween_property(panel, "custom_minimum_size:y", height if expanded else 39.0, 0.18)
	tween.tween_property(line, "modulate:a", 1.0 if expanded else 0.0, 0.15)


func _size_alerts() -> void:
	_alert_scroll.visible = not _alerts.is_empty()
	_alert_scroll.size.y = minf(384.0, _alert_stack.get_combined_minimum_size().y)


func _dismiss_alert(event: InputEvent, key: String) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	for index in _alerts.size():
		if _alerts[index].key == key:
			var active: Callable = _alerts[index].active
			if active.is_valid():
				_dismissed_alerts[key] = active
			_remove_alert(index)
			get_viewport().set_input_as_handled()
			return


func _remove_alert(index: int) -> void:
	var node: Control = _alerts[index].node
	_alert_stack.remove_child(node)
	node.queue_free()
	_alerts.remove_at(index)
	_size_alerts()


func _check_low_health() -> void:
	for member in voyage.deck.crew:
		if member.health > 0.0 and member.health_ratio() <= 0.30:
			_notify("%s · мало здоровья" % member.title, "crew:%d" % member.get_instance_id(),
				func() -> bool: return member in voyage.deck.crew and member.health > 0.0 and member.health_ratio() <= 0.30)


func _check_threats() -> void:
	if voyage.fleet_arena:
		return
	if _threat_system != voyage.current_system:
		_threat_system = voyage.current_system
		_threat_announced = false
	var threat := _threat_active(_threat_system)
	if threat and not _threat_announced and voyage.battle_result.is_empty():
		_threat_announced = true
		get_tree().paused = true
		if mode == Mode.MAP:
			_paused_before_map = true
		_notify("Противники обнаружены", "threat:%d" % _threat_system, _threat_active.bind(_threat_system))


func _threat_active(system: int) -> bool:
	return system == voyage.current_system and (not voyage.enemies.is_empty() or not voyage.drones.is_empty())


func _toggle_slow() -> void:
	_slow_motion = not _slow_motion
	_physics_process(0.0)


func _physics_process(_delta: float) -> void:
	var speed := 0.25 if _slow_motion else 1.0
	if voyage.simulation_speed != speed:
		voyage.simulation_speed = speed
		deck.simulation.simulation_speed = speed
		deck.queue_redraw()
		_refresh()


func _process(_delta: float) -> void:
	if _training != null and not get_tree().paused:
		_training.advance(mode == Mode.DECK)
	if DisplayServer.get_name() != "headless":
		var playing_laser := is_instance_valid(voyage.laser_beam) and not get_tree().paused
		if playing_laser and not _laser_audio.playing:
			_laser_audio.play()
		elif not playing_laser and _laser_audio.playing:
			_laser_audio.stop()
	for index in range(_alerts.size() - 1, -1, -1):
		var active: Callable = _alerts[index].active
		if active.is_valid() and not active.call():
			_remove_alert(index)
	for key in _dismissed_alerts.keys():
		if not _dismissed_alerts[key].call():
			_dismissed_alerts.erase(key)


func _play_shot(kind: int) -> void:
	if DisplayServer.get_name() != "headless" and _shot_audio.has(kind):
		_shot_audio[kind].play()


func _return_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


func _toggle_arena() -> void:
	voyage.in_arena = not voyage.in_arena
	_reset()


func _reset() -> void:
	if session == Session.GALAXY:
		_show_galaxy_load()
		return
	get_tree().paused = false
	mode = Mode.FLIGHT
	_paused_before_map = false
	space.selected = -1
	while not _alerts.is_empty():
		_remove_alert(0)
	_dismissed_alerts.clear()
	_threat_announced = false
	_threat_system = -1
	_slow_motion = false
	_physics_process(0.0)
	_adventure_panel.hide()
	_computer_panel.hide()
	_hack_panel.hide()
	_pause_overlay.hide()
	if session == Session.ADVENTURE:
		voyage.start_adventure(true)
	else:
		voyage.reset()
	if _training != null:
		_training.reset(voyage)
	deck._select(1)
	_apply_mode()


func _input(event: InputEvent) -> void:
	if is_instance_valid(_debug_console):
		var toggled: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10
		var closing: bool = _debug_console.visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE
		if toggled or closing:
			_debug_console.call("toggle")
			get_viewport().set_input_as_handled()
			return
		if _debug_console.visible:
			return
	if is_instance_valid(_settings_overlay) and _settings_overlay.is_binding_key():
		return
	if voyage.fleet_arena and _fleet_camera_dragging:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
			_fleet_camera_dragging = false
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion:
			if not (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) or not _fleet_camera_available():
				_fleet_camera_dragging = false
			else:
				_pan_fleet_camera(event.relative)
				get_viewport().set_input_as_handled()
				return
	var is_key: bool = event is InputEventKey and event.pressed and not event.echo
	if is_key and _map_search.visible and (_map_search.has_focus() or _map_search_results.visible):
		if event.physical_keycode == KEY_ESCAPE:
			_map_search.release_focus()
			_map_search_results.hide()
			get_viewport().set_input_as_handled()
			return
		if _map_search.has_focus():
			return
	if is_key and event.physical_keycode == KEY_ESCAPE:
		_back_one_level()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and _map_search_results.visible \
			and not _map_search_results.get_global_rect().has_point(event.position) and not _map_search.get_global_rect().has_point(event.position):
		_map_search_results.hide()
		_map_search.release_focus()
	var unobstructed_mouse: bool = event is InputEventMouseButton and event.pressed and (event.button_index > MOUSE_BUTTON_MIDDLE or not _over_interface())
	if not is_key and not unobstructed_mouse:
		return
	for action in ["toggle_deck", "toggle_map", "toggle_computer", "toggle_journal", "toggle_scanner", "slow_time", "tactical_pause"]:
		if event.is_action_pressed(action, false, true):
			_unhandled_input(event)
			return


func _back_one_level() -> void:
	if is_instance_valid(_galaxy_load) and _galaxy_load.visible:
		_galaxy_load.hide()
	elif is_instance_valid(_settings_overlay):
		_close_settings()
	elif _merchant_panel.visible:
		_close_merchant()
	elif _market.visible:
		_close_market()
	elif _galaxy_station.visible or _adventure_panel.visible or _mission_journal.visible:
		_close_journal()
	elif _computer_panel.visible:
		_close_computer()
	elif _hack_panel.visible:
		_close_hacking()
	elif _pause_overlay.visible:
		_close_pause()
	elif voyage.scan_enemy:
		_toggle_scan()
	elif mode != Mode.FLIGHT:
		_back_screen()
	elif voyage.battle_result.is_empty():
		_open_pause()


func _over_interface() -> bool:
	if _hack_panel.visible or _scan_window.visible and _scan_window.get_rect().has_point(get_global_mouse_position()):
		return true
	var hovered := get_viewport().gui_get_hovered_control()
	while is_instance_valid(hovered):
		if hovered is BaseButton or hovered is Range or hovered is ScrollContainer or hovered is LineEdit or hovered.is_in_group("alert_panels"):
			return true
		hovered = hovered.get_parent_control()
	return false


func _fleet_camera_available() -> bool:
	return not _pause_overlay.visible and not is_instance_valid(_settings_overlay)


func _pan_fleet_camera(delta: Vector2) -> void:
	var field := space.flight_field
	var local_delta: Vector2 = field.frame.get_global_transform_with_canvas().affine_inverse().basis_xform(delta)
	field.fleet_camera_offset -= local_delta / voyage.computer.zoom()
	field.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_debug_console) and _debug_console.visible:
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)
	if voyage.fleet_arena:
		if event is InputEventPanGesture and _fleet_camera_available() and not _over_interface():
			var frame: Control = space.flight_field.frame
			var point: Vector2 = frame.get_global_transform_with_canvas().affine_inverse() * event.position
			if Rect2(Vector2.ZERO, frame.size).has_point(point):
				_pan_fleet_camera(-event.delta * 30.0)
				get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and _fleet_camera_available() and not _over_interface():
			var field := space.flight_field
			var local_point: Vector2 = field.frame.get_global_transform_with_canvas().affine_inverse() * event.position
			if event.button_index == MOUSE_BUTTON_MIDDLE and Rect2(Vector2.ZERO, field.frame.size).has_point(local_point):
				_fleet_camera_dragging = true
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_LEFT and not get_tree().paused \
					and Rect2(Vector2.ZERO, Vector2(_fleet_panel.position.x - field.frame.position.x, field.frame.size.y)).has_point(local_point):
				voyage.place_fleet_ship(field.screen_to_world(local_point), _fleet_side.selected, _fleet_weapon.get_selected_id())
				get_viewport().set_input_as_handled()
		elif pressed and event.is_action_pressed("tactical_pause", false, true):
			_toggle_pause()
		return
	if not pressed or not voyage.battle_result.is_empty():
		return
	if event.is_action_pressed("toggle_deck", false, true):
		_navigate(Mode.DECK)
	elif event.is_action_pressed("toggle_map", false, true):
		_navigate(Mode.MAP)
	elif event.is_action_pressed("toggle_journal", false, true):
		_open_journal()
	elif event.is_action_pressed("toggle_computer", false, true):
		_open_computer()
	elif event.is_action_pressed("toggle_scanner", false, true):
		_close_modes()
		if mode != Mode.FLIGHT:
			_return_to_flight()
		_toggle_scan()
	elif event.is_action_pressed("slow_time", false, true):
		_toggle_slow()
	elif event.is_action_pressed("tactical_pause", false, true):
		_toggle_pause()
	elif event.is_action_pressed("cycle_weapon", false, true):
		voyage.cycle_weapon()
	elif event.is_action_pressed("dock_ship", false, true) and mode == Mode.FLIGHT:
		_interact()
	elif event.is_action_pressed("confirm_jump", false, true) and mode == Mode.MAP:
		_interact()
	elif event is InputEventMouseButton and mode == Mode.FLIGHT and not get_tree().paused and SpaceDisplay.GALAXY_FIELD.has_point(event.position) \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		voyage.set_computer("zoom", clampi(voyage.computer.levels.zoom + step, 0, 2))
	else:
		return
	get_viewport().set_input_as_handled()


func _button(title: String, at: Vector2, size: Vector2, callback: Callable, toggle := false) -> Button:
	var button := Button.new()
	button.text = title
	button.position = at
	button.size = size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.toggle_mode = toggle
	_bindings.control_font(button, 16)
	button.add_theme_stylebox_override("normal", _style(Color("#101e2e"), Color("#30465c")))
	button.add_theme_stylebox_override("hover", _style(Color("#20374c"), Color("#78ead0")))
	button.add_theme_stylebox_override("pressed", _style(Color("#213c50"), Color("#78ead0")))
	button.add_theme_stylebox_override("disabled", _style(Color("#141e2a"), Color("#263446")))
	button.pressed.connect(callback)
	add_child(button)
	return button


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	return style
