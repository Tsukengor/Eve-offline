extends RefCounted

const CATALOG := "res://flight/content/expeditions.json"
# Slots written by saves from before expeditions were stored by ID.
const LEGACY_ORDER := ["quarantine", "archive", "voice", "device", "reserve", "outpost_signal", "observatory"]

static var _catalog: Array = []
static var _sprites: Dictionary[String, Texture2D] = {}
var sites := PackedInt32Array()
var labs := PackedInt32Array()
var discovered := PackedInt32Array()
var results: Dictionary[int, int] = {}
var flags := {}
var research: Dictionary[String, String] = {}
var restored: bool:
	get: return flags.has("relic_armory")


func _init() -> void:
	if _catalog.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if parsed is Array:
			_catalog = parsed
		else:
			push_error("Cannot read expedition catalog: " + CATALOG)


func definition(index: int) -> Dictionary:
	return _catalog[index] if index >= 0 and index < _catalog.size() else {}


func title(index: int) -> String:
	return definition(index).get("title", "")


func sprite(index: int, fallback: Texture2D) -> Texture2D:
	var path: String = definition(index).get("sprite", "")
	if path.is_empty():
		return fallback
	if not _sprites.has(path):
		_sprites[path] = load(path) as Texture2D
	return _sprites[path] if _sprites[path] != null else fallback


func index_of(id: String) -> int:
	for index in _catalog.size():
		if _catalog[index].id == id:
			return index
	return -1


func generate(systems: Array[Dictionary], seed_text: String) -> void:
	sites.clear()
	labs.clear()
	discovered.clear()
	results.clear()
	flags.clear()
	research.clear()
	_fill_sites(systems, seed_text)
	var stations := _rank_systems(systems, false)
	labs.append(0)
	if not stations.is_empty():
		labs.append(stations[mini(4, stations.size() - 1)])
	_add_state_labs(systems)


func _add_state_labs(systems: Array[Dictionary]) -> void:
	var represented := {}
	for index in labs:
		if index >= 0 and index < systems.size():
			represented[systems[index].owner] = true
	var candidates := {}
	for index in _rank_systems(systems, false):
		var star := systems[index]
		var owner: int = star.owner
		if owner < 0 or represented.has(owner):
			continue
		if not candidates.has(owner) or (systems[candidates[owner]].capital and not star.capital):
			candidates[owner] = index
	for index in candidates.values():
		labs.append(index)


func _rank_systems(systems: Array[Dictionary], empty: bool) -> Array[int]:
	var ranked: Array[int] = []
	for index in range(1, systems.size()):
		if systems[index].station.is_empty() == empty:
			ranked.append(index)
	var origin: Vector2 = systems[0].map
	ranked.sort_custom(func(a: int, b: int) -> bool:
		return origin.distance_squared_to(systems[a].map) < origin.distance_squared_to(systems[b].map))
	return ranked


func _fill_sites(systems: Array[Dictionary], seed_text: String) -> void:
	var candidates := _rank_systems(systems, true)
	candidates.append_array(_rank_systems(systems, false))
	sites.resize(_catalog.size())
	for index in _catalog.size():
		if sites[index] > 0:
			continue
		var legacy_index := LEGACY_ORDER.find(_catalog[index].id)
		var slot := legacy_index if legacy_index >= 0 else index
		var preferred := slot * 2 + posmod(hash([seed_text, slot, "expedition"]), 2)
		if preferred < candidates.size() and candidates[preferred] not in sites:
			sites[index] = candidates[preferred]
		else:
			sites[index] = -1
			for candidate in candidates:
				if candidate not in sites:
					sites[index] = candidate
					break


func discover(system: int) -> void:
	var site := sites.find(system)
	if site >= 0 and site not in discovered:
		discovered.append(site)


func completed(id: String) -> bool:
	return results.has(index_of(id))


func choice_available(site: int, option: Dictionary) -> bool:
	var after: String = option.get("after", "")
	if after.is_empty():
		return not results.has(site)
	var effect: Dictionary = option.get("effects", {})
	return completed(after) and not flags.has(effect.get("flag", ""))


func checkpoint() -> Dictionary:
	var placement := {}
	var progress := {}
	var known: Array[String] = []
	for index in _catalog.size():
		var id: String = _catalog[index].id
		placement[id] = sites[index]
		if results.has(index):
			progress[id] = results[index]
		if index in discovered:
			known.append(id)
	return {"placement": placement, "progress": progress, "known": known,
		"labs": labs, "flags": flags, "research": research}


func restore(saved: Dictionary, systems: Array[Dictionary], seed_text: String) -> void:
	sites.clear()
	results.clear()
	discovered.clear()
	flags = saved.get("flags", {}).duplicate()
	research.assign(saved.get("research", {}))
	labs = saved.labs
	var legacy_sites: PackedInt32Array = saved.get("sites", PackedInt32Array())
	var legacy_results: Dictionary = saved.get("results", {})
	for index in _catalog.size():
		var id: String = _catalog[index].id
		var slot := LEGACY_ORDER.find(id)
		var legacy_position := legacy_sites[slot] if slot >= 0 and slot < legacy_sites.size() else -1
		sites.append(saved.get("placement", {}).get(id, legacy_position))
		var result: int = saved.get("progress", {}).get(id, legacy_results.get(slot, -1))
		if result >= 0 and result < _catalog[index].choices.size():
			results[index] = result
		if id in saved.get("known", []) or slot in saved.get("discovered", PackedInt32Array()):
			discovered.append(index)
	if saved.get("restored", false):
		flags["relic_armory"] = true
	_fill_sites(systems, seed_text)
	_add_state_labs(systems)
