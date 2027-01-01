extends SceneTree

const Galaxy = preload("res://flight/galaxy.gd")
const Run = preload("res://flight/run.gd")
const Voyage = Run.Voyage
const RUN := preload("res://flight/run.tscn")
const MENU := preload("res://ui/main_menu.tscn")
const DebugConsole = preload("res://ui/debug_console.gd")
const TICK := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	for form in Galaxy.FORM_NAMES.size():
		var world := Galaxy.new()
		world.generate("регрессия", 320, 6, form, "")
		var duplicate_world := Galaxy.new()
		duplicate_world.generate("регрессия", 320, 6, form, "")
		_check(world.systems == duplicate_world.systems, "All shapes reproduce the world from a seed")
		_check(world.systems.size() == 320 and world.systems[0].owner == -1, "The neutral start is present")
		var owners := {}
		for star in world.systems:
			if star.owner >= 0:
				owners[star.owner] = true
		_check(owners.size() == 6 and world.territorial_seats.size() == 6, "All requested empires have borders")
		for territory in world.territory_cells:
			_check(territory.size() >= 3, "The territorial polygon has a visible area")
		for index in range(1, world.systems.size()):
			var route := world.itinerary(0, index)
			_check(not route.is_empty() and route[-1] == index, "All systems are reachable within jump range")
			if route.is_empty():
				break
		if form == 1:
			_check(world.map_extent.x > world.map_extent.y * 1.8, "The Milky Way is a band of stars")
	_test_politics()
	_test_derelict_research()
	_test_research_services()
	_test_save_removal()
	await _test_session()
	if failures == 0:
		print("Galaxy regression checks passed.")
	quit(failures)


func _test_politics() -> void:
	var world := Galaxy.new()
	world.generate("politics", Galaxy.MIN_SYSTEMS, 2, 0, "Дипломатия")
	world.systems.resize(6)
	for sector in world.systems.size():
		var star := world.systems[sector]
		star.owner = -1 if sector == 0 else (0 if sector == 1 else 1)
		star.station = "База" if sector in [1, 4, 5] else ""
		star.capital = sector == 1
		star.tier = 2 if sector in [1, 4] else 1
		star.map = Vector2(float([-5, 0, 2, 4, 6, 9][sector]), 0.0)
	world._rebuild_links()
	var politics := world.politics
	politics.initialize(world)
	_check(is_equal_approx(politics.influence[2][0], 4.0 * politics.influence[3][0]),
		"Doubling the distance quarters a station's influence")
	_check(politics.garrison(world, 1) == 10 and politics.garrison(world, 4) in [4, 5],
		"Capitals have ten ships and forts have four or five")
	for day in Galaxy.Politics.TRANSFER_DAYS - 1:
		politics._advance_control(world)
	_check(world.systems[2].owner == 1 and politics.pressure[2].days == Galaxy.Politics.TRANSFER_DAYS - 1,
		"The stronger state must maintain its lead for the full transfer period")
	world.defenses[1] = {"integrity": 0.0}
	politics.refresh(world)
	politics._advance_control(world)
	_check(not politics.pressure.has(2) and is_zero_approx(politics.influence[2][0]),
		"Losing the influence source resets the transfer countdown")
	world.defenses.erase(1)
	politics.refresh(world)
	for day in Galaxy.Politics.TRANSFER_DAYS:
		politics._advance_control(world)
	_check(world.systems[2].owner == 0 and not politics.pressure.has(2),
		"Continuous influence changes territorial ownership and clears the countdown")

	var pair := Vector2i(0, 1)
	politics.relations[pair] = -30
	var before := politics.relation(0, 1)
	world.close_contract(Galaxy.Contract.DELIVERY, {"source": 1, "target": 5, "owner": 0, "target_owner": 1}, "Сдано")
	_check(politics.relation(1, 0) == before + 8, "Cross-border quests change a shared diplomatic relationship")
	politics.apply_event(world, Galaxy.Politics.PIRATE_EVENT, 1, 5)
	var traffic := world.traffic.forecast(world.systems[5], 5, world.day, world.seed_text, [],
		politics.pirate_pressure(5, 1))
	_check(traffic.get("ambush", false) and politics.relation(0, 1) < before,
		"Pirate funding worsens relations and creates a real convoy ambush")

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	politics.relations[pair] = -80
	politics._start_campaign(world, politics._borders(world), rng)
	_check(not politics.campaigns.is_empty(), "A hostile neighbor can dispatch an invasion")
	if not politics.campaigns.is_empty():
		var operation: Dictionary = politics.campaigns.values()[0]
		var copy := Galaxy.Politics.new()
		copy.initialize(world, politics.checkpoint().duplicate(true))
		_check(copy.checkpoint() == politics.checkpoint(), "Diplomatic saves preserve pending campaigns and events")
		world.day = operation.arrival
		politics.relations[pair] = 0
		politics._resolve_campaigns(world, rng)
		_check(politics.campaigns.is_empty() and world.systems[operation.target].owner == operation.rival,
			"A diplomatic thaw cancels a pending invasion without taking territory")
		politics.relations[pair] = -80
		politics.campaigns[3] = {"source": 1, "target": 3, "actor": 0, "rival": 1,
			"ships": 6, "arrival": world.day, "relief": PackedInt32Array()}
		politics._resolve_campaigns(world, rng)
		_check(world.systems[3].owner == 0 and politics.campaigns.is_empty(),
			"A stronger attacking fleet can seize a system")


func _test_derelict_research() -> void:
	var world := Galaxy.new()
	world.generate("derelict research", Galaxy.MIN_SYSTEMS, 2, 0, "Испытание")
	var stages := Galaxy.CloakedDerelict.Stage
	_check(0 not in world.quest_labs(), "Independent scientists decline to research the recovered weapon")
	var lab := world.quest_labs()[0]
	var owner: int = world.systems[lab].owner
	var quest := world.derelict
	quest.diagnose(lab, world.day)
	_check(quest.stage == stages.DIAGNOSIS, "Analysis waits a day")
	world.advance_day()
	_check(quest.stage == stages.OFFER, "The paid offer follows diagnosis")
	var paid_day := world.day
	quest.order_repair(owner, paid_day)
	var new_owner := 1 - owner
	world.change_control(lab, new_owner, "Regression")
	quest.deliver_samples(world.day)
	for step in quest.REPAIR_DAYS - 1:
		world.advance_day()
	_check(quest.stage == stages.REPAIR, "Getting the samples starts the five-day repair")
	world.advance_day()
	_check(quest.stage == stages.READY, "The original becomes available after five days")
	var restored := Galaxy.CloakedDerelict.new()
	restored.restore(quest.checkpoint())
	_check(restored.checkpoint() == quest.checkpoint(), "The research checkpoint preserves deliveries and timers")
	while world.day < paid_day + quest.BREAKTHROUGH_DAYS - 1:
		world.advance_day()
	_check(world.politics.innovations.is_empty(), "No premature breakthrough")
	world.advance_day()
	_check(world.politics.innovations.get(owner) == world.day and not world.politics.innovations.has(new_owner),
		"The country at payment gets the breakthrough after twenty days, even after the lab changes owners")
	_check(world.politics.firepower(owner) > world.politics.firepower(new_owner), "The breakthrough strengthens fleets")
	restored.restore({"system": quest.system, "stage": stages.DIAGNOSIS, "evacuation_found": true})
	_check(restored.lab == -1 and restored.breakthrough_day == 0, "Legacy saves can resume diagnosis in a lab")


func _test_research_services() -> void:
	var world := Galaxy.new()
	world.generate("repair services", Galaxy.MIN_SYSTEMS, 2, 0, "Quest services")
	var run := RUN.instantiate() as Run
	root.add_child(run)
	var voyage := run.voyage
	voyage.start_galaxy(world)
	var stages := Galaxy.CloakedDerelict.Stage
	voyage.current_system = world.derelict.system
	voyage._spawn_ship()
	voyage.ship_position = voyage.derelict_position()
	var engineer: Voyage.DeckSimulation.CrewMember
	for member in voyage.deck.crew:
		if member.specialty == Voyage.DeckSimulation.ENGINEER:
			engineer = member
			break
	var boarded := voyage.board_derelict([engineer])
	_check(boarded, "The engineer boards the derelict")
	if not boarded:
		run.free()
		return
	var secured := voyage.remove_derelict_weapon(engineer)
	var lab := world.derelict.lab
	_check(world.derelict.stage == stages.DELIVER_WEAPON and lab in world.quest_labs()
		and secured.contains(world.systems[lab].name), "Recovering the weapon immediately assigns and names a lab")
	var legacy := Galaxy.slots(world.party)[0].duplicate(true)
	legacy.derelict.lab = -1
	var migrated := Galaxy.new()
	migrated.restore_world(legacy)
	_check(migrated.derelict.lab == lab, "Loading a delivery in progress repairs the missing lab")
	voyage.current_system = 0
	voyage._moor_at_checkpoint()
	_check(not voyage.can_deliver_derelict_weapon(), "The independent starting lab declines to diagnose")
	var other_lab := -1
	for sector in world.quest_labs():
		if sector != lab:
			other_lab = sector
			break
	_check(other_lab >= 0, "The galaxy offers a meaningful choice of research stations")
	if other_lab < 0:
		run.free()
		return
	voyage.current_system = other_lab
	voyage._moor_at_checkpoint()
	_check(voyage.can_deliver_derelict_weapon(), "An alternative lab accepts the weapon before diagnosis")
	voyage.deliver_derelict_weapon()
	var original_lab := lab
	lab = other_lab
	_check(world.derelict.lab == lab, "Diagnosis begins at the selected state lab")
	world.advance_day(lab)
	voyage.current_system = original_lab
	voyage._moor_at_checkpoint()
	_check(voyage.derelict_lab_action().get("action") == "", "The other lab directs the player back to the station handling diagnosis")
	voyage.current_system = lab
	voyage._moor_at_checkpoint()
	world.credits = 500
	var offer := voyage.derelict_lab_action()
	_check(offer.action == "pay" and offer.text.contains("передадите результаты"), "The offer warns about sharing research before payment")
	voyage.continue_derelict_order("pay")
	voyage.continue_derelict_order("pay")
	_check(world.credits == 100, "Payment is collected exactly once")
	voyage.continue_derelict_order("route")
	var supply := world.derelict.supply_sector
	_check(supply >= 0 and supply != lab, "Missing samples have a reachable supply run")
	if supply >= 0:
		voyage.current_system = supply
		voyage._moor_at_checkpoint()
		voyage.continue_derelict_order("supplies")
	voyage.current_system = lab
	voyage._moor_at_checkpoint()
	_check(voyage.sellable_metal_samples() == 0, "Paid orders reserve the samples from the market")
	voyage.continue_derelict_order("materials")
	_check(world.economy.metal_samples == 0 and world.derelict.stage == stages.REPAIR, "Delivering consumes exactly three samples")
	for day in world.derelict.REPAIR_DAYS:
		world.advance_day(lab)
	voyage.continue_derelict_order("collect")
	_check(voyage.weapon == Voyage.Catalog.ARCHO and world.derelict.finished(), "The original can be collected and mounted")
	var console := DebugConsole.new()
	console.voyage = voyage
	_check(console.execute("set world/credits 1500").contains("1500") and world.credits == 1500, "The console edits validated world parameters")
	console.execute("set world/credits -1")
	_check(world.credits == 1500, "The console rejects invalid values")
	console.execute("relation 0 1 -62")
	_check(world.politics.relation(0, 1) == -62, "The console edits diplomatic standings")
	_check(voyage.save_galaxy() == ERR_UNAUTHORIZED, "Normal saves exclude staged console edits")
	_check(console.execute("save").contains("сохранено") and not voyage.debug_dirty, "The console persists edits on an explicit command")
	_test_debug_ship_modes(run, console)
	console.free()
	run.free()


func _test_debug_ship_modes(run: Run, console: DebugConsole) -> void:
	var voyage := run.voyage
	var world := voyage.galaxy
	var hull := voyage.deck.hull.integrity
	console.execute("god on")
	voyage.deck.apply_hit(20.0, 0.0, 10.0)
	_check(voyage.deck.hull.integrity == hull, "God mode protects the player's hull")
	console.execute("god off")
	voyage.deck.apply_hit(5.0, 0.0)
	_check(voyage.deck.hull.integrity < hull, "Disabling god mode restores damage")
	var enemy := voyage._spawn_enemy(voyage.ship_position + Vector2(350, 0), Voyage.Opponent.FIGHTER)
	enemy.deck.power.energy = 0.0
	voyage.deck.power.energy = 0.0
	voyage.body.shield.charge = 0.0
	console.execute("god on")
	console.execute("infinite energy on")
	console.execute("infinite shield on")
	voyage.body.shield.suppress()
	voyage.body.shield.absorb(1000.0)
	voyage.body.shield.advance(TICK, false)
	_check(voyage.body.shield.active() and voyage.body.shield.charge == voyage.body.shield.capacity
		and voyage.body.shield.emp_time == 0.0, "Infinite shielding works without an operator and through EMP")
	_check(voyage.deck.power.spend(1000.0) and voyage.deck.power.supply_thrusters(1000.0) == 1.0
		and voyage.deck.power.energy == voyage.deck.power.CAPACITY and not enemy.deck.power.can_spend(1.0),
		"Unlimited power applies only to the player's ship")
	enemy.queue_free()
	voyage.fuel = 0
	var destination := world._links[voyage.current_system][0]
	run.space.plotted = PackedInt32Array([destination])
	_check(not run.space.can_depart(), "The map refuses an unaffordable jump")
	console.execute("infinite fuel on")
	_check(voyage.request_jump(destination, run.space.plotted), "The route accepts an unlimited fuel budget")
	voyage._clear_jump()
	_check(run.space.can_depart() and voyage.jump(destination) and voyage.fuel == 0, "Infinite fuel unlocks and pays for the jump")
	var checkpoint := Galaxy.slots(world.party)[0]
	voyage.start_galaxy(world, checkpoint.ship)
	_check(not voyage.debug_invulnerable and not voyage.debug_unlimited_fuel and not voyage.deck.power.unlimited
		and not voyage.body.shield.unlimited and voyage.deck.damage_enabled and not voyage.debug_dirty,
		"Temporary console modes reset when a party is loaded")


func _test_save_removal() -> void:
	var world := Galaxy.new()
	world.generate("save-removal-a", Galaxy.MIN_SYSTEMS, 4, 0, "Проверка удаления")
	world.title += " " + world.party
	var other := Galaxy.new()
	other.generate("save-removal-b", Galaxy.MIN_SYSTEMS, 4, 0, "Другая партия")
	_check(world.write_slot({"system": 0}, false) == OK and world.write_slot({"system": 0}, true) == OK
		and other.write_slot({"system": 0}, true) == OK, "Save removal fixtures can be written")
	var saves := Galaxy.slots(world.party)
	var other_saves := Galaxy.slots(other.party)
	if saves.size() != 2 or other_saves.size() != 1:
		_check(false, "All save removal fixtures are listed")
		return
	var manual: Dictionary = saves[0] if not saves[0].automatic else saves[1]
	var auto: Dictionary = saves[0] if saves[0].automatic else saves[1]

	var menu := MENU.instantiate()
	root.add_child(menu)
	menu._show_galaxy()
	var entries: Node = menu._panel.get_child(2).get_child(0)
	for row in entries.get_children():
		var load_button := row.get_child(0) as Button
		if load_button.tooltip_text != Galaxy.slot_label(manual):
			continue
		var remove_button := row.get_child(1) as Button
		_check(remove_button.text == "Удалить", "The remove button is to the right of the load button")
		remove_button.pressed.emit()
		var prompt := menu.get_child(-1) as ConfirmationDialog
		_check(prompt.dialog_text.contains(Galaxy.slot_label(manual)) and prompt.ok_button_text == "Удалить"
			and prompt.cancel_button_text == "Отмена", "The dialog identifies the slot and has the expected actions")
		prompt.get_cancel_button().pressed.emit()
		_check(FileAccess.file_exists(manual.path), "Cancel preserves the selected save")
		remove_button.pressed.emit()
		prompt = menu.get_child(-1) as ConfirmationDialog
		prompt.get_ok_button().pressed.emit()
		break
	_check(not FileAccess.file_exists(manual.path) and FileAccess.file_exists(auto.path)
		and FileAccess.file_exists(other_saves[0].path), "Deleting a manual slot preserves auto saves and other parties")
	menu.free()

	var game := RUN.instantiate() as Run
	game.session = Run.Session.GALAXY
	game.galaxy_world = world
	root.add_child(game)
	game._open_pause()
	game._show_galaxy_load()
	_check(game._galaxy_slots.get_child_count() == 1, "The in-game list shows the remaining auto save")
	if game._galaxy_slots.get_child(0) is HBoxContainer:
		var remove_button := game._galaxy_slots.get_child(0).get_child(1) as Button
		remove_button.pressed.emit()
		var prompt := game.get_child(-1) as ConfirmationDialog
		prompt.get_ok_button().pressed.emit()
	_check(Galaxy.slots(world.party).is_empty() and game._galaxy_slots.get_child(0) is Label
		and FileAccess.file_exists(other_saves[0].path), "Deleting the auto save in-game refreshes the list without affecting other parties")
	game.free()
	paused = false
	Galaxy.remove_slot(other_saves[0])
	DirAccess.remove_absolute(Galaxy.SAVE_DIR.path_join(world.party))
	DirAccess.remove_absolute(Galaxy.SAVE_DIR.path_join(other.party))


func _test_session() -> void:
	var menu := MENU.instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._show_galaxy()
	menu._setup_galaxy()
	menu._panel.get_child(2).get_child(1).text = "регрессия"
	menu._panel.get_child(6).pressed.emit()
	await process_frame
	var game := current_scene as Run
	_check(game != null and game.session == Run.Session.GALAXY, "The new-game form starts the galaxy mode")
	if game == null:
		return
	var world := game.galaxy_world
	var voyage := game.voyage
	game.space.change_map_zoom(1)
	_check(game.space._galaxy_zoom > 1.0, "The map can be enlarged with its controls")
	game.space.change_map_zoom(-1)
	game.space.reset_map_zoom()
	_check(is_equal_approx(game.space._galaxy_zoom, 1.0), "Overview restores the map scale")
	game._navigate(Run.Mode.MAP)
	var pan := InputEventPanGesture.new()
	pan.position = Run.SpaceDisplay.GALAXY_FIELD.get_center()
	pan.delta = Vector2(2, 1)
	root.push_input(pan, true)
	_check(not game.space._galaxy_pan.is_zero_approx(), "A touchpad pan moves the galaxy map")
	var magnify := InputEventMagnifyGesture.new()
	magnify.position = pan.position
	magnify.factor = 1.4
	root.push_input(magnify, true)
	_check(game.space._galaxy_zoom > 1.0, "A touchpad pinch zooms about the cursor")
	var map_rect := Run.SpaceDisplay.GALAXY_FIELD
	var field_center := map_rect.get_center()
	var across := Run.SpaceDisplay.clip_map_segment(Vector2(-40, field_center.y), Vector2(1200, field_center.y))
	var entering := Run.SpaceDisplay.clip_map_segment(Vector2(-40, field_center.y), field_center)
	_check(across.size() == 2 and is_equal_approx(across[0].x, map_rect.position.x)
		and is_equal_approx(across[1].x, map_rect.end.x) and not entering.is_empty() and entering[1] == field_center,
		"Route legs retain the visible segment when one or both systems are offscreen")
	var full_range := game.space._jump_radius()
	var saved_fuel := voyage.fuel
	voyage.fuel = 1
	_check(game.space._jump_radius() > 0.0 and game.space._jump_radius() < full_range,
		"The jump circle reflects the fuel available for a direct jump")
	voyage.fuel = saved_fuel
	var target_name: String = voyage.system_data(35).name
	game._search_systems(target_name.to_upper())
	for index in game._map_search_results.item_count:
		if game._map_search_results.get_item_metadata(index) == 35:
			game._choose_search_result(index)
			break
	_check(game.space.selected == 35 and game.space._galaxy_point(35).is_equal_approx(field_center),
		"Case-insensitive map search selects and centers the requested system")
	var station: String = world.systems[0].station
	game._search_systems(station.to_upper())
	_check(game._map_search_results.get_item_metadata(0) == 0
		and game._map_search_results.get_item_text(0).contains(world.systems[0].name),
		"Station search gives the station and system names together")
	game._choose_search_result(0)
	_check(game.space.selected == 0 and game.space._galaxy_point(0).is_equal_approx(field_center),
		"A station match selects and centers its system")
	var legend := game._map_legend.get_popup()
	var layer: String = legend.get_item_metadata(0)
	var initial := game.space.map_layer_visible(layer)
	game._toggle_map_layer(0)
	_check(legend.is_item_checked(0) != initial and game.space.map_layer_visible(layer) != initial,
		"The legend toggles its map layer independently")
	game._toggle_map_layer(0)
	_check("neutral" in game.space.station_markers(world, 0, world.quest_labs()),
		"Independent stations have a separate marker")
	game.space.reset_map_zoom()
	game._navigate(Run.Mode.FLIGHT)
	game._open_journal()
	_check(game._galaxy_station.visible and not game._galaxy_station.station_mode
		and game._galaxy_station._tabs.current_tab == game._galaxy_station._journal_tab.get_index(),
		"Opening the journal at a station still opens the journal")
	game._close_journal()
	game._open_station()
	_check(game._galaxy_station.visible, "The station opens separately from the journal")
	game._galaxy_station._tabs.current_tab = game._galaxy_station._market_tab.get_index()
	_check(game._galaxy_station._crew_shop.is_visible_in_tree() and game._galaxy_station._gear_shop.is_visible_in_tree(),
		"The station market shows separate sections for crew and equipment")
	_check(ThemeDB.fallback_font.has_char(0xe000), "The shared game font has the custom currency glyph")
	game._open_station()
	_check(not game._galaxy_station.visible and not game.get_tree().paused, "The station button closes its own window")
	game._open_station()
	game._open_market()
	_check(game._market.visible and not game._galaxy_station.visible and game._market._rows.size() == 7,
		"The standalone exchange lists companies")
	_check(world.economy.companies.filter(func(company: Dictionary) -> bool: return company.sector == "Перевозки").size() == 3,
		"The exchange lists exactly three shipping companies")
	world.economy.set_tracking(1, true)
	_check(world.economy.tracked == PackedInt32Array([0, 1]), "The watchlist supports more than one issuer")
	game._market._chart.percent = true
	await process_frame
	var original_credits := world.credits
	voyage.trade_galaxy_good(0, true)
	voyage.trade_galaxy_share(0, true)
	_check(world.credits < original_credits and world.economy.cargo[0] == 1
		and world.economy.shares.get(0) == 1, "Goods and shares can both be bought through a station")
	game._close_journal()

	world.credits = 250
	var candidates := world.recruits(0, Voyage.DeckSimulation.SPECIALTIES.size())
	var headcount := voyage.deck.crew.size()
	voyage.hire_galaxy_recruit(candidates[0].id)
	_check(voyage.deck.crew.size() == headcount + 1 and voyage.deck.crew.back().rank == candidates[0].rank,
		"The yard hires a crew member at the listed qualification")
	world.credits = 250
	var refit: String = world.module_stock(0).keys()[0]
	voyage.buy_galaxy_refit(refit)
	_check(world.refits[refit] == 1 and voyage.deck.upgrade_levels[refit] == 1,
		"Buying a station module applies its upgrade")
	world.delivery = {"target": 0, "source": 1, "reward": 35, "owner": -1}
	var balance_before := world.credits
	voyage._finish_docking()
	_check(world.credits == balance_before and not world.delivery.is_empty(),
		"Docking leaves the delivery and payment pending")
	game._open_journal()
	_check(game._galaxy_station._turn_in.visible, "Turn-in is available at the destination in the journal")
	game._close_journal()
	game._open_station()
	var panel := game._galaxy_station
	panel._tabs.current_tab = panel._contracts_tab.get_index()
	var delivery_row := panel._contracts.get_child(0)
	var details := delivery_row.get_child(3) as Button
	details.button_pressed = true
	_check(panel._contracts.get_child(1).visible, "Contract details expand below the listing")
	var deliver := delivery_row.get_child(4) as Button
	_check(deliver.is_visible_in_tree() and deliver.text == "Сдать груз", "Turn-in is listed in station contracts")
	deliver.pressed.emit()
	_check(world.credits == balance_before + 35 and world.delivery.is_empty(),
		"The manual turn-in pays the reward once and clears the delivery")
	game._close_journal()
	var survey_offer := world.contract_offer(0, Galaxy.Contract.SURVEY)
	var escort_offer := world.contract_offer(0, Galaxy.Contract.ESCORT)
	var hunt_offer := world.contract_offer(0, Galaxy.Contract.HUNT)
	_check(not survey_offer.is_empty() and not escort_offer.is_empty() and not hunt_offer.is_empty(),
		"The station has research, escort, and pirate contracts")
	voyage.interact_with_contract(Galaxy.Contract.SURVEY)
	_check(not voyage.station_contracts().any(func(job: Dictionary) -> bool: return job.kind == Galaxy.Contract.SURVEY),
		"Accepted unfinished contracts are kept out of the station listings")
	voyage.computer.configure("survey", 1)
	_check(world.cost(0, survey_offer.target) == 0 and not voyage.can_survey(survey_offer.target),
		"Research contracts require a target beyond a direct jump from the issuing station")
	var survey_route := world.itinerary(0, survey_offer.target)
	voyage.current_system = survey_route[survey_route.size() - 2]
	game._navigate(Run.Mode.MAP)
	game.space._set_galaxy_hover(survey_offer.target)
	game.space._process(Run.SpaceDisplay.SURVEY_SECONDS * 0.5)
	_check(not world.surveys.has(survey_offer.target), "The scanner waits for the hover circle to fill")
	game.space._process(Run.SpaceDisplay.SURVEY_SECONDS * 0.5)
	_check(world.surveys.get(survey_offer.target, {}).has("unknown"), "A completed hover produces signature counts")
	voyage.current_system = 0
	game._navigate(Run.Mode.FLIGHT)
	_check(voyage.station_contracts().any(func(job: Dictionary) -> bool: return job.kind == Galaxy.Contract.SURVEY and job.ready),
		"A successful scan unlocks turn-in at the issuing station")
	voyage.interact_with_contract(Galaxy.Contract.SURVEY)
	_check(not world.contracts.has(Galaxy.Contract.SURVEY), "Reporting the survey pays and clears the active contract")
	_check(world.contract_offer(0, Galaxy.Contract.SURVEY).is_empty()
		and voyage.journal_contracts().any(func(job: Dictionary) -> bool: return job.kind == Galaxy.Contract.SURVEY and job.result == "Сдано"),
		"The contract appears in the journal and cannot be reissued at its source")
	var saved_day := world.day
	world.day += 3
	_check(world.contract_offer(0, Galaxy.Contract.SURVEY).is_empty(), "A station does not regenerate solved contracts over time")
	world.day = saved_day
	var price := voyage.station_quote(Galaxy.Service.FUEL)
	_check(price.x == 0, "A full fuel tank requires no service")
	voyage.fuel = 15
	world.credits = 7
	var quote := voyage.station_quote(Galaxy.Service.FUEL)
	_check(quote == Vector3i(5, 2, 3) and voyage.buy_station_service(Galaxy.Service.FUEL)
		and voyage.fuel == 17 and world.credits == 1, "The neutral station offers partial service at the quoted price")
	voyage.fuel = Galaxy.FUEL_CAPACITY
	world.credits = Galaxy.STARTING_CREDITS
	var other := -1
	for index in range(1, world.systems.size()):
		if not world.systems[index].station.is_empty() and world.systems[index].owner >= 0:
			other = index
			break
	var owner: int = world.systems[other].owner
	world.change_standing(owner, 70)
	_check(world.unit_price(owner, Galaxy.Service.FUEL) == 0, "An allied empire waives service fees")
	world.change_standing(owner, -150)
	_check(world.standing(owner) == Galaxy.Standing.WANTED, "A hostile empire reaches the wanted status")
	world.change_standing(owner, 80)
	voyage.computer.configure("survey", 1)
	voyage.survey_system(0)
	_check(world.surveys.has(0) and world.surveys[0].station == "Вольный маяк", "The sector scanner stores the observed station")

	_check(voyage.docked and voyage.fuel == Galaxy.FUEL_CAPACITY, "The new ship starts moored and refuelled")
	var destination := -1
	var route := PackedInt32Array()
	for index in range(1, world.systems.size()):
		route = world.itinerary(0, index)
		if route.size() >= 3 and world.itinerary_cost(0, route) <= voyage.fuel:
			destination = index
			break
	_check(destination >= 0, "A multi-hop itinerary can be reached with one tank")
	if destination < 0:
		_cleanup(world)
		return
	game._navigate(Run.Mode.MAP)
	game._select_destination(destination)
	_check(game.space.can_depart(), "The map controls offer the plotted route")
	game._interact()
	_check(not voyage.docked and not voyage.body.fixed, "Starting a jump releases docking clamps")
	_check(voyage.jump_target == route[0] and not voyage.fire()
		and voyage.save_galaxy() == ERR_BUSY, "Weapons and saving are unavailable while charging")
	_tick(voyage, 208)
	_check(voyage.current_system == route[0] and voyage.jump_target == -1 and voyage.transit_remaining > 0.0,
		"The ship is briefly present in the intermediate system")
	var remaining := voyage.fuel
	_check(voyage.warp_arrival_remaining == Voyage.WARP_ARRIVAL_SECONDS
		and voyage.transit_remaining >= voyage.warp_arrival_remaining, "Every leg starts an arrival animation and leaves it time to finish")
	voyage.cancel_jump()
	_tick(voyage, 120)
	_check(voyage.current_system == route[0] and voyage.fuel == remaining, "Stopping keeps the current system and unspent fuel")
	var onwards := world.itinerary(voyage.current_system, destination)
	_check(voyage.request_jump(destination, onwards) and voyage.jump_remaining > Voyage.JUMP_CHARGE,
		"A stopped ship must charge again")
	var before := voyage.fuel
	var charge_cost := world.itinerary_cost(voyage.current_system, onwards)
	_tick(voyage, 208)
	var layover := voyage.transit_remaining
	_tick(voyage, ceili(layover / TICK) + 1)
	_check(voyage.jump_target >= 0 and voyage.jump_remaining <= Voyage.JUMP_STRETCH,
		"Transit legs depart without another full charge")
	_tick(voyage, ceili(float(onwards.size()) * (layover + Voyage.JUMP_STRETCH) / TICK) + 10)
	_check(voyage.current_system == destination and voyage.fuel == before - charge_cost,
		"Transit arrives at the selected system and spends fuel once per leg")

	var position := voyage.ship_position + Vector2(102, -40)
	voyage.ship_position = position
	voyage.velocity = Vector2(8, 24)
	voyage.deck.hull.integrity = 71.0
	voyage.deck.hull.rooms[0].oxygen = 0.41
	voyage.deck.crew[0].health = 59.0
	voyage.deck.engine_health = 0.7
	voyage.body.shield.charge = 29.0
	voyage.computer.configure("objects", 1)
	_check(voyage.save_galaxy() == OK, "An off-station manual save succeeds")
	var saves := Galaxy.slots(world.party)
	_check(saves.size() == 2, "Manual saves coexist with the starting autosave")
	if not saves.is_empty():
		game._show_galaxy_load()
		var saved := saves[0]
		game._load_galaxy(saved)
		var loaded := (current_scene as Run).voyage
		_check(loaded.current_system == destination and loaded.galaxy.systems == world.systems
			and loaded.galaxy.visited == world.visited and loaded.galaxy.surveys == world.surveys, "Loading preserves the world and discovery history")
		_check(loaded.ship_position.is_equal_approx(position) and loaded.velocity.is_equal_approx(Vector2(8, 24))
			and loaded.fuel == before - charge_cost, "Loading preserves flight state")
		_check(is_equal_approx(loaded.deck.hull.integrity, 71.0) and is_equal_approx(loaded.deck.hull.rooms[0].oxygen, 0.41)
			and is_equal_approx(loaded.deck.crew[0].health, 59.0) and is_equal_approx(loaded.body.shield.charge, 29.0)
			and loaded.computer.enabled("objects"), "Loading preserves damage, crew, shield and computer settings")
		_check(loaded.galaxy.contract_history == world.contract_history
			and loaded.galaxy.contract_offer(0, Galaxy.Contract.SURVEY).is_empty(),
			"Completed contracts remain in history and do not respawn when loading the galaxy")
		_check(loaded.galaxy.economy.cargo[0] == 1 and loaded.galaxy.economy.shares.get(0) == 1,
			"Loading preserves goods and shares")
		_check(loaded.galaxy.refits[refit] == 1 and loaded.deck.crew.size() == headcount + 1,
			"The hired crew and station upgrades persist")
		_check(loaded.galaxy.economy.tracked == PackedInt32Array([0, 1])
			and loaded.galaxy.economy.companies[0].history.size() > 1,
			"The watchlist and accumulated quotation history survive loading")
		_test_expeditions(loaded)
		_test_relic_shot(loaded)
		_test_station_combat(loaded)
		_test_fleet(current_scene as Run)
		_test_traffic(current_scene as Run)
	_cleanup(world)


func _test_expeditions(voyage: Voyage) -> void:
	var world := voyage.galaxy
	var story := world.expeditions
	_check(story.sites.size() == 6 and story.index_of("device") == -1 and story.labs.size() >= 2,
		"The retired expedition is absent and the scientists remain available")
	var choices := [1, 0, 1]
	for site in choices.size():
		voyage.current_system = story.sites[site]
		voyage._spawn_ship()
		story.discover(voyage.current_system)
		voyage.ship_position = voyage.expedition_position()
		_check(voyage.expedition_contact() == site, "The expedition can be inspected on approach")
		voyage.resolve_expedition(site, choices[site])
	_check(story.results.size() == choices.size() and not story.restored, "Other expeditions can be completed independently")
	var observatory := story.index_of("observatory")
	voyage.current_system = story.sites[observatory]
	voyage._spawn_ship()
	voyage.ship_position = voyage.expedition_position()
	voyage.computer.configure("survey", 1)
	voyage.resolve_expedition(observatory, 0)
	_check(story.research.has("full_stellar_catalog"), "Data-defined research records a discovery in the journal")
	var restored := Galaxy.Expeditions.new()
	restored.restore(story.checkpoint(), world.systems, world.seed_text)
	_check(restored.sites == story.sites and restored.results == story.results and restored.research == story.research,
		"Expedition placement, choices and discoveries round trip by stable ID")
	_check(world.economy.news.any(func(line: String) -> bool: return line.contains("Расследование")),
		"The consequences of publishing the archive are recorded")

	var old_locations := PackedInt32Array()
	var removed_system := world.derelict.system
	for id in Galaxy.Expeditions.LEGACY_ORDER:
		old_locations.append(removed_system if id == "device" else story.sites[story.index_of(id)])
	var old_save := {"sites": old_locations, "results": {3: 0, 4: 1}, "discovered": PackedInt32Array([3, 4]),
		"labs": story.labs, "restored": true}
	restored.restore(old_save, world.systems, world.seed_text)
	var reserve := restored.index_of("reserve")
	_check(removed_system not in restored.sites and restored.results == {reserve: 1}
		and restored.discovered == PackedInt32Array([reserve]) and restored.restored,
		"Numeric legacy saves discard the device and preserve the neighboring expedition and unlocked weapons")

	var old_checkpoint := story.checkpoint().duplicate(true)
	old_checkpoint.placement.device = removed_system
	old_checkpoint.progress.device = 0
	old_checkpoint.known.append("device")
	story.restore(old_checkpoint, world.systems, world.seed_text)
	_check(removed_system not in story.sites and not story.checkpoint().progress.has("device") and not story.restored,
		"An unfinished device quest disappears from named checkpoints without granting its reward")


func _test_relic_shot(voyage: Voyage) -> void:
	var world := voyage.galaxy
	var legacy := world.expeditions.checkpoint()
	legacy["restored"] = true
	world.expeditions.restore(legacy, world.systems, world.seed_text)
	voyage.current_system = 0
	voyage._spawn_ship()
	voyage.heading = voyage.ship_position.angle_to_point(voyage.station_position())
	world.fitted_relic = Voyage.Relics.Relic.CORVUS
	voyage.deck.power.energy = 100.0
	voyage.weapon_cooldown = 0.0
	_check(voyage.fire() and voyage.station_defense.burned and is_equal_approx(voyage.deck.power.energy, 6.0),
		"Firing the equipped Corvus burns a station and draws ninety-four energy")
	world.fitted_relic = -1
	voyage._spawn_ship()


func _test_fleet(game: Run) -> void:
	var voyage := game.voyage
	var world := voyage.galaxy
	voyage._clear_enemies()
	voyage.current_system = 0
	voyage._spawn_ship()
	voyage._moor_at_checkpoint()
	world.credits = 300
	voyage.hire_fleet(0)
	_check(voyage.allies.size() == 2 and world.credits == 60, "Hiring deploys the two escort ships")
	var target := voyage._spawn_enemy(voyage.ship_position + Vector2(500, 35), Voyage.Opponent.FIGHTER)
	voyage.enemies.append(target)
	voyage._advance_allies(TICK)
	_check(voyage.allies.all(func(ship: Voyage.EnemyShip) -> bool: return ship.combat_target == target.body),
		"The hired escort focuses on a nearby hostile in flight")


func _test_traffic(game: Run) -> void:
	paused = false
	var voyage := game.voyage
	voyage._clear_enemies()
	voyage.current_system = 0
	voyage.galaxy.economy.open_starting_route(voyage.galaxy.systems, voyage.galaxy.itinerary, voyage.galaxy.day)
	voyage._spawn_ship()
	voyage._enter_traffic()
	_check(is_instance_valid(voyage.merchant), "The starting hub has an independent merchant")
	if not is_instance_valid(voyage.merchant):
		return
	var world := voyage.galaxy
	var stations := world.systems.filter(func(star: Dictionary) -> bool: return not star.station.is_empty())
	_check(stations.size() < world.systems.size() / 2, "Most systems in the generated galaxy have no base")
	var shipment: Dictionary = voyage.merchant_state.shipment
	_check(not shipment.is_empty() and shipment.route[0] == 0 and shipment.route[-1] == shipment.target,
		"The starting merchant is assigned to a real interstellar supply route")
	for index in range(1, shipment.route.size()):
		_check(world.cost(shipment.route[index - 1], shipment.route[index]) > 0, "Convoys use valid jump legs")
	voyage.ship_position = voyage.merchant.position + Vector2(-10, 0)
	voyage.velocity = Vector2(35, 0)
	var before_collision := voyage.ship_position
	_check(voyage._resolve_merchant_collisions() and voyage.ship_position != before_collision,
		"The player cannot pass through a merchant hull")
	var integrity := voyage.merchant.deck.hull.integrity
	voyage.ship_position = voyage.merchant.position + Vector2(-230, 0)
	voyage.heading = 0.0
	voyage.velocity = Vector2.ZERO
	_check(voyage._launch_shot(Voyage.TEST_WEAPONS[0], voyage.body, voyage.body.model.muzzle, 0.0, false),
		"A normal shot can reach an unallied freighter")
	for step in 55:
		voyage._advance_weapons(TICK)
	_check(voyage.merchant.deck.hull.integrity < integrity, "Neutral merchant hulls physically stop ordinary gunfire")
	voyage.ship_position = voyage.merchant.position
	voyage.velocity = voyage.merchant.velocity
	var credits := world.credits
	var price := voyage.merchant_price()
	var stock: int = voyage.merchant_state.stock
	game._interact()
	_check(game._merchant_panel.visible, "The contact action opens the merchant window")
	game._merchant_buy.pressed.emit()
	_check(world.credits == credits - price and voyage.merchant_state.stock == stock - 1,
		"Buying from the physical merchant updates their stock and the player's balance")
	game._back_one_level()
	_check(not game._merchant_panel.visible, "Esc closes the merchant window")
	_check(world.traffic.visits[voyage.merchant_state.key].stock == stock - 1,
		"The new merchant inventory is recorded for saving")
	voyage.merchant_state.ambush = true
	voyage.merchant_state.approach_time = 4.0
	voyage._advance_traffic(TICK)
	_check(voyage.enemies.is_empty() and voyage.merchant_state.ambush,
		"Pirates hold off while the convoy is within a base security radius")
	voyage.merchant.position = voyage.station_position() + Vector2(1520, -450)
	voyage.ship_position = voyage.merchant.position
	voyage._advance_traffic(TICK)
	_check(voyage.enemies.size() == 2 and voyage.enemies[0].pirate,
		"The traveling merchant can be attacked by a pirate pair")
	voyage._clear_enemies()
	var reward := world.credits + 90
	voyage._advance_traffic(TICK)
	voyage._advance_traffic(TICK)
	_check(world.credits == reward and voyage.merchant_state.paid, "Convoy rescue pays exactly once")
	var manifest_index := world.economy.shipment_index(shipment)
	_check(manifest_index >= 0 and world.economy.shipments[manifest_index].quantity == stock - 1,
		"Onboard trade updates the amount en route to the destination")
	for index in range(1, shipment.route.size()):
		world.advance_day(shipment.route[index])
		var in_transit := world.traffic.forecast(world.systems[shipment.route[index]], shipment.route[index], world.day,
			world.seed_text, world.economy.shipments)
		_check(in_transit.get("shipment", {}).get("id", "") == shipment.id,
			"The same convoy appears along its scheduled interstellar route")
	voyage.current_system = shipment.target
	voyage._spawn_ship()
	voyage._enter_traffic()
	var supply: int = world.economy.inventories[shipment.target][shipment.good]
	voyage.merchant.position = voyage.merchant_goal
	voyage.ship_position = voyage.merchant_goal + Vector2(-620, 0)
	voyage._advance_traffic(TICK)
	_check(world.economy.shipment_index(shipment) < 0 and world.economy.inventories[shipment.target][shipment.good] == supply + stock - 1,
		"Docking at the actual destination credits the station once with the carried inventory")
	paused = false


func _test_station_combat(voyage: Voyage) -> void:
	var world := voyage.galaxy
	var danger := -1
	for sector in world.systems.size():
		if world.systems[sector].get("tier", 0) == Voyage.Defense.Class.FORTRESS:
			danger = sector
			break
	_check(danger >= 0, "A fortress is present")
	if danger < 0:
		return
	voyage.current_system = danger
	voyage._spawn_ship()
	var defense := voyage.station_defense
	voyage._enter_station_guards()
	_check(voyage.station_guards.size() == world.politics.garrison(world, danger)
		and voyage.station_guards.size() >= 4, "Station fleets deploy real ships in the scene")
	var guard := voyage.station_guards[0]
	var before_guard := guard.position
	for step in 30:
		voyage._advance_station_guards(TICK)
	_check(guard.position.distance_to(before_guard) > 0.1 and voyage.enemies.is_empty(),
		"Station fleets patrol as neutral ships before activation")
	var owner: int = world.systems[danger].owner
	var escape := -1
	for sector in world.systems.size():
		if world.cost(danger, sector) > 0:
			escape = sector
			break
	voyage.deck.engine_health = 1.0
	voyage.fuel = Galaxy.FUEL_CAPACITY
	var relic_test := Voyage.Defense.new(voyage.station_body, Voyage.Defense.Class.FORTRESS, {}, false)
	relic_test.burn_electronics()
	relic_test.recover(20)
	_check(not relic_test.body.shield.active() and relic_test.hangar == 0.0, "Corvus causes permanent electronic loss")
	for index in 5:
		relic_test.neural_strike()
	_check(relic_test.surrendered, "Sustained neural fire makes a fortress surrender")
	relic_test.rift_strike(Voyage.Relics.RIFT_DAMAGE)
	_check(relic_test.integrity == 6100.0 - Voyage.Relics.RIFT_DAMAGE and not relic_test.disabled(),
		"Rift damages a fortress core directly")
	voyage.station_body.shield = Voyage.Physics.Shield.new()
	voyage.station_body.shield.capacity = Voyage.Defense.SHIELD_POINTS[defense.tier]
	voyage.station_body.shield.reset()
	_check(defense.integrity == Voyage.Defense.CORE_POINTS[Voyage.Defense.Class.FORTRESS],
		"Fortresses start at their full integrity")
	voyage.heading = voyage.ship_position.angle_to_point(voyage.station_position())
	var shot := voyage._launch_shot(Voyage.TEST_WEAPONS[0], voyage.body, voyage.body.model.muzzle, voyage.heading, false)
	for step in 90:
		voyage._advance_weapons(TICK)
	_check(shot and defense.body.shield.charge < defense.body.shield.capacity and not defense.aggressed,
		"The first hit reaches a real station shield and gives the player a warning")
	voyage._advance_station_defense(TICK)
	_check(voyage.notice.contains("прекратите огонь"), "A warning precedes retaliation")
	world.change_standing(owner, -85)
	voyage._advance_station_defense(4.0)
	_check(defense.alerted and not voyage.drones.is_empty() and not voyage.projectiles.is_empty(),
		"A hostile fortress deploys drones and fires its own projectiles")
	voyage._advance_station_guards(TICK)
	_check(guard in voyage.enemies and voyage.station_guards.is_empty(),
		"An alerted hostile fortress sends its garrison into the existing battle simulation")
	_check(voyage.jump_blocker(escape).contains("подавляет") and voyage.save_galaxy() == ERR_BUSY,
		"An active fortress suppresses jumps and blocks saving")
	voyage.ship_position = voyage.station_position() + Vector2(1400, 0)
	voyage._advance_station_defense(TICK)
	_check(not voyage.jump_blocker(escape).contains("подавляет"), "Leaving turret range lifts jump suppression")
	voyage.ship_position = voyage.station_position() + Vector2(235, 0)
	defense.strike(10000.0, 0.0, 0.0, Vector2.from_angle(-PI * 0.25))
	voyage._advance_station_defense(TICK)
	_check(defense.disabled() and voyage.station_loot_available(), "A destroyed station can be salvaged")
	var balance := world.credits
	voyage.interact()
	_check(world.credits == balance + Voyage.Defense.LOOT_AMOUNT[defense.tier] and not voyage.station_loot_available(),
		"Salvage can be collected once")
	voyage._store_station_defense()
	voyage._spawn_ship()
	_check(voyage.station_defense.disabled() and voyage.station_defense.loot == 0,
		"The station wreck and depleted salvage survive reentry")


func _cleanup(world: Galaxy) -> void:
	var directory := ProjectSettings.globalize_path(Galaxy.SAVE_DIR.path_join(world.party))
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)


func _tick(voyage: Voyage, count: int) -> void:
	for step in count:
		voyage._physics_process(TICK)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
