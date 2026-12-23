extends RefCounted

enum Pattern { STANDARD, WEDGE, PINCER, COLUMN, ROTATION, CROSSFIRE, ECHELON, PULSE, ESCORT }
const TITLES := ["Базовый строй", "Клин", "Клещи", "Колонна", "Ротация звеньев",
	"Перекрёстный огонь", "Эшелоны", "Атака волнами", "Охранение специалистов"]
const GENES := ["wedge", "pincer", "column", "rotation", "crossfire", "echelon", "pulse", "escort",
	"tempo", "attack_distance", "withdrawal_hull", "threat_priority"]
const DEFAULTS := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.24, 0.0]


static func select(own: Dictionary, rival: Dictionary, genes: Array, start: int, previous: int) -> int:
	var specialist: bool = own.drills + own.boarders + own.carriers + own.emp > 0
	var scores := [0.25, 0.12 + (1.0 - own.ranged) * 0.40 - rival.blocked * 0.7,
		0.04 + rival.blocked * 0.68 + rival.ranged * 0.26,
		0.02 + rival.hazard * 0.38 + rival.blocked * 0.14,
		-0.18 + float(own.wounded) / own.size * 1.40,
		0.02 + rival.blocked * 0.30 + rival.ranged * 0.22,
		0.06 + own.ranged * 0.55,
		0.10 + own.ion * 0.38 + own.radiation * 0.10,
		0.34 if specialist else -INF]
	var choice := Pattern.STANDARD
	var best: float = scores[0]
	for pattern in range(1, scores.size()):
		var score: float = scores[pattern] + genes[start + pattern - 1] + (0.12 if pattern == previous else 0.0)
		if score > best:
			choice = pattern
			best = score
	return choice


static func position(pattern: int, base: Vector2, axis: Vector2, slot: int, size: int,
		reach: float, hull: float, specialist: bool, ranged: bool, beat: int) -> Vector2:
	var lane := axis.orthogonal()
	var wing := -1.0 if slot % 2 == 0 else 1.0
	var rank := float(slot / 2)
	match pattern:
		Pattern.WEDGE:
			return base + axis * (74.0 if slot == 0 else -35.0 - rank * 22.0) - lane * wing * 30.0
		Pattern.PINCER:
			return base + lane * wing * (100.0 + rank * 24.0) + axis * 48.0
		Pattern.COLUMN:
			return base - lane * wing * (66.0 + rank * 38.0) - axis * (slot * 42.0)
		Pattern.ROTATION:
			var front := (slot + beat) % size < ceili(size * 0.5) and hull >= 0.44
			return base + axis * (58.0 if front else -92.0)
		Pattern.CROSSFIRE:
			return base + lane * wing * 162.0 - axis * (15.0 if ranged else -65.0)
		Pattern.ECHELON:
			return base - axis * (reach * 0.18 if ranged else -45.0) + lane * wing * 32.0
		Pattern.PULSE:
			return base + axis * (88.0 if (beat + slot % 2) % 2 == 0 else -85.0)
		Pattern.ESCORT:
			return base + axis * (44.0 if specialist else 12.0) - lane * wing * (66.0 if specialist else 5.0)
		_:
			return base
