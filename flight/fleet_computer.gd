extends RefCounted

const Tactics = preload("res://flight/fleet_tactics.gd")
const Ship = preload("res://flight/enemy_ship.gd")
const Hull = preload("res://deck/hull.gd")
const Physics = preload("res://flight/ship_physics.gd")
const Profile = preload("res://flight/weapon_profile.gd")
const UPDATE_INTERVAL := 0.65
const TRAINED := preload("res://flight/content/fleet_genome.json")
const EXPANDED := Tactics.NEUTRAL + Tactics.Maneuvers.DEFAULTS

var orders := {}
var side_genes := {}
var _clock := 0.0
var _elapsed := 0.0
var _rng := RandomNumberGenerator.new()


func uses_trained_genes(side: int) -> bool:
	return _genes(side) != Tactics.NEUTRAL


func select_genes(side: int, trained: bool) -> void:
	side_genes[side] = TRAINED.data.weights if trained else Tactics.NEUTRAL
	reset()


func select_expanded_genes(side: int) -> void:
	side_genes[side] = EXPANDED
	reset()


func policy_index(side: int) -> int:
	return 2 if _genes(side).size() == EXPANDED.size() else int(uses_trained_genes(side))


func _genes(side: int) -> Array:
	return side_genes.get(side, Tactics.NEUTRAL)


func reset() -> void:
	orders.clear()
	_clock = 0.0
	_elapsed = 0.0
	_rng.seed = 7139


func update(groups: Dictionary, obstacles: Array[Physics.Body], delta: float, leader: Physics.Body = null,
		terrain := Callable()) -> void:
	_clock -= delta
	_elapsed += delta
	if _clock > 0.0:
		return
	_clock = UPDATE_INTERVAL
	var next := {}
	var profiles := {}
	for side in groups:
		profiles[side] = _profile(groups[side])
	for side in profiles:
		var stats: Dictionary = profiles[side]
		if leader != null and side == 0:
			stats.center = stats.center.lerp(leader.position, 0.56)
		if terrain.is_valid():
			stats.merge(terrain.call(stats.center), true)
		var contacts: Array[Dictionary] = []
		for rival_side in groups:
			if rival_side == side:
				continue
			var enemy: Dictionary = profiles[rival_side]
			var nearby := false
			for ship: Ship in groups[rival_side]:
				var distance: float = stats.center.distance_to(ship.position)
				nearby = nearby or distance < 570.0
				var blocked := obstacles.any(func(wreck: Physics.Body) -> bool:
					return Physics.segment_hit(stats.center, ship.position, wreck.outline()) != null)
				var field := ship.body.shield
				contacts.append({"ship": ship, "distance": distance, "health": ship.deck.hull.integrity / Hull.HULL_MAX,
					"ranged": enemy.ranged, "blocked": float(blocked),
					"threat": 1.0 if ship.fleet_role in [Ship.FleetRole.CARRIER, Ship.FleetRole.BOARDER, Ship.FleetRole.DRILL]
						or (ship.weapon != null and ship.weapon.kind in [Profile.Kind.EMP, Profile.Kind.RAIL]) else 0.0,
					"hazard": terrain.call(stats.center.lerp(ship.position, 0.55)).hazard if terrain.is_valid() else 0.0,
					"support": maxf(0.0, Vector2.from_angle(leader.heading).dot(leader.position.direction_to(ship.position)))
						if leader != null and side == 0 and leader.velocity.length() > 25.0 else 0.0,
					"shield": field.charge / field.capacity if field != null else 0.0})
			stats.pressure += int(nearby)
		var previous: int = orders.get(side, {}).get("plan", -1)
		var genes := _genes(side)
		var base_size := Tactics.NEUTRAL.size()
		var best := Tactics.evolve(stats, contacts, previous, _rng, genes)
		if not best.is_empty():
			var pattern := 0
			var beat := 0
			var advance := 1.0
			var retreat := 0.24
			if genes.size() == base_size + Tactics.Maneuvers.DEFAULTS.size():
				pattern = Tactics.Maneuvers.select(stats, contacts[best.target], genes, base_size,
					orders.get(side, {}).get("pattern", 0))
				beat = floori(_elapsed / (4.4 * float(genes[base_size + 8])))
				advance = genes[base_size + 9]
				retreat = genes[base_size + 10]
			next[side] = {"plan": best.plan, "target": contacts[best.target].ship,
				"center": stats.center, "spread": best.spread, "depth": best.depth * advance, "pattern": pattern,
				"beat": beat, "retreat": retreat}
	orders = next


func _profile(roster: Array) -> Dictionary:
	var stats := {"center": Vector2.ZERO, "health": 0.0, "ranged": 0.0, "pressure": 0,
		"emp": 0, "guns": 0, "drills": 0, "boarders": 0, "carriers": 0, "wounded": 0, "size": roster.size(),
		"ion": 0.0, "radiation": 0.0}
	for ship: Ship in roster:
		var hull := ship.deck.hull.integrity / Hull.HULL_MAX
		stats.center += ship.position
		stats.health += hull * float(ship.deck.crew_alive()) / maxf(ship.deck.crew.size(), 1)
		stats.wounded += int(hull < 0.48)
		match ship.fleet_role:
			Ship.FleetRole.DRILL: stats.drills += int(ship.deck.module_online(ship.deck.engine_tile))
			Ship.FleetRole.BOARDER: stats.boarders += int(ship.deck.module_online(ship.deck.teleport_tile))
			Ship.FleetRole.CARRIER: stats.carriers += int(ship.deck.module_online(ship.deck.weapons_tile))
		if ship.weapon != null and ship.deck.module_online(ship.deck.weapons_tile):
			stats.guns += 1
			stats.emp += int(ship.weapon.kind == Profile.Kind.EMP)
			stats.ranged += float(ship.weapon.kind in [Profile.Kind.MISSILE, Profile.Kind.RAIL])
	stats.center /= float(roster.size())
	stats.health /= roster.size()
	stats.ranged /= roster.size()
	return stats
