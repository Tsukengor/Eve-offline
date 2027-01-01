extends SceneTree

const Hull = preload("res://deck/hull.gd")
const Deck = preload("res://deck/deck_simulation.gd")
const Voyage = preload("res://flight/voyage_state.gd")
const Run = preload("res://flight/run.gd")
const GAME := preload("res://flight/run.tscn")
const TICK := 1.0 / 60.0

var _failures := 0
var _game: Run


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_game = GAME.instantiate()
	root.add_child(_game)
	_game.voyage.deck.auto_crew = false
	_check(_game.voyage.deck.load_layout("res://tests/rescue_corridor_fixture.json").is_empty(), "Load the damage fixture")
	_check_pressure_links()
	_check_damage_and_repairs()
	_check_operators()
	_check_reactor_power()
	_check_enemy()
	_check_drill_pursuit()
	_check_fighter_and_test_controls()
	_game._toggle_arena()
	_check_laser()
	_check_missile()
	_check_emp()
	_check_emp_missile_guidance()
	_check_arena_fleet_and_relics()
	_check_missile_fighter_tactics()
	_check_railgun()
	_check_weapon_variants()
	_check_aim_and_inner_shield()
	_check_fields_and_swarm()
	_check_ship_effects()
	_check_boarding_and_hacking()
	_check_arena_crew_removal()
	_check_fleet_arena()
	_check_fleet_environments()
	_check_evolution()
	_game._toggle_arena()
	_check(_game.voyage.weapon.kind == 0, "The rescue scenario retains its kinetic weapon")
	if _failures == 0:
		print("Combat regression checks passed.")
	quit(_failures)


func _check_fleet_arena() -> void:
	var game := GAME.instantiate() as Run
	game.session = Run.Session.FLEET_ARENA
	root.add_child(game)
	var voyage := game.voyage
	for index in Voyage.TEST_WEAPONS.size():
		var at := voyage.ship_position + Vector2(-270.0, -180.0 + index * 90.0)
		_check(voyage.place_fleet_ship(at, 0, index), "Every conventional weapon has a placeable ship")
		_check(voyage.enemies.back().weapon == Voyage.TEST_WEAPONS[index], "Placement fits the selected weapon")
		if index >= Voyage.Catalog.BASE.size():
			_check(not Voyage.TEST_WEAPONS[index].description.is_empty() and Voyage.TEST_WEAPONS[index].effect != Voyage.WeaponProfile.Effect.STANDARD,
				"Each new profile has a distinct described mechanic")
	voyage.clear_test_enemies()
	for index in Voyage.Catalog.BASE.size():
		voyage.place_fleet_ship(voyage.ship_position + Vector2(-270.0, -180.0 + index * 90.0), 0, index)
	_check(not voyage.place_fleet_ship(voyage.enemies[0].position, 1, 0), "Placement rejects a collision with an existing hull")
	var field: Node2D = game.space.flight_field
	var ship_position := voyage.enemies[0].position
	var original_screen: Vector2 = field.world_to_screen(ship_position)
	game._pan_fleet_camera(Vector2(160, -80))
	var shifted_screen: Vector2 = field.world_to_screen(ship_position)
	_check(shifted_screen.is_equal_approx(original_screen + Vector2(160, -80))
		and field.screen_to_world(shifted_screen).is_equal_approx(ship_position),
		"Fleet camera dragging shifts ships and keeps placement aligned to the cursor")
	voyage.toggle_fleet_battle()
	_check(not voyage.fleet_running, "The battle requires two sides")
	_check(voyage.place_fleet_ship(voyage.ship_position + Vector2(40, -95), 1, 2)
		and voyage.place_fleet_ship(voyage.ship_position + Vector2(70, 120), 2, 4), "Three sides can be placed in one scene")
	_check(voyage._weapon_targets().size() == 7, "The fleet scene has no player combat target")
	voyage.toggle_fleet_battle()
	var fired := false
	for frame in 420:
		voyage._physics_process(TICK)
		fired = fired or not voyage.projectiles.is_empty()
	_check(fired, "Fleet orders bring ships into combat and fire conventional weapons")
	voyage.clear_test_enemies()
	var origin := voyage.ship_position
	var specialty := Voyage.TEST_WEAPONS.size()
	for index in Voyage.FLEET_SPECIAL_SHIPS.size():
		var at := origin + Vector2(-210, -160 + index * 90)
		_check(voyage.place_fleet_ship(at, 0, specialty + index), "Every specialist hull can be placed")
	_check(voyage.enemies[0].fleet_role == Voyage.EnemyShip.FleetRole.DRILL
		and voyage.enemies[1] is Voyage.SwarmShip and voyage.enemies[2] is Voyage.Interceptor,
		"The fleet uses native drill, swarm and interceptor behaviours")
	_check(voyage.enemies.back().body.model == Voyage.MERCHANT_MODEL, "The transport uses its own collider")
	_check(voyage.enemies[5].weapon == Voyage.MISSILE_WEAPON, "The missile pirate uses guided weapons")
	voyage.place_fleet_ship(origin + Vector2(90, -70), 1, 0)
	voyage.place_fleet_ship(origin + Vector2(110, 125), 2, 4)
	voyage.toggle_fleet_battle()
	var launched := false
	var boarded := false
	var charged := false
	for frame in 720:
		voyage._physics_process(TICK)
		launched = launched or voyage.drones.any(func(drone: Voyage.Drone) -> bool: return drone.body.fleet_side == 0)
		for ship in voyage.enemies:
			boarded = boarded or (ship.body.fleet_side != 0 and not ship.deck.boarders.is_empty())
			charged = charged or (ship.fleet_role == Voyage.EnemyShip.FleetRole.DRILL and ship.combat_target != null)
	_check(launched and boarded and charged, "The coordinated fleet charges, deploys drones and boards enemy hulls")
	_check(Voyage.FleetTactics.TITLES.size() == 11, "The tactical computer evaluates eleven distinct plans")
	var tactics = Voyage.FleetTactics
	var titles := {}
	var positions := {}
	for pattern in tactics.Maneuvers.TITLES.size():
		for plan in tactics.TITLES.size():
			titles[tactics.title(plan, pattern)] = true
		var point: Vector2 = tactics.Maneuvers.position(pattern, Vector2.ZERO, Vector2.RIGHT, 1, 4,
			340.0, 0.8, false, true, 0)
		positions[point] = true
	_check(titles.size() == tactics.STRATAGEM_COUNT and positions.size() == tactics.Maneuvers.TITLES.size(),
		"The 99 combinations have distinct names and each maneuver changes fleet movement")
	game.queue_free()


func _check_evolution() -> void:
	var tactics = Voyage.FleetTactics
	var genome: Array = Voyage.FleetComputer.TRAINED.data.weights
	_check(genome.size() == tactics.GENE_NAMES.size(), "The installed fleet genome has all the required genes")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7139
	var fleet := {"health": 1.0, "ranged": 0.5, "pressure": 1, "emp": 1, "guns": 2,
		"drills": 0, "boarders": 0, "carriers": 0, "wounded": 0, "size": 2}
	var rival := {"health": 1.0, "ranged": 0.0, "blocked": 0.0, "distance": 240.0, "shield": 1.0}
	var contacts: Array[Dictionary] = [rival]
	var evolved: Dictionary = tactics.evolve(fleet, contacts, -1, rng)
	var default := {"plan": tactics.Plan.EMP_BREACH, "spread": 1.0, "depth": 1.0}
	_check(evolved.plan == tactics.Plan.EMP_BREACH and evolved.score > tactics._fitness(default, fleet, rival, -1),
		"Evolution selects a supported EMP breach and improves its formation score")
	fleet.emp = 0
	_check(tactics.evolve(fleet, contacts, -1, rng).plan != tactics.Plan.EMP_BREACH,
		"The fleet abandons EMP breach when the required weapon is lost")


func _check_fleet_environments() -> void:
	var game := GAME.instantiate() as Run
	game.session = Run.Session.FLEET_ARENA
	root.add_child(game)
	var voyage := game.voyage
	game._fleet_policy.item_selected.emit(1)
	_check(voyage.fleet_computer.uses_trained_genes(0) and not voyage.fleet_computer.uses_trained_genes(1),
		"The fleet policy selector applies the evolved genome only to the selected side")
	game._fleet_environment.item_selected.emit(Voyage.Galaxy.Hazard.ASTEROIDS)
	_check(not voyage.asteroids.is_empty(), "The fleet terrain selector generates the existing asteroid field")
	var rock := voyage.asteroids.front() as Voyage.Belt.Rock
	_check(voyage.place_fleet_ship(rock.position, 0, 0), "Placement is available on the selected battlefield")
	var fighter := voyage.enemies.front() as Voyage.EnemyShip
	voyage._advance_fleet_environment(0.0)
	_check(fighter.deck.hull.integrity < Hull.HULL_MAX and rock not in voyage.asteroids,
		"An asteroid collision damages a fleet ship and removes the rock")
	voyage.set_fleet_environment(Voyage.Galaxy.Hazard.GRAVITY)
	fighter.position = voyage.gravity_center() + Vector2(220, 0)
	fighter.velocity = Vector2.ZERO
	voyage._advance_fleet_environment(0.25)
	_check(fighter.velocity.x < 0.0, "Arena gravity pulls fleet ships toward the anomaly")
	voyage.set_fleet_environment(Voyage.Galaxy.Hazard.ION)
	fighter.position = voyage.environment_origin() + Vector2(350, 0)
	var energy := fighter.deck.power.energy
	voyage._advance_fleet_environment(0.25)
	_check(fighter.deck.power.energy < energy, "The storm drains energy beyond the quiet zone")
	voyage.set_fleet_environment(Voyage.FLEET_ION_CLOUDS)
	fighter.position = voyage.environment_origin() + Vector2(-330, 137)
	energy = fighter.deck.power.energy
	voyage._advance_fleet_environment(0.25)
	_check(fighter.deck.power.energy < energy, "Local clouds drain energy inside their visible radius")
	voyage.set_fleet_environment(Voyage.Galaxy.Hazard.ACTIVE)
	var integrity := fighter.deck.hull.integrity
	voyage._advance_fleet_environment(1.0)
	_check(fighter.deck.hull.integrity < integrity, "The active star damages ships with radiation")
	game.queue_free()


func _check_arena_crew_removal() -> void:
	_game._reset()
	_game._navigate(Run.Mode.DECK)
	var deck := _game.voyage.deck
	var engineer := deck.crew[1]
	var destination := engineer.cell + Vector2i.LEFT
	deck.assign_order(1, destination, true)
	deck._physics_process(TICK)
	_check(engineer.landing == destination and deck._reserved(destination), "The removal fixture starts with a moving crew member")
	_game.deck._select(1)
	_game._remove_test_crew.pressed.emit()
	_check(engineer not in deck.crew and not deck._reserved(destination), "Removing a moving crew member frees their path")
	_game.deck._select(0)
	_game._remove_test_crew.pressed.emit()
	_check(not deck.helm_is_manned(), "Removing the pilot clears the helm")
	for _index in deck.crew.size():
		_game.deck._select(deck.crew.size() - 1)
		_game._remove_test_crew.pressed.emit()
	_game.voyage._advance_battle(TICK)
	_check(deck.crew.is_empty() and _game.deck.selected_member() == null and _game._remove_test_crew.disabled
		and _game.voyage.battle_result.is_empty(), "An empty test ship remains available for further trials")
	_game._hire_test_crew.pressed.emit()
	_check(deck.crew.size() == 1 and _game.deck.selected_member() == deck.crew.front(), "A new recruit can join the empty ship")
	_game._reset()


func _check_boarding_and_hacking() -> void:
	_game._reset()
	var voyage := _game.voyage
	_check(voyage.deck.load_layout(Deck.RESCUE_LAYOUT).is_empty(), "Boarding uses the compact rescue deck")
	var deck := voyage.deck
	deck.auto_crew = false
	voyage.set_test_damage(true, true)
	var interceptor := voyage.add_test_enemy(Voyage.Opponent.INTERCEPTOR) as Voyage.Interceptor
	_check(interceptor != null and interceptor.weapon == null and interceptor.deck.weapons_tile == Deck.INVALID_CELL
		and interceptor.deck.teleport_tile != Deck.INVALID_CELL and interceptor.team.size() == 4,
		"The interceptor carries four fighters and a hacker instead of guns")
	if interceptor == null or interceptor.deck.teleport_tile == Deck.INVALID_CELL:
		return
	interceptor.position = voyage.ship_position + Vector2(200, 0)
	interceptor.advance_boarding(2.0, deck, voyage.ship_position)
	_check(deck.boarders.size() == 4 and interceptor.deck.crew.size() == 2
		and interceptor.teleport_timer == 15.0 and voyage.computer.offline()
		and not voyage.computer.enabled("scanner"),
		"The first teleport transfers the whole squad and the supporting hacker interrupts the computer")
	if deck.boarders.size() != 4:
		return
	var stranded := deck.boarders[0]
	stranded.cell = Vector2i(6, 7)
	stranded.position = Vector2(stranded.cell)
	stranded.health = 30.0
	interceptor.advance_boarding(1.0, deck, voyage.ship_position)
	_check(deck.boarders.size() == 4 and stranded.retreating, "Wounded boarders retreat but the teleporter is still cooling down")
	interceptor.advance_boarding(14.0, deck, voyage.ship_position)
	_check(deck.boarders.size() == 1 and stranded in deck.boarders and interceptor.deck.crew.size() == 5,
		"Extraction returns only the living fighters already in the airlock")
	deck._advance_security(20.1)
	_check(not voyage.computer.offline(), "Computer modules return after twenty simulation seconds")

	deck.clear_boarders()
	_check(deck.hire_member("Тестовый хакер", Deck.HACKER) and deck.establish_firewall(), "A recruited hacker can defend the entire ship")
	var door := Deck.edge_between(Vector2i(2, 2), Vector2i(2, 3))
	_check(not deck.receive_hack("computer", null) and not deck.receive_hack("door", door)
		and not deck.receive_hack("room", deck.reactor_tile), "The firewall blocks every remote intrusion type")
	deck._advance_security(24.0)
	_check(deck.receive_hack("room", deck.reactor_tile) and deck.energy_recovery_rate() < 3.0,
		"A reactor hack temporarily suppresses recharge")
	deck._advance_security(21.0)

	deck.reset(true)
	_check(deck.receive_hack("door", door), "A hack takes control of a structural door")
	deck.doors[door].wants_open = true
	deck.doors[door].openness = 1.0
	deck.toggle_door(door)
	_check(deck.doors[door].lock_time == 20.0 and not deck._door_allows_step(Vector2i(2, 2), Vector2i(2, 3))
		and deck._door_allows_step(Vector2i(2, 2), Vector2i(2, 3), 1),
		"The lock ignores manual control and grants access to the hacking faction")
	deck.assign_order(0, Vector2i(2, 3), true)
	_check(not deck._crosses_edge(deck.crew[0].cell, deck.crew[0].route, door),
		"Navigation routes through the neighboring room when detouring is faster")
	_check(deck.force_door(0, door), "A crew member can receive an explicit door-forcing order")
	for tick in range(340):
		deck._physics_process(TICK)
	_check(deck.doors[door].lock_time == 0.0 and deck.doors[door].wants_open, "A crew member breaks a locked door in five seconds of work")
	var cargo_door := Deck.edge_between(Vector2i(8, 5), Vector2i(8, 6))
	_check(deck.receive_hack("door", cargo_door), "The hanger door can be locked independently")
	deck.assign_order(2, Vector2i(8, 7), true)
	for tick in range(470):
		deck._physics_process(TICK)
	_check(deck.crew[2].cell == Vector2i(8, 7) and deck.doors[cargo_door].lock_time == 0.0,
		"Crew force a hacked door automatically when no faster route exists")

	deck.reset(true)
	var gunner := deck.crew[3]
	gunner.cell = Vector2i(6, 7)
	gunner.position = Vector2(gunner.cell)
	var target := deck.make_member("Абордажник", Deck.FIGHTER, Vector2i(9, 7))
	deck.teleport_in(target, target.cell, true)
	deck.attack_order(3, target)
	deck._advance_combat(TICK)
	_check(is_equal_approx(target.health, 141.0) and gunner.attack_sprite == 6, "The gunner fires a pistol from several cells away")
	target.cell = Vector2i(7, 7)
	target.position = Vector2(target.cell)
	gunner.attack_cooldown = 0.0
	deck._advance_combat(TICK)
	_check(is_equal_approx(target.health, 137.25) and gunner.attack_sprite == 3, "The pistol is much weaker at arm's length")
	_game._reset()
	_check_occupied_airlock(voyage)
	_check_boarders_continue_after_kill(voyage)


func _check_occupied_airlock(voyage: Voyage) -> void:
	var deck := voyage.deck
	var cells := deck.free_cells_in_room(deck.airlock_tile, 1)
	for index in deck.crew.size():
		var member := deck.crew[index]
		member.cell = cells[index]
		member.position = Vector2(member.cell)
		member.order = Deck.Order.POST
		member.target = deck.airlock_tile
	var interceptor := voyage.add_test_enemy(Voyage.Opponent.INTERCEPTOR) as Voyage.Interceptor
	interceptor.position = voyage.ship_position + Vector2(180, 0)
	interceptor.advance_boarding(2.1, deck, voyage.ship_position)
	_check(deck.boarders.size() == 4, "The complete boarding squad can arrive in an occupied airlock")
	if deck.boarders.size() != 4:
		return
	var shared := deck.boarders.filter(func(member: Deck.CrewMember) -> bool: return deck.opponent_in_cell(member, member.cell) != null)
	_check(shared.size() >= 3, "Deployment can put opposite factions on the same tile")
	var attacker: Deck.CrewMember = shared.front()
	var defender := deck.opponent_in_cell(attacker, attacker.cell)
	deck._advance_combat(TICK)
	_check(defender.health < defender.max_health and attacker.health < attacker.max_health and attacker.attack_sprite == 4,
		"Both sides fight in a shared tile and the boarder draws their knife")
	_game._reset()



func _check_boarders_continue_after_kill(voyage: Voyage) -> void:
	var deck := voyage.deck
	deck.auto_crew = false
	var defender := deck.crew[2]
	defender.health = 5.0
	var fighter := deck.make_member("Штурмовой боец", Deck.FIGHTER, defender.cell)
	_check(fighter.max_health == 150.0 and fighter.health == fighter.max_health
		and deck.crew[0].max_health == 100.0, "Fighters deploy with half again as much health")
	deck.teleport_in(fighter, defender.cell, true)
	deck.boarder_move(fighter, deck.weapons_tile, true)
	deck._advance_combat(TICK)
	_check(defender.health == 0.0 and fighter.order == Deck.Order.SABOTAGE and fighter.target == deck.weapons_tile,
		"Winning a shared-cell fight preserves the squad's sabotage order")
	var start := fighter.cell
	for _tick in range(660):
		deck._physics_process(TICK)
	_check(fighter.cell != start and (deck.hull.condition(deck.weapons_tile) < 1.0 or deck.crew[3].health < 100.0),
		"The boarder leaves the casualty behind and keeps attacking the objective or its defenders")

	_game._reset()
	deck.auto_crew = false
	_check(deck.hire_member("Защитник", Deck.FIGHTER), "Fighters can join the player's crew")
	var recruit := deck.crew.back() as Deck.CrewMember
	recruit.health = 128.0
	var saved := deck.crew_checkpoint()
	deck.restore_roster(saved)
	recruit = deck.crew.back()
	_check(is_equal_approx(recruit.health, 128.0), "A new checkpoint preserves health above a civilian's capacity")
	saved.back().erase("max_health")
	saved.back().health = 80.0
	deck.restore_roster(saved)
	recruit = deck.crew.back()
	_check(is_equal_approx(recruit.health, 120.0), "An old checkpoint keeps the fighter's relative health")
	deck.service_at_station()
	_check(recruit.health == 150.0, "Station repairs refill the fighter's entire health bar")
	_game._reset()


func _check_ship_effects() -> void:
	_game._reset()
	var voyage := _game.voyage
	var fighter := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	var drill := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	fighter.deck.apply_hit(10.0, 0.0, 0.0, Vector2.LEFT)
	_check(fighter.hit_remaining > 0.0 and fighter.hit_side == Vector2.LEFT,
		"A successful hit starts the flash on the impact side")
	fighter.deck.apply_hit(Hull.HULL_MAX, 0.0)
	for member in drill.deck.crew:
		member.health = 0.0
	drill.velocity = Vector2(8, 0)
	voyage._advance_battle(TICK)
	_check(voyage.enemies.is_empty() and voyage.wrecks.size() == 2, "Both defeat causes leave persistent hulls")
	if voyage.wrecks.size() == 2:
		var derelict := voyage.wrecks[0]
		var wreck := voyage.wrecks[1]
		_check(not derelict.broken_hull and wreck.broken_hull and derelict.texture == drill.sprite
			and wreck.texture == fighter.hull_wreck, "Crew loss preserves the original paint while hull failure uses the wreck sprite")
		var position := derelict.position
		voyage._advance_wrecks(2.0)
		_check(derelict.position == position + Vector2(16, 0) and derelict.age == 2.0,
			"The derelict drifts after the animation ends")
	voyage.clear_test_enemies()
	_check(voyage.wrecks.is_empty(), "Clearing the test field removes old wrecks")


func _check_pressure_links() -> void:
	var hull := Hull.new()
	hull.configure(["BBEE"], [Vector4i(1, 0, 2, 0)])
	hull.rooms[hull.room_at[Vector2i.ZERO]].oxygen = 0.1
	hull.advance_air(0.5, [], 0.0)
	_check(is_equal_approx(hull.oxygen_at(Vector2i.ZERO), 0.1)
		and is_equal_approx(hull.oxygen_at(Vector2i(3, 0)), 1.0), "Closed doors block air exchange")
	hull.advance_air(0.5, [Vector4i(1, 0, 2, 0)], 0.0)
	var left := hull.oxygen_at(Vector2i.ZERO)
	var right := hull.oxygen_at(Vector2i(3, 0))
	_check(left > 0.1 and right < 1.0 and is_equal_approx(left + right, 1.1),
		"Open doors share air while conserving the total")


func _check_damage_and_repairs() -> void:
	var deck := _game.voyage.deck
	deck.reset(true)
	deck._rng.seed = 12
	var engineer := deck.crew[1]
	engineer.cell = Vector2i(11, 3)
	engineer.position = Vector2(engineer.cell)
	deck.apply_hit(20.0, 1.0, 9.0, Vector2.ZERO, Deck.ENGINE)
	deck.apply_hit(20.0, 1.0, 9.0, Vector2.ZERO, Deck.ENGINE)
	_check(deck.alerts.has(deck.hull.room_at[Deck.ENGINE]), "Hits raise the affected room alert")
	_check(engineer.health == 82.0 and deck.crew[0].health == 100.0,
		"Projectile crew damage affects the crew in the struck room")
	_check(deck.hull.breaches.size() == 2 and not deck.hull.breaches.has(engineer.cell),
		"Multiple breaches choose distinct unoccupied tiles")
	for tile in deck.hull.breaches:
		_check(tile not in Deck.MODULE_CELLS and deck.hull.room_at[tile] == deck.hull.room_at[Deck.ENGINE],
			"Breaches stay inside the struck room, away from module cells")
	var room := deck.hull.rooms[deck.hull.room_at[Deck.ENGINE]]
	for i in range(110):
		deck._physics_process(TICK)
	_check(room.oxygen < 0.95 and is_equal_approx(deck.hull.condition(Deck.ENGINE), 0.6),
		"Breaches lower oxygen and hits lower room integrity")
	var first: Vector2i = deck.hull.breaches.keys()[0]
	deck.assign_order(1, first)
	for i in range(370):
		deck._physics_process(TICK)
		if not deck.hull.breaches.has(first):
			break
	_check(not deck.hull.breaches.has(first) and deck.hull.breaches.size() == 1,
		"An engineer approaching a breach can seal it")
	var second: Vector2i = deck.hull.breaches.keys()[0]
	deck.assign_order(1, second)
	for i in range(370):
		deck._physics_process(TICK)
		if not deck.hull.breaches.has(second):
			break
	_check(deck.hull.breaches.is_empty(), "The second breach can be sealed independently")
	var low_oxygen := room.oxygen
	deck.toggle_door(Vector4i(13, 3, 13, 4))
	deck.assign_order(1, Deck.ENGINE)
	for i in range(310):
		deck._physics_process(TICK)
	_check(room.oxygen > low_oxygen and deck.hull.condition(Deck.ENGINE) == 1.0,
		"Oxygen recovers and crew repair room damage independently from the outer hull")

	var east := 0
	var west := 0
	deck._rng.seed = 24
	for i in range(500):
		east += deck._impact_cell(Vector2.RIGHT).x
		west += deck._impact_cell(Vector2.LEFT).x
	_check(east > west + 1400, "The side of impact biases the random cell selection")


func _check_operators() -> void:
	var voyage := _game.voyage
	var deck := voyage.deck
	voyage.reset()
	var speed := Vector2(40, 10)
	voyage.velocity = speed
	var direction := voyage.heading
	deck.assign_order(0, Vector2i(1, 3))
	voyage.advance_flight(TICK, 1.0, true, true)
	_check(voyage.heading == direction and voyage.velocity.length() < speed.length() and voyage.velocity.length() > 39.0 and not voyage.thrusting,
		"Without a pilot the ship coasts under drag")
	_check(deck.pilot_efficiency() == 0.0, "A pilot with a pending movement order leaves the post")
	deck.reset(true)
	deck.apply_hit(100.0, 0.0, 0.0, Vector2.ZERO, Deck.WEAPONS)
	_check(not voyage.fire(), "A destroyed weapons room prevents firing")
	deck.reset(true)
	deck.apply_hit(30.0, 0.0, 0.0, Vector2.ZERO, Deck.WEAPONS)
	seed(6)
	_check(voyage.fire(), "A damaged weapons room can still fire")
	var shot := voyage.projectiles[0]
	_check(shot.crew_damage == voyage.weapon.crew_damage and shot.breach_chance == voyage.weapon.breach_chance
		and not shot.velocity.normalized().is_equal_approx(Vector2.from_angle(voyage.heading)),
		"The shot carries its supplied crew damage, breach chance and increased spread")

	deck.reset(true)
	for room in deck.hull.rooms:
		room.oxygen = 0.0
	deck.crew[0].health = 1.0
	deck._physics_process(0.1)
	_check(deck.crew[0].health == 0.0 and not deck.helm_is_manned(), "Hypoxia can kill and vacate the helm")

	deck.reset(true)
	var oxygen_room := deck.hull.rooms[deck.hull.room_at[Deck.LIFE_SUPPORT]]
	for room in deck.hull.rooms:
		room.oxygen = 0.5
	deck._advance_atmosphere(0.2)
	var automatic := oxygen_room.oxygen - 0.5
	for room in deck.hull.rooms:
		room.oxygen = 0.5
	var operator := deck.crew[2]
	operator.cell = Deck.LIFE_SUPPORT_SEAT
	operator.position = Vector2(operator.cell)
	deck.assign_order(2, Deck.LIFE_SUPPORT)
	deck._advance_atmosphere(0.2)
	_check(oxygen_room.oxygen - 0.5 > automatic, "An operator improves automatic oxygen production")


func _check_reactor_power() -> void:
	var voyage := _game.voyage
	var deck := voyage.deck
	voyage.reset()
	var full_rate := deck.energy_recovery_rate()
	deck.apply_hit(50.0, 0.0, 0.0, Vector2.ZERO, deck.reactor_tile)
	_check(is_equal_approx(deck.energy_recovery_rate(), full_rate * 0.5), "A damaged reactor recharges more slowly")

	var engineer := deck.crew[1]
	engineer.cell = deck.reactor_tile + Vector2i.DOWN
	engineer.position = Vector2(engineer.cell)
	deck.assign_order(1, deck.reactor_tile)
	for frame in range(180):
		deck._physics_process(TICK)
	_check(deck.operator_at(Deck.WorkPose.REACTOR) == engineer
		and is_equal_approx(deck.energy_recovery_rate(), full_rate * 1.5), "The engineer repairs the reactor and then boosts recharge")

	deck.power.energy = 6.0
	_check(not voyage.fire() and voyage.weapon_status() == "Зарядка" and voyage.projectiles.is_empty(),
		"The weapon waits for enough energy before firing")
	var baseline := voyage.velocity
	voyage.advance_flight(TICK, 0.0, true, false)
	var low_thrust := baseline.distance_to(voyage.velocity)
	voyage.velocity = baseline
	deck.power.energy = 100.0
	voyage.advance_flight(TICK, 0.0, true, false)
	var full_thrust := baseline.distance_to(voyage.velocity)
	_check(is_equal_approx(low_thrust * 2.0, full_thrust) and deck.power.energy < 100.0,
		"At half the low-energy threshold the nozzles produce half thrust and consume energy")
	deck.power.energy = 0.0
	voyage.velocity = baseline
	voyage.advance_flight(TICK, 1.0, true, false)
	_check(voyage.velocity == baseline and not voyage.thrusting and voyage.body.active.is_empty(),
		"An empty reserve leaves only inertia")
	Input.action_press("flight_fire")
	for frame in range(90):
		deck._physics_process(TICK)
		voyage._physics_process(TICK)
		if not voyage.projectiles.is_empty():
			break
	Input.action_release("flight_fire")
	_check(voyage.projectiles.size() == 1 and deck.power.energy < 1.0,
		"Holding fire launches a shot as soon as recharge covers the cost")


func _check_enemy() -> void:
	_game._toggle_arena()
	var voyage := _game.voyage
	var enemy := voyage.add_test_enemy(voyage.Opponent.DRILL)
	_check(is_instance_valid(enemy) and enemy.deck != voyage.deck and not enemy.deck.hull.room_at.is_empty(),
		"The drill is composed with an independent crew and hull")
	enemy.deck.apply_hit(20.0, 1.0, 0.0, Vector2.ZERO, enemy.deck.engine_tile)
	enemy.advance(TICK, voyage.ship_position, voyage.velocity)
	_check(enemy.deck.crew[1].order == Deck.Order.SEAL and enemy.deck.helm_is_manned(),
		"The drill assigns free crew to its breach while keeping the pilot")
	enemy.deck.reset(true)
	var hostile_hull := enemy.deck.hull.integrity
	var local_hull := voyage.deck.hull.integrity
	voyage.body.shield.online = true
	var charge := voyage.body.shield.charge
	enemy.heading = PI
	enemy.position = voyage.ship_position + Vector2(55, 0)
	enemy.velocity = Vector2(-120, 0)
	voyage._advance_battle(TICK)
	_check(voyage.deck.hull.integrity < local_hull and enemy.deck.hull.integrity < hostile_hull
		and not enemy.can_ram() and voyage.body.shield.charge == charge,
		"Ramming damages both ships, bypasses the active shield and starts a retreat")
	_check(local_hull - voyage.deck.hull.integrity > hostile_hull - enemy.deck.hull.integrity,
		"Ramming damages the target more than the drill")
	_check(enemy.deck.hull.condition(enemy.deck.weapons_tile) < 1.0, "The ram damages the drill weapons room")
	_game._toggle_scan()
	_check(voyage.scan_enemy, "The flight scanner can show the drill deck")
	for frame in range(480):
		enemy.advance(TICK, voyage.ship_position, voyage.velocity)
	_check(enemy.deck.hull.condition(enemy.deck.weapons_tile) == 1.0 and enemy.deck.helm_is_manned(),
		"The spare crew repair the ram damage while the pilot holds the helm")
	enemy.deck.apply_hit(Hull.HULL_MAX, 0.0)
	voyage._advance_battle(TICK)
	_check(not is_instance_valid(voyage.enemy) and voyage.battle_result.is_empty(),
		"Destroying a target leaves the sandbox running")
	_game._reset()
	voyage.deck.apply_hit(Hull.HULL_MAX, 0.0)
	voyage._advance_battle(TICK)
	_check(voyage.battle_result == "Корабль потерян", "Losing the player hull ends the battle")
	_game._reset()
	for member in voyage.deck.crew:
		voyage.deck._hurt_crew(member, 100.0)
	voyage._advance_battle(TICK)
	_check(voyage.battle_result == "Корабль потерян" and voyage.deck.hull.integrity == Hull.HULL_MAX,
		"Losing the entire crew also ends the battle")


func _check_drill_pursuit() -> void:
	_game._reset()
	var voyage := _game.voyage
	voyage.set_test_damage(false, false)
	var drill := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var origin := voyage.ship_position
	drill.heading += 1.1
	drill.velocity = Vector2(12, 95)
	drill.body.spin = 1.40
	var rams := 0
	var ready := true
	for frame in range(1900):
		var angle := frame / 170.0
		voyage.ship_position = origin + Vector2(cos(angle) - 1.0, sin(angle)) * 114.0
		voyage.velocity = Vector2(-sin(angle), cos(angle)) * (114.0 * 60.0 / 170.0)
		voyage._advance_battle(TICK)
		if ready and not drill.can_ram():
			rams += 1
		ready = drill.can_ram()
	_check(rams >= 3, "The drill recovers from spin and lateral drift, then rams a turning target repeatedly")


func _check_fighter_and_test_controls() -> void:
	_game._reset()
	var voyage := _game.voyage
	var fighter := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	var drill := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	_check(voyage.enemies.size() == 2 and fighter.deck != drill.deck, "The range supports independent concurrent enemies")
	_game._toggle_scan()
	_game._cycle_scan()
	_check(voyage.enemy == drill, "The scanner can select the next hostile deck")
	for ship in [fighter, drill]:
		_check(ship.deck._build_navigation().is_empty(), "Every hostile floor tile and module is reachable")
		_check(ship.deck.tile_kind(ship.deck.crew[1].cell) == "E" and ship.deck.tile_kind(ship.deck.crew[3].cell) == "W",
			"Hostile crews spawn in their assigned compartments")
	_check(drill.deck.weapons_tile.y < drill.deck.bridge_tile.y and drill.deck.weapons_tile.y < drill.deck.engine_tile.y,
		"The drill mechanism sits ahead of the helm and engines")
	voyage.set_test_physics(2.0, 0.5)
	_check(voyage.body.mass_scale == 2.0 and voyage.body.thrust_scale == 0.5 and drill.body.mass_scale == 1.0,
		"Range tuning applies to the player's body only")
	voyage.set_test_damage(false, true)
	voyage.deck.apply_hit(30.0, 1.0)
	drill.deck.apply_hit(10.0, 0.0)
	_check(voyage.deck.hull.integrity == Hull.HULL_MAX and voyage.deck.alerts.is_empty()
		and drill.deck.hull.integrity < Hull.HULL_MAX, "Damage toggles are independent and suppressed hits do not raise alarms")

	voyage.clear_test_enemies()
	voyage.set_test_damage(false, false)
	fighter = voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	fighter.deck.power.energy = 0.0
	voyage._physics_process(TICK)
	_check(voyage.projectiles.is_empty() and fighter.deck.power.energy < 1.0,
		"Hostile weapons also need energy before they can fire")
	fighter.deck.power.energy = 100.0
	voyage._physics_process(TICK)
	_check(fighter.deck.power.energy < 92.0, "The fighter pays for its volley from its own reserve")
	_check(voyage.projectiles.size() == 2 and voyage.projectiles[0].hostile and voyage.projectiles[1].hostile,
		"The fighter fires a volley from both nose mounts")
	if voyage.projectiles.size() == 2:
		_check(voyage.projectiles[0].velocity.normalized().is_equal_approx(Vector2.from_angle(fighter.heading))
			and voyage.projectiles[0].position.distance_to(voyage.projectiles[1].position) > 10.0,
			"Both shells follow the hull from separate physical mounts")
	var volleys := 1
	var closest := INF
	var farthest_after_break := 0.0
	for frame in range(750):
		voyage._physics_process(TICK)
		if fighter.flash_remaining == Voyage.FLASH_SECONDS:
			volleys += 1
		var distance := fighter.position.distance_to(voyage.ship_position)
		closest = minf(closest, distance)
		if closest < 150.0:
			farthest_after_break = maxf(farthest_after_break, distance)
	_check(farthest_after_break > 390.0 and volleys >= 4, "The fighter breaks away and returns for another firing pass")
	voyage.clear_test_enemies()
	_check(voyage.enemies.is_empty() and voyage.projectiles.is_empty() and not voyage.scan_enemy,
		"Clearing the range also clears in-flight ammunition and the selected target")
	_game._toggle_arena()
	_check(voyage.body.mass_scale == 1.0 and voyage.body.thrust_scale == 1.0 and voyage.deck.damage_enabled,
		"Range settings do not affect the rescue campaign")


func _weapon_fixture(kind: int) -> Voyage:
	_game._reset()
	var voyage := _game.voyage
	voyage.set_test_damage(true, true)
	voyage.select_test_weapon(kind)
	voyage.heading = 0.0
	return voyage


func _check_weapon_variants() -> void:
	var effects := {}
	for index in range(Voyage.Catalog.BASE.size(), Voyage.TEST_WEAPONS.size()):
		var voyage := _weapon_fixture(index)
		var profile := voyage.weapon
		_check(profile.icon != null and not effects.has(profile.effect), "Every variant has art and its own effect")
		effects[profile.effect] = true
		var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
		target.position = voyage.ship_position + Vector2(260, 0)
		target.heading = PI
		_check(voyage.fire(), "The variant fires from the arena")
		for frame in 160:
			voyage._advance_weapons(TICK)
	_check(effects.size() == 25, "All five families have five new mechanics")
	var burst := _weapon_fixture(Voyage.Catalog.BASE.size())
	burst.fire()
	_check(burst.projectiles.size() == 3 and burst.projectiles[1].launch_delay > 0.0, "A burst is distributed across three firing times")


func _check_laser() -> void:
	var voyage := _weapon_fixture(1)
	var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	target.position = voyage.ship_position + Vector2(1700, 0)
	target.heading = PI
	var initial := target.deck.hull.integrity
	_check(voyage.fire() and voyage.deck.power.energy == 100.0, "Activating the laser does not charge a lump sum")
	var beam := voyage.projectiles[0]
	for frame in range(4):
		voyage._advance_weapons(TICK)
	_check(beam.beam_blocked and target.deck.hull.integrity == initial, "The unbounded beam reaches a distant hull before its first damage tick")
	voyage._advance_weapons(TICK)
	_check(is_equal_approx(initial - target.deck.hull.integrity, 3.0), "The laser applies one twelfth of its DPS after five 60 Hz frames")
	for frame in range(25):
		voyage._advance_weapons(TICK)
	_check(is_equal_approx(initial - target.deck.hull.integrity, 18.0) and is_equal_approx(voyage.deck.power.energy,79.0),
		"Uninterrupted contact deals six discrete ticks and drains energy over half a second")
	initial = target.deck.hull.integrity
	voyage.heading = PI * 0.5
	voyage._advance_weapons(TICK)
	_check(beam.position.is_equal_approx(voyage.muzzle_position()) and not beam.beam_blocked
		and target.deck.hull.integrity == initial, "The beam turns with its ship and damage stops when contact breaks")
	voyage._physics_process(TICK)
	_check(voyage.projectiles.is_empty(), "Releasing fire immediately stops the beam")
	voyage.deck.power.energy = 2.0
	Input.action_press("flight_fire")
	for frame in range(8):
		voyage._physics_process(TICK)
	_check(voyage.projectiles.is_empty() and voyage.deck.power.energy == 0.0, "The beam runs until its power reserve is exhausted")
	voyage.deck.power.energy = 40.0
	voyage._physics_process(TICK)
	_check(voyage.projectiles.is_empty(), "Holding fire after depletion does not flicker the beam as energy returns")
	Input.action_release("flight_fire")
	voyage._physics_process(TICK)
	Input.action_press("flight_fire")
	voyage._physics_process(TICK)
	Input.action_release("flight_fire")
	_check(is_instance_valid(voyage.laser_beam), "Another press re-arms the depleted laser")
	voyage.stop_laser()


func _check_missile() -> void:
	var voyage := _weapon_fixture(2)
	var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var off_axis := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	target.position = voyage.ship_position + Vector2(195, 64)
	target.heading = PI
	target.body.shield.online = true
	off_axis.position = voyage.ship_position + Vector2(0, 165)
	_check(voyage.fire(), "The launcher fires a missile")
	var missile := voyage.projectiles[0]
	_check(missile.target_body == target.body, "Missiles acquire the nearest eligible target inside the nose sector")
	for frame in range(18):
		voyage._advance_weapons(TICK)
	_check(missile.velocity.y > 10.0 and missile.velocity.length() < 160.0, "Missiles curve toward their lock at low speed")
	for frame in range(140):
		voyage._advance_weapons(TICK)
		if missile.blast_time > 0.0:
			break
	_check(missile.blast_time > 0.0 and target.deck.hull.integrity < Hull.HULL_MAX
		and off_axis.deck.hull.integrity == Hull.HULL_MAX and is_equal_approx(target.body.shield.charge, 100.0),
		"The missile passes through an active shield and detonates on the hull")

	target.body.shield.reset()
	var hull := target.deck.hull.integrity
	var far_side := target.body.position + Vector2(1, 0) * (target.body.shield_radius() + 81.0)
	missile.position = far_side
	Voyage.Weapons._explode(missile, voyage._weapon_targets())
	var distant_drain := 100.0 - target.body.shield.charge
	missile.position = far_side - Vector2(50, 0)
	Voyage.Weapons._explode(missile, voyage._weapon_targets())
	_check(distant_drain > 0.0 and 100.0 - target.body.shield.charge > distant_drain * 2.0
		and target.deck.hull.integrity == hull, "An external blast falls off with distance and only hits the field")

	voyage = _weapon_fixture(2)
	_check(voyage.fire(), "A missile can launch without a target")
	var timed := voyage.projectiles[0]
	timed.remaining = TICK
	voyage._advance_weapons(TICK)
	_check(timed.blast_time > 0.0 and voyage.deck.hull.integrity < Hull.HULL_MAX,
		"The fuse can detonate an unguided missile and its blast can damage the firing ship")


	voyage = _weapon_fixture(2)
	var carrier := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	carrier.position = voyage.ship_position + Vector2(360, 0)
	var wreck := Voyage.Wreck.new()
	wreck.collider = Voyage.Physics.Body.new()
	wreck.collider.model = Voyage.RESCUE_MODEL
	wreck.collider.position = voyage.ship_position + Vector2(140, 0)
	voyage.wrecks.append(wreck)
	_check(voyage.fire(), "A missile can acquire a target behind wreckage")
	var blocked := voyage.projectiles[0]
	for step in 160:
		voyage._advance_weapons(TICK)
		if blocked.blast_time > 0.0:
			break
	_check(blocked.blast_time > 0.0 and blocked.position.x < wreck.collider.position.x
		and carrier.deck.hull.integrity == Hull.HULL_MAX, "A swept missile hit detonates against a wreck before reaching the target")


func _check_emp_missile_guidance() -> void:
	var voyage := _weapon_fixture(3)
	var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	target.position = voyage.ship_position + Vector2(335, 0)
	_check(voyage.fire(), "The EMP wave fires before the missiles enter its path")
	var missile_profile := Voyage.TEST_WEAPONS[2]
	var intercepted: Voyage.Projectile = missile_profile.projectile.instantiate()
	var outside: Voyage.Projectile = missile_profile.projectile.instantiate()
	for missile in [intercepted, outside]:
		missile.profile = missile_profile
		missile.shooter = voyage.body
		missile.target_body = target.body
		missile.launch(voyage.muzzle_position() + Vector2(75, 0 if missile == intercepted else 420), Vector2.RIGHT)
		missile.velocity = Vector2.RIGHT * missile_profile.missile_speed
		voyage.add_child(missile)
		voyage.projectiles.append(missile)
	for frame in range(19):
		voyage._advance_weapons(TICK)
	_check(intercepted.guidance_disabled and intercepted.target_body == null
		and intercepted.velocity.length() > 0.0 and intercepted.blast_time == 0.0,
		"The EMP removes the lock but leaves the missile in flight")
	_check(not outside.guidance_disabled and outside.target_body == target.body,
		"The EMP leaves missiles outside its cone guided")


func _check_arena_fleet_and_relics() -> void:
	for index in Voyage.Relics.TITLES.size():
		var voyage := _weapon_fixture(Voyage.TEST_WEAPONS.size() + index)
		voyage.add_test_fleet(Voyage.Opponent.FIGHTER)
		var ally := voyage.allies[0]
		ally.position = voyage.ship_position + Vector2(180, 0)
		ally.velocity = Vector2(68, 23)
		var hostile := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
		hostile.position = voyage.ship_position + Vector2(330, 0)
		_check(voyage.selected_relic() == index and voyage.fire() and voyage.relic_flash_kind == index,
			"Every archeotech weapon can be equipped and fired at the range")
		if index == Voyage.Relics.Relic.CORVUS:
			_check(ally.deck.electronics_burned and ally.deck.crew_alive() > 0,
				"Corvus burns a friendly ship's electronics and leaves its crew alive")
		elif index == Voyage.Relics.Relic.NEURAL:
			_check(ally.deck.crew_alive() == 0 and ally.deck.hull.integrity == Hull.HULL_MAX,
				"The Neural Burner kills allied crew without damaging the hull")
		else:
			_check(ally.deck.hull.integrity == 0.0 and hostile.deck.hull.integrity == Hull.HULL_MAX,
				"The Rift hits the first hull even when a friendly ship intercepts the beam")
			continue
		var original_sprite := ally.sprite
		voyage._retire_allies()
		var wreck: Voyage.Wreck = voyage.wrecks.back()
		var start := wreck.collider.position
		voyage._advance_wrecks(TICK)
		_check(wreck.texture == original_sprite and wreck.collider.position.is_equal_approx(start + Vector2(68, 23) * TICK),
			"An intact disabled ship retains its sprite and drifts at the same velocity")

	var voyage := _weapon_fixture(0)
	voyage.add_test_fleet(Voyage.Opponent.FIGHTER)
	voyage.add_test_fleet(Voyage.Opponent.MISSILE_FIGHTER)
	var ally := voyage.allies[0]
	var other := voyage.allies[1]
	var enemy := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	ally.position = voyage.ship_position + Vector2(35, 0)
	ally.velocity = Vector2(-85, 0)
	_check(voyage._resolve_fleet_contacts(TICK), "The fleet collides with the player hull")
	ally.position = voyage.ship_position + Vector2(330, 0)
	other.position = voyage.ship_position + Vector2(180, 130)
	enemy.position = ally.position + Vector2(32, 0)
	enemy.velocity = Vector2(-90, 0)
	var enemy_velocity := enemy.velocity
	_check(voyage._resolve_fleet_contacts(TICK) and enemy.velocity != enemy_velocity,
		"An ally and a hostile exchange momentum on contact")
	enemy.position = ally.position + Vector2(90, 0)
	_check(voyage._enemy_target(enemy, {}) == ally.body, "Hostiles target an exposed friendly escort")
	voyage._advance_allies(TICK)
	_check(other.combat_target == enemy.body, "The fleet engages threats without a manual order")
	ally.deck.hull.integrity = Hull.HULL_MAX * 0.2
	voyage._advance_allies(TICK)
	_check(ally.retreating and ally.combat_target == null and other.combat_target == enemy.body,
		"Critically damaged ships withdraw while their formation keeps fighting")
	var flanker := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	flanker.position = voyage.ship_position + Vector2(0, 615)
	voyage._advance_allies(TICK)
	_check(other.combat_target == enemy.body and voyage.allies[2].combat_target == flanker.body,
		"The second pair intercepts a threat on a different bearing")


func _check_emp() -> void:
	var voyage := _weapon_fixture(3)
	var near_ship := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var far_ship := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var outside := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	near_ship.position = voyage.ship_position + Vector2(105, 0)
	far_ship.position = voyage.ship_position + Vector2(305, 0)
	outside.position = voyage.ship_position + Vector2(0, 150)
	near_ship.heading = PI
	far_ship.heading = PI
	_check(voyage.fire(), "The EMP emits a traveling cone")
	voyage._advance_weapons(TICK)
	_check(near_ship.deck.power.energy == 100.0 and far_ship.deck.power.energy == 100.0,
		"Ships beyond the wave front are unaffected")
	var rim := PackedVector2Array([Vector2(100, 35), Vector2(122, 35), Vector2(122, 64), Vector2(100, 64)])
	_check(Voyage.Weapons._sector_front(Vector2.ZERO, 0.0, deg_to_rad(20.0), rim, 100.0, 115.0) != null,
		"An EMP hits the hull where it intersects the cone even if its center is outside")
	for frame in range(35):
		voyage._advance_weapons(TICK)
	_check(near_ship.deck.power.energy < far_ship.deck.power.energy and far_ship.deck.power.energy < 100.0
		and outside.deck.power.energy == 100.0, "The EMP weakens with distance and misses ships outside the cone")
	_check(near_ship.deck.emp_timers.size() == 3 and near_ship.deck.hull.integrity == Hull.HULL_MAX
		and not near_ship.deck.module_online(near_ship.deck.weapons_tile),
		"EMP disables multiple systems toward the near side without damaging their hull")
	for frame in range(210):
		near_ship.deck._physics_process(TICK)
	_check(near_ship.deck.emp_timers.is_empty() and near_ship.deck.module_online(near_ship.deck.weapons_tile),
		"Disabled systems automatically return when the EMP timer ends")

	_check(near_ship.deck.emp_recovery_time > 6.4 and near_ship.deck.energy_recovery_rate() < 10.0,
		"EMP keeps reactor recovery suppressed after its brief system shutdown")
	near_ship.deck._physics_process(6.49)
	_check(near_ship.deck.emp_recovery_time > 0.0, "The recharge debuff lasts a full ten simulation seconds")
	near_ship.deck._physics_process(0.02)
	_check(near_ship.deck.emp_recovery_time == 0.0 and near_ship.deck.energy_recovery_rate() == 10.0,
		"Normal reactor recovery comes back after the ten-second debuff")


func _check_missile_fighter_tactics() -> void:
	var voyage := _weapon_fixture(0)
	voyage.set_test_damage(false, false)
	var fighter := voyage.add_test_enemy(Voyage.Opponent.MISSILE_FIGHTER)
	fighter.deck.power.energy = 9.0
	var recovery := fighter.deck.power.energy
	for frame in range(150):
		voyage._advance_battle(TICK)
		voyage._advance_weapons(TICK)
	_check(fighter.conserving_power and not fighter.shot_requested and fighter.deck.power.energy > recovery,
		"A low-energy missile fighter retreats without shooting and gains energy")
	var closest := INF
	var shots := 0
	for frame in range(1700):
		voyage._advance_battle(TICK)
		voyage._advance_weapons(TICK)
		closest = minf(closest, fighter.position.distance_to(voyage.ship_position))
		if fighter.flash_remaining == Voyage.FLASH_SECONDS:
			shots += 1
	_check(closest > 155.0 and shots >= 4, "Missile fighters keep their distance across repeated attack and recharge cycles")


func _check_railgun() -> void:
	var voyage := _weapon_fixture(4)
	var first := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var second := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	first.position = voyage.ship_position + Vector2(145, 0)
	second.position = voyage.ship_position + Vector2(285, 0)
	first.heading = PI
	second.heading = PI
	_check(voyage.fire(), "Railgun launches")
	for frame in range(20):
		voyage._advance_weapons(TICK)
	var damaged_rooms := 0
	for room in first.deck.hull.rooms:
		if room.integrity < Hull.ROOM_MAX:
			damaged_rooms += 1
	_check(damaged_rooms >= 2 and second.deck.hull.integrity < Hull.HULL_MAX,
		"The rail bolt damages multiple compartments in order and exits to hit another ship")


func _check_aim_and_inner_shield() -> void:
	var voyage := _weapon_fixture(0)
	var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	var origin := voyage.muzzle_position()
	target.position = origin + Vector2(220.0, 8.0)
	target.velocity = Vector2(0.0, 50.0)
	voyage.set_computer("aim", 1)
	var aim := voyage.assisted_target()
	_check(not aim.is_empty() and aim.point.y > target.position.y,
		"Aim assistance marks the intercept ahead of a moving target")
	_check(voyage.fire(), "The assisted kinetic weapon fires")
	var direction := voyage.projectiles[0].velocity.angle()
	_check(direction > 0.0 and direction <= deg_to_rad(4.0) + 0.0001,
		"Aiming nudges the shot within a four-degree limit")

	voyage = _weapon_fixture(0)
	target = voyage.add_test_enemy(Voyage.Opponent.DRILL)
	target.position = voyage.muzzle_position() + Vector2(42.0, 0.0)
	target.heading = PI
	target.body.shield.online = true
	var charge := target.body.shield.charge
	var integrity := target.deck.hull.integrity
	_check(voyage.fire(), "A kinetic shot can start inside the enemy field")
	for frame in range(7):
		voyage._advance_weapons(TICK)
	_check(target.body.shield.charge == charge and target.deck.hull.integrity < integrity,
		"A shot fired inside a shield damages the hull directly")

	voyage = _weapon_fixture(0)
	target = voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
	target.position = voyage.ship_position + Vector2(49.0, 0.0)
	target.heading = PI
	target.velocity = Vector2(-95.0, 0.0)
	integrity = voyage.deck.hull.integrity
	voyage._resolve_enemy_contact(target, TICK)
	var damage := integrity - voyage.deck.hull.integrity
	_check(damage > 0.0 and damage < 44.0 and target.deck.hull.integrity < Hull.HULL_MAX,
		"An ordinary ship collision damages both hulls less than a drill ram")


func _check_fields_and_swarm() -> void:
	var voyage := _weapon_fixture(4)
	var target := voyage.add_test_enemy(Voyage.Opponent.DRILL)
	target.position = voyage.ship_position + Vector2(180, 0)
	target.heading = PI
	var field := target.body.shield
	field.online = true
	_check(voyage.fire(), "Rail launches into a strong shield")
	for tick in range(14):
		voyage._advance_weapons(TICK)
	_check(field.charge == 62.0 and target.deck.hull.integrity == Hull.HULL_MAX, "A strong shield stops a rail shot")
	field.charge = 49.0
	voyage.weapon_cooldown = 0.0
	voyage.deck.power.energy = 100.0
	_check(voyage.fire(), "Rail launches into a weak shield")
	for tick in range(14):
		voyage._advance_weapons(TICK)
	_check(field.collapsed and field.charge == 0.0 and target.deck.hull.integrity <= Hull.HULL_MAX - 38.0,
		"A weak shield collapses and rail damage reaches the hull without reduction")
	field.advance(6.0)
	_check(field.collapsed and field.charge == 40.0, "A collapsed shield charges under hull fire and remains offline")
	field.advance(3.0)
	_check(field.active() and field.charge == 100.0, "A collapsed shield only returns at full charge")

	voyage.select_test_weapon(3)
	voyage.weapon_cooldown = 0.0
	voyage.deck.power.energy = 100.0
	var energy := target.deck.power.energy
	_check(voyage.fire(), "EMP launches into an active field")
	for tick in range(25):
		voyage._advance_weapons(TICK)
	_check(field.collapsed and field.charge == 0.0 and field.emp_time > 0.0 and target.deck.power.energy == energy,
		"An active field absorbs EMP and loses its charge instead of exposing the modules")
	field.advance(2.0)
	_check(field.charge == 0.0, "EMP pauses recharge during suppression")

	_game._reset()
	_check(voyage.deck.load_layout(Deck.RESCUE_LAYOUT).is_empty(), "Load the compact player deck")
	voyage.set_test_damage(false, true)
	_check(not voyage.body.shield.active(), "An unstaffed field cannot absorb fire")
	voyage.deck.assign_order(1, voyage.deck.shield_tile)
	for tick in range(420):
		voyage.deck._physics_process(TICK)
		voyage._physics_process(TICK)
	_check(voyage.body.shield.active(), "Posting an operator brings the field online")

	var carrier := voyage.add_test_enemy(Voyage.Opponent.SWARM)
	var drone_shots := 0
	for tick in range(1150):
		voyage._physics_process(TICK)
		drone_shots += voyage.drones.filter(func(drone: Voyage.Drone) -> bool: return drone.shot_requested).size()
	_check(voyage.drones.size() == 6 and drone_shots > 8, "A carrier maintains a six-drone firing orbit")
	_check(carrier.position.distance_to(voyage.ship_position) > 310.0 and voyage.drones.all(
		func(drone: Voyage.Drone) -> bool: return absf(drone.body.position.distance_to(voyage.ship_position)
			- Voyage.Drone.ORBIT_RADIUS) < 40.0), "Drones settle into orbit while their carrier keeps its distance")
	if not voyage.drones.is_empty():
		voyage.drones[0].strike(100.0)
	for tick in range(120):
		voyage._physics_process(TICK)
	_check(voyage.drones.size() == 6, "The carrier replaces a destroyed drone")
	carrier.deck.apply_hit(Hull.HULL_MAX, 0.0)
	for tick in range(245):
		voyage._physics_process(TICK)
	_check(voyage.drones.is_empty() and voyage.wrecks.size() == 1 and voyage.wrecks[0].collider != null,
		"Orphan drones detonate, and only the large carrier leaves a persistent collider")
	if voyage.wrecks.size() == 1:
		var obstacle := voyage.wrecks[0].collider
		obstacle.position = voyage.ship_position + Vector2(43, 0)
		obstacle.velocity = Vector2.ZERO
		voyage.heading = 0.0
		voyage.velocity = Vector2(65, 0)
		voyage._advance_wrecks(TICK)
		_check(voyage.velocity.x < 65.0 and obstacle.velocity.x > 0.0,
			"An impact transfers momentum between the player and a large wreck")
		var fighter := voyage.add_test_enemy(Voyage.Opponent.FIGHTER)
		fighter.position = obstacle.position - Vector2(170, 13)
		fighter.obstacles = voyage._wreck_colliders()
		_check(fighter._avoid_wrecks(Vector2(160, 0)).y < 0.0,
			"A fighter plans a detour on the clear side of a wreck")


func _check(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		push_error(message)
