extends RefCounted

enum Stage { UNKNOWN, INVESTIGATING, DELIVER_WEAPON, DIAGNOSIS, DESTROYED, DETONATED }

const TITLE := "Корабль-призрак"
const INTRO := "По курсу то появляется, то исчезает остов небольшого корабля. Маскировка работает рывками. На корпусе нет опознавательных знаков."
const BOARDING := "Группа в скафандрах проникает внутрь. Корпус цел, но корабельные системы обесточены. Назначение судна неясно. На одной из внешних опор закреплено незнакомое оружие."
const CLUES := "Пустые гнёзда спасательных капсул и метки аварийного вскрытия показывают, что экипаж эвакуировался. Оружейная установка осталась на борту."
const SECURED := "Группа возвращается с повреждённым оружием. Для диагностики его нужно доставить к учёным на станцию."
const DETONATION := "Сработала защита от захвата. Остов и оружие уничтожены. Вся группа погибла. Корабль игрока остался цел."
const SALVAGE := "Корабль уничтожен. Из обломков извлечены образцы редких металлов. Их можно продать на станции."
const DIAGNOSIS := "Диагностика начата"
const SAMPLES := 3
const CONTACT_RANGE := 145.0
const CLOAK_PERIOD := 4.8

var system := -1
var stage := Stage.UNKNOWN
var evacuation_found := false


func place(systems: Array[Dictionary], expedition_sites: PackedInt32Array, seed_text: String) -> void:
	var candidates: Array[int] = []
	for index in range(1, systems.size()):
		if systems[index].station.is_empty() and index not in expedition_sites:
			candidates.append(index)
	if not candidates.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_text, "cloaked_derelict"])
		system = candidates[rng.randi_range(0, candidates.size() - 1)]


func present_in(sector: int) -> bool:
	return system >= 0 and system == sector and stage in [Stage.UNKNOWN, Stage.INVESTIGATING]


func finished() -> bool:
	return stage in [Stage.DESTROYED, Stage.DETONATED]


func summary() -> String:
	match stage:
		Stage.INVESTIGATING:
			return "Экипаж эвакуировался. Оружейная установка всё ещё на борту." if evacuation_found else "Обследуйте корабль."
		Stage.DELIVER_WEAPON:
			return "Доставьте повреждённое оружие учёным на станцию."
		Stage.DIAGNOSIS:
			return DIAGNOSIS
		Stage.DESTROYED:
			return "Корабль уничтожен. Образцы редких металлов собраны."
		Stage.DETONATED:
			return "Сработала защита от захвата. Высадившаяся группа погибла."
	return ""


func checkpoint() -> Dictionary:
	return {"system": system, "stage": stage, "evacuation_found": evacuation_found}


func restore(saved: Dictionary) -> void:
	system = int(saved.system)
	stage = int(saved.stage) as Stage
	evacuation_found = saved.get("evacuation_found", false)
