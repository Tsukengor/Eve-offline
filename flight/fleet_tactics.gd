extends RefCounted

enum Plan { LINE, FLANK, STANDOFF, SCREEN, WITHDRAW, FOCUS, EMP_BREACH, RAM, BOARD, SWARM, RELIEF }
const TITLES := ["Линия", "Охват", "Дальний бой", "Прикрытие", "Отход", "Сосредоточенный огонь",
	"Прорыв под ЭМИ", "Таранный клин", "Абордаж", "Налёт дронов", "Смена передовой"]
const ELITE_COUNT := 4
const GENERATIONS := 3
const Maneuvers = preload("res://flight/fleet_maneuvers.gd")
const STRATAGEM_COUNT := 99
const NEUTRAL := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
	1.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0]
const GENE_NAMES := ["line", "flank", "standoff", "screen", "withdraw", "focus", "emp_breach", "ram",
	"board", "swarm", "relief", "weak_targets", "target_distance", "formation_width", "formation_depth",
	"hazard_avoidance", "ion_pressure", "stellar_pressure"]


static func title(plan: int, pattern: int) -> String:
	return TITLES[plan] if pattern == 0 else "%s · %s" % [TITLES[plan], Maneuvers.TITLES[pattern]]


# A genome selects a fleet plan, rival, width and depth. The evaluator is a
# short-horizon tactical estimate, so this search runs during the battle.
static func evolve(own: Dictionary, rivals: Array[Dictionary], previous: int, rng: RandomNumberGenerator,
		genes: Array = NEUTRAL) -> Dictionary:
	if rivals.is_empty():
		return {}
	var population: Array[Dictionary] = []
	for index in rivals.size():
		for plan in TITLES.size():
			if _eligible(plan, own):
				population.append({"plan": plan, "target": index, "spread": 1.0, "depth": 1.0})
	for generation in range(GENERATIONS + 1):
		for candidate in population:
			candidate.score = _fitness(candidate, own, rivals[candidate.target], previous, genes)
		population.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
		if generation == GENERATIONS:
			break
		population.resize(mini(ELITE_COUNT, population.size()))
		var elite := population.duplicate()
		for attempt in 8:
			var first: Dictionary = elite[rng.randi_range(0, elite.size() - 1)]
			var second: Dictionary = elite[rng.randi_range(0, elite.size() - 1)]
			var plan: int = first.plan
			if rng.randf() < 0.30:
				var mutation := rng.randi_range(0, TITLES.size() - 1)
				if _eligible(mutation, own):
					plan = mutation
			var target: int = second.target if rng.randf() > 0.22 else rng.randi_range(0, rivals.size() - 1)
			var spread := clampf((first.spread + second.spread) * 0.5 + rng.randf_range(-0.25, 0.25), 0.65, 1.5)
			var depth := clampf((first.depth + second.depth) * 0.5 + rng.randf_range(-0.24, 0.24), 0.68, 1.38)
			population.append({"plan": plan, "target": target, "spread": spread, "depth": depth})
	return population.front()


static func _eligible(plan: int, own: Dictionary) -> bool:
	match plan:
		Plan.EMP_BREACH: return own.emp > 0 and own.guns >= 2
		Plan.RAM: return own.drills > 0
		Plan.BOARD: return own.boarders > 0
		Plan.SWARM: return own.carriers > 0
		Plan.RELIEF: return own.wounded > 0 and own.size > own.wounded
		Plan.STANDOFF: return own.ranged > 0.0
		_: return true


static func _fitness(candidate: Dictionary, own: Dictionary, rival: Dictionary, previous: int, genes: Array = NEUTRAL) -> float:
	var plan: int = candidate.plan
	var blocked: float = rival.blocked
	var pressure: float = own.pressure
	var score: float = 0.45 * (1.0 - rival.health) * genes[11] - rival.distance / 1600.0 * genes[12] + rival.get("support", 0.0) * 0.32
	score -= rival.get("hazard", 0.0) * genes[15]
	if genes.size() == NEUTRAL.size() + Maneuvers.DEFAULTS.size():
		score += rival.get("threat", 0.0) * genes.back()
	var doctrine := 0.0
	var preferred_spread := 1.0 + blocked * 0.2
	var preferred_depth: float = 0.9 + (1.0 - own.health) * 0.28 + rival.ranged * 0.12
	match plan:
		Plan.LINE: doctrine = 1.1 + (1.0 - own.ranged) * 0.5 - blocked * 0.6
		Plan.FLANK:
			doctrine = 1.0 + rival.ranged * 0.9 + blocked
			preferred_spread += 0.27
		Plan.STANDOFF:
			doctrine = 1.0 + own.ranged * 2.0 - blocked * 1.3
			preferred_depth += 0.16
		Plan.SCREEN: doctrine = pressure * 0.95 + (1.0 - own.health) * 0.7
		Plan.WITHDRAW: doctrine = (0.53 - own.health) * 8.0 + pressure * 0.4 - 0.6
		Plan.FOCUS: doctrine = 0.85 + (1.0 - rival.health) * 1.45 - blocked
		Plan.EMP_BREACH: doctrine = 1.25 + rival.shield * 1.9 - blocked
		Plan.RAM:
			doctrine = 1.35 + (1.0 - rival.shield) * 0.8 - rival.distance / 1100.0 - blocked
			preferred_depth -= 0.15
		Plan.BOARD: doctrine = 1.6 + (1.0 - rival.health) * 0.6 - rival.distance / 1150.0
		Plan.SWARM: doctrine = 1.1 + rival.ranged + minf(own.carriers, 2) * 0.35
		Plan.RELIEF: doctrine = 0.9 + float(own.wounded) / own.size * 3.0
	score += doctrine * genes[plan]
	if plan in [Plan.RAM, Plan.BOARD, Plan.SWARM, Plan.FOCUS]:
		score += own.get("ion", 0.0) * genes[16] + own.get("radiation", 0.0) * genes[17]
	elif plan in [Plan.STANDOFF, Plan.WITHDRAW, Plan.SCREEN]:
		score -= own.get("radiation", 0.0) * genes[17]
	if plan == previous:
		score += 0.18
	return score - absf(candidate.spread - preferred_spread * genes[13]) * 0.55 \
		- absf(candidate.depth - preferred_depth * genes[14]) * 0.45
