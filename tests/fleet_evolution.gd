extends SceneTree

const Voyage = preload("res://flight/voyage_state.gd")
const Tactics = preload("res://flight/fleet_tactics.gd")
const Deck = preload("res://deck/deck_simulation.gd")
const HULL = preload("res://deck/hull.gd")
const TICK := 1.0 / 30.0
const MATCH_TICKS := 60 * 30
const POPULATION := 7
const GENERATIONS := 5
const ELITES := 2
const TRAIN := [[0, 3], [2, 4], [5, 1], [6, 10], [0, 7], [5, 6], [8, 2], [4, 1]]
const TEST := [[3, 5], [2, 6], [7, 9], [0, 10], [2, 11], [3, 4], [1, 7], [6, 5], [8, 1], [0, 4]]

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "--batch":
		await _run_batch(args[1], args[2])
		return
	var output := args[0] if not args.is_empty() else "/tmp/eve-fleet-evolution.json"
	var smoke := "--smoke" in args
	_rng.seed = 865942
	var population: Array[Dictionary] = [{"genes": Tactics.NEUTRAL.duplicate()}]
	while population.size() < POPULATION:
		population.append({"genes": _breed(Tactics.NEUTRAL, Tactics.NEUTRAL, 0.76)})
	var history := []
	var started := Time.get_ticks_msec()
	for generation in (1 if smoke else GENERATIONS):
		for candidate in population:
			if not candidate.has("train"):
				candidate.train = await _series(candidate.genes, 1, false, 1 if smoke else Voyage.FLEET_ENVIRONMENTS.size())
		population.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.train.score > b.train.score)
		history.append(population[0].train.total)
		print("Generation %d winner %s [%d seconds]" % [generation + 1, population[0].train.total,
			(Time.get_ticks_msec() - started) / 1000])
		if generation == GENERATIONS - 1 or smoke:
			break
		population.resize(ELITES)
		while population.size() < POPULATION:
			var first: Array = population[_rng.randi_range(0, ELITES - 1)].genes
			var second: Array = population[_rng.randi_range(0, ELITES - 1)].genes
			population.append({"genes": _breed(first, second, lerpf(0.52, 0.25, generation / 4.0))})
	var winner := population[0]
	var result := {"seed": _rng.seed, "population": POPULATION, "generations": history.size(),
		"evaluated_genomes": POPULATION + (history.size() - 1) * (POPULATION - ELITES),
		"genes": Tactics.GENE_NAMES, "weights": winner.genes,
		"training": winner.train, "history": history,
		"validation": await _series(winner.genes, 1 if smoke else 8, true, Voyage.FLEET_ENVIRONMENTS.size())}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write evolution results: " + output)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	print("Validation %s" % [result.validation.total])
	quit()


func _breed(first: Array, second: Array, scale: float) -> Array:
	var child := []
	for index in first.size():
		var gene: float = first[index] if _rng.randf() < 0.5 else second[index]
		if _rng.randf() < 0.45:
			gene += _rng.randfn(0.0, scale)
		var lower := 0.45 if index < 15 else (-1.25 if index >= 16 else 0.0)
		var upper := 2.0 if index < 13 else (1.45 if index < 15 else 2.1)
		child.append(snappedf(clampf(gene, lower, upper), 0.001))
	return child


func _series(genes: Array, pairs: int, validation: bool, environments: int) -> Dictionary:
	var total := [0, 0, 0]
	var three_fleets := [0, 0, 0]
	var rows := []
	var score := 0.0
	for environment in environments:
		var record := [0, 0, 0]
		for pair in pairs:
			var match_seed := (289021 if validation else 106603) + 3991 * environment + pair * 701
			var three := validation and pair >= 6
			for seat in 2:
				var match_result := _battle(genes, seat, environment, match_seed, validation, three)
				var result: int = match_result.result
				record[result] += 1
				total[result] += 1
				if three:
					three_fleets[result] += 1
				score += [1.0, 0.5, 0.0][result] + float(match_result.margin) * 0.03
				await process_frame
		rows.append({"environment": Voyage.FLEET_ENVIRONMENTS[environment], "record": record})
		if validation:
			print("Validation %s %s" % [Voyage.FLEET_ENVIRONMENTS[environment], record])
	return {"total": total, "score": score, "environments": rows, "three_fleets": three_fleets}


func _run_batch(input: String, output: String) -> void:
	var jobs: Variant = JSON.parse_string(FileAccess.get_file_as_string(input))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if not jobs is Array or file == null:
		push_error("Cannot read batch or write results")
		quit(1)
		return
	for job: Dictionary in jobs:
		var result := _battle(job.genes, int(job.seat), int(job.environment), int(job.seed),
			bool(job.validation), bool(job.three), job)
		result.id = job.id
		file.store_line(JSON.stringify(result))
		file.flush()
		await process_frame
	file.close()
	quit()


func _battle(genes: Array, seat: int, environment: int, match_seed: int, validation: bool, three: bool,
		job := {}) -> Dictionary:
	seed(match_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var voyage := Voyage.new()
	voyage.process_mode = Node.PROCESS_MODE_DISABLED
	voyage.weapon = Voyage.TEST_WEAPONS.front()
	voyage.in_arena = true
	voyage.fleet_arena = true
	var deck := Deck.new()
	voyage.add_child(deck)
	root.add_child(voyage)
	voyage.configure(deck)
	voyage.ship_position = Vector2.ZERO
	voyage.set_fleet_environment(environment, match_seed)
	voyage.fleet_computer.side_genes = {0: Tactics.NEUTRAL, 1: Tactics.NEUTRAL, 2: Tactics.NEUTRAL}
	for side in voyage.fleet_computer.side_genes:
		voyage.fleet_computer.side_genes[side] = job.get("opponent", Tactics.NEUTRAL)
	voyage.fleet_computer.side_genes[seat] = genes
	var rosters := TEST if validation else TRAIN
	var offset := rng.randi_range(0, rosters.size() - 1)
	var angle := rng.randf_range(-PI, PI)
	var distance := rng.randf_range(195.0, 330.0)
	if not job.is_empty():
		distance = rng.randf_range(130.0, 290.0) if environment == Voyage.Galaxy.Hazard.ION else rng.randf_range(175.0, 440.0)
	var team_count := 3 if three else 2
	var initial := [0, 0, 0]
	for side in team_count:
		var roster: Array = rosters[(offset + side * 3) % rosters.size()].duplicate()
		if not job.is_empty():
			var extra := int(job.get("extra", 0))
			for index in extra:
				var equipment: Array = rosters[rng.randi_range(0, rosters.size() - 1)]
				roster.append(equipment[rng.randi_range(0, equipment.size() - 1)])
		initial[side] = roster.size()
		var axis := Vector2.from_angle(angle + TAU / team_count * side)
		for index in roster.size():
			var lateral := (index - (roster.size() - 1) * 0.5) * rng.randf_range(105.0, 145.0)
			var position := axis * (distance + rng.randf_range(-24.0, 24.0)) + axis.orthogonal() * lateral
			if not job.is_empty():
				while voyage.enemies.any(func(ship: Voyage.EnemyShip) -> bool:
						return ship.position.distance_squared_to(position) < 70.0 ** 2):
					position += axis * 90.0
			if not voyage.place_fleet_ship(position, side, roster[index]):
				push_error("Fleet placement rejected")
			voyage.enemies.back().heading = (-axis).angle()
	voyage.toggle_fleet_battle()
	var match_ticks := int(job.get("seconds", 60)) * 30
	for tick in match_ticks:
		voyage._physics_process(TICK)
		if not voyage.fleet_running:
			break
	var survivors := {}
	var strengths := [0.0, 0.0, 0.0]
	for ship in voyage.enemies:
		if not ship.disabled():
			var side := ship.body.fleet_side
			survivors[side] = true
			strengths[side] += ship.deck.hull.integrity / HULL.HULL_MAX / float(initial[side])
	var result := 1
	if survivors.size() == 1:
		result = 0 if survivors.has(seat) else 2
	elif not survivors.is_empty() and not survivors.has(seat):
		result = 2
	var opposition := 0.0
	for side in team_count:
		if side != seat:
			opposition = maxf(opposition, strengths[side])
	voyage.queue_free()
	return {"result": result, "margin": strengths[seat] - opposition}
