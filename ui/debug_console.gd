extends PanelContainer

const Voyage = preload("res://flight/voyage_state.gd")
const PRESETS := {
	"travel": [0, [0, 1, 2, 8]],
	"boarding": [12, [0, 3, 4, 4, 5, 6]],
	"combat": [29, [0, 1, 3, 7, 8]],
}
const EDITABLE := {
	"world": ["credits", "elapsed", "beacon_calls", "reputation", "visited", "surveys", "fleet", "defenses", "delivery", "contracts"],
	"adventure": ["credits", "parts"],
	"economy": ["metal_samples", "cargo", "shares", "companies", "shipments"],
	"politics": ["relations", "mobilization", "innovations", "losses", "modifiers", "campaigns"],
	"quest": ["stage", "milestone", "breakthrough_day", "beneficiary", "lab", "supply_sector"],
	"ship": ["fuel", "heading", "velocity", "angular_velocity", "ship_position", "simulation_speed"],
	"body": ["mass_scale", "thrust_scale", "turn_scale"],
	"power": ["energy"],
	"shield": ["charge", "delay", "emp_time", "online", "collapsed"],
	"crew": ["health", "rank", "title"],
	"sector": ["name", "station", "tier", "hazard", "capital"],
}

var voyage: Voyage
var _lines: RichTextLabel
var _entry: LineEdit
var _paused_before := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layout := VBoxContainer.new()
	add_child(layout)
	var heading := Label.new()
	heading.text = "Дебаг-консоль"
	layout.add_child(heading)
	_lines = RichTextLabel.new()
	_lines.custom_minimum_size = Vector2(780, 330)
	_lines.scroll_following = true
	_lines.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_lines)
	_entry = LineEdit.new()
	_entry.placeholder_text = "Команда · help"
	_entry.text_submitted.connect(_submitted)
	layout.add_child(_entry)
	_print(execute("help"))
	hide()


func toggle() -> void:
	if visible:
		hide()
		get_tree().paused = _paused_before
	else:
		_paused_before = get_tree().paused
		get_tree().paused = true
		show()
		_entry.grab_focus()


func _print(value: String) -> void:
	_lines.add_text(value + "\n")


func _submitted(line: String) -> void:
	_entry.clear()
	_print("> " + line)
	_print(execute(line.strip_edges()))


func execute(line: String) -> String:
	var args := line.split(" ", false, 4)
	if args.is_empty():
		return ""
	var world := voyage.galaxy
	match args[0]:
		"help":
			return "weapons · weapon ID · refit thrusters|reactor|shield LEVEL · crew · hire ROLE [RANK] · remove INDEX · preset travel|boarding|combat\n" + \
				"god on|off · infinite fuel|energy|shield on|off\n" + \
				"empires · relation A B [VALUE] · owner SYSTEM EMPIRE · innovation EMPIRE on|off · days N · save\n" + \
				"get PATH · set PATH JSON · пути: world, adventure, economy, politics, quest, sector/ID, crew/ID, ship, body, power, shield"
		"god":
			if args.size() != 2 or args[1] not in ["on", "off"]:
				return "god on|off"
			voyage.debug_ship_mode("god", args[1] == "on")
			return "Неуязвимость · %s" % ("вкл" if voyage.debug_invulnerable else "выкл")
		"infinite":
			var labels := {"fuel": "Бесконечное топливо", "energy": "Бесконечная энергия", "shield": "Бесконечный щит"}
			if args.size() != 3 or not labels.has(args[1]) or args[2] not in ["on", "off"]:
				return "infinite fuel|energy|shield on|off"
			voyage.debug_ship_mode(args[1], args[2] == "on")
			return "%s · %s" % [labels[args[1]], "вкл" if args[2] == "on" else "выкл"]
		"weapons":
			var rows := PackedStringArray()
			for index in Voyage.TEST_WEAPONS.size():
				rows.append("%d %s" % [index, Voyage.TEST_WEAPONS[index].title])
			rows.append("archo Архолазер · innovation Импульсный лазер")
			return "\n".join(rows)
		"weapon":
			return _weapon(args[1]) if args.size() == 2 else "weapon ID"
		"refit":
			if args.size() != 3 or not _index(args[2], 3) or not voyage.debug_refit(args[1], args[2].to_int()):
				return "refit thrusters|reactor|shield LEVEL · уровень от 0 до 2"
			return _changed("Модуль установлен.")
		"crew":
			var entries := PackedStringArray()
			for index in Voyage.DeckSimulation.SPECIALTIES.size():
				entries.append("%d %s" % [index, Voyage.DeckSimulation.SPECIALTIES[index].role])
			entries.append("Экипаж:")
			for index in voyage.deck.crew.size():
				var member := voyage.deck.crew[index]
				entries.append("%d %s · %.1f/%d" % [index, member.title, member.health, member.max_health])
			return "\n".join(entries)
		"hire":
			if args.size() not in [2, 3] or not args[1].is_valid_int() or (args.size() == 3 and not args[2].is_valid_int()):
				return "hire ROLE [RANK]"
			var role := args[1].to_int()
			if role < 0 or role >= Voyage.DeckSimulation.SPECIALTIES.size():
				return "Неизвестная профессия."
			if not voyage.deck.hire_member(Voyage.DeckSimulation.SPECIALTIES[role].role, role, args[2].to_int() if args.size() == 3 else 0):
				return "Нет свободного места для найма."
			return _changed("Член экипажа добавлен.")
		"remove":
			if args.size() != 2 or not _index(args[1], voyage.deck.crew.size()):
				return "remove INDEX"
			voyage.deck.remove_member(voyage.deck.crew[args[1].to_int()])
			return _changed("Член экипажа удалён.")
		"preset":
			if args.size() != 2 or not PRESETS.has(args[1]):
				return "preset travel|boarding|combat"
			var preset: Array = PRESETS[args[1]]
			var previous := voyage.deck.crew_checkpoint()
			for member in voyage.deck.crew.duplicate():
				voyage.deck.remove_member(member)
			for role: int in preset[1]:
				if not voyage.deck.hire_member(Voyage.DeckSimulation.SPECIALTIES[role].role, role, 1):
					for member in voyage.deck.crew.duplicate():
						voyage.deck.remove_member(member)
					voyage.deck.restore_roster(previous, true)
					return "На палубе не хватило мест для состава."
			return _weapon(str(preset[0]))
		"empires":
			if world == null:
				return "Откройте галактическую партию."
			var rows := PackedStringArray()
			for index in world.empire_count:
				rows.append("%d %s" % [index, world.EMPIRES[index]])
			return "\n".join(rows)
		"relation":
			if world == null or args.size() not in [3, 4] or not _index(args[1], world.empire_count) or not _index(args[2], world.empire_count):
				return "relation A B [VALUE] · требуется галактика"
			var first := args[1].to_int()
			var second := args[2].to_int()
			if first == second:
				return "Укажите две разные державы."
			if args.size() == 4:
				if not args[3].is_valid_int() or absi(args[3].to_int()) > 100:
					return "Отношения должны лежать в диапазоне от −100 до 100."
				world.politics.change_relation(first, second, args[3].to_int() - world.politics.relation(first, second))
				_changed("")
			return "%s / %s: %d" % [world.EMPIRES[first], world.EMPIRES[second], world.politics.relation(first, second)]
		"owner":
			if world == null or args.size() != 3 or not _index(args[1], world.systems.size()) or not args[2].is_valid_int():
				return "owner SYSTEM EMPIRE · требуется галактика"
			var owner := args[2].to_int()
			if owner < -1 or owner >= world.empire_count:
				return "Укажите державу или −1 для независимости."
			world.change_control(args[1].to_int(), owner, "Правка отладки", true)
			voyage.debug_refresh_sector()
			return _changed("Владелец системы изменён.")
		"days":
			if world == null or args.size() != 2 or not args[1].is_valid_int() or args[1].to_int() not in range(1, 121):
				return "days N · от 1 до 120 · требуется галактика"
			if not voyage.galaxy_save_blocker().is_empty():
				return voyage.galaxy_save_blocker()
			for day in args[1].to_int():
				world.advance_day(voyage.current_system)
			voyage.debug_refresh_sector()
			return _changed("Текущий день: %d" % world.day)
		"innovation":
			if world == null or args.size() != 3 or not _index(args[1], world.empire_count) or args[2] not in ["on", "off"]:
				return "innovation EMPIRE on|off · требуется галактика"
			var owner := args[1].to_int()
			if args[2] == "on":
				world.politics.unlock_innovation(world, owner)
			else:
				world.politics.innovations.erase(owner)
			voyage.debug_refresh_sector()
			return _changed("Статус технологического прорыва обновлён.")
		"save":
			var result := voyage.debug_save()
			return "Состояние сохранено." if result == OK else "Сохранение недоступно · %s" % error_string(result)
		"get":
			return _inspect(args[1]) if args.size() == 2 else "get PATH"
		"set":
			var tokens := line.split(" ", false, 2)
			return _inspect(tokens[1], tokens[2]) if tokens.size() == 3 else "set PATH JSON"
	return "Неизвестная команда. Введите help."


func _index(value: String, size: int) -> bool:
	return value.is_valid_int() and value.to_int() >= 0 and value.to_int() < size


func _changed(message: String) -> String:
	voyage.debug_dirty = true
	voyage.changed.emit()
	return message


func _weapon(argument: String) -> String:
	if not _index(argument, Voyage.TEST_WEAPONS.size()) and argument not in ["archo", "innovation"]:
		return "Неизвестное орудие. Список: weapons."
	voyage.debug_equip(argument)
	return _changed("Установлено: %s" % voyage.weapon.title)


func _root(parts: PackedStringArray) -> Variant:
	var world := voyage.galaxy
	match parts[0]:
		"ship": return voyage
		"body": return voyage.body
		"power": return voyage.deck.power
		"shield": return voyage.body.shield
		"world": return world
		"adventure": return voyage.adventure
		"economy": return world.economy if world != null else null
		"politics": return world.politics if world != null else null
		"quest": return world.derelict if world != null else null
		"sector":
			if world != null and parts.size() > 1 and _index(parts[1], world.systems.size()):
				return world.systems[parts[1].to_int()]
		"crew":
			if parts.size() > 1 and _index(parts[1], voyage.deck.crew.size()):
				return voyage.deck.crew[parts[1].to_int()]
	return null


func _inspect(path: String, raw := "") -> String:
	var parts := path.split("/", false)
	if parts.is_empty():
		return "Укажите путь."
	var current: Variant = _root(parts)
	if current == null:
		return "Раздел недоступен."
	var offset := 2 if parts[0] in ["sector", "crew"] else 1
	var field := parts[offset] if parts.size() > offset else ""
	if field.is_empty():
		if current is Dictionary:
			return var_to_str(current)
		if current.has_method("checkpoint"):
			return var_to_str(current.checkpoint())
		var names := PackedStringArray()
		for item in current.get_property_list():
			if item.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				names.append(item.name)
		return "Свойства: " + ", ".join(names)
	var parent: Variant = current
	var key: Variant = field
	for index in range(offset, parts.size()):
		key = parts[index]
		if parent is Dictionary and not parent.has(key) and String(key).is_valid_int():
			key = String(key).to_int()
		elif parent is Array or parent is PackedInt32Array or parent is PackedFloat32Array:
			if not _index(String(key), parent.size()):
				return "Индекс вне диапазона."
			key = String(key).to_int()
		if parent is Object:
			var property_name := String(key)
			if not parent.get_property_list().any(func(item: Dictionary) -> bool:
				return item.name == property_name and item.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				return "Неизвестное свойство."
			current = parent.get(key)
		elif parent is Dictionary:
			if not parent.has(key):
				return "Ключ отсутствует."
			current = parent[key]
		elif parent is Array or parent is PackedInt32Array or parent is PackedFloat32Array:
			current = parent[key]
		else:
			return "Дальнейший путь отсутствует."
		if index < parts.size() - 1:
			parent = current
	if raw.is_empty():
		return var_to_str(current)
	if field not in EDITABLE.get(parts[0], []):
		return "Это свойство меняется через команду раздела или доступно для чтения."
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return "Некорректное значение JSON."
	var value: Variant = _validated(parts[0], field, current, parser.data)
	if value == null:
		return "Значение вне диапазона или несовместимо с типом свойства."
	if parent is Object:
		parent.set(key, value)
	else:
		parent[key] = value
	if parts[0] == "sector" or parts[0] == "politics":
		voyage.debug_refresh_sector()
	return _changed(path + " = " + var_to_str(value))


func _validated(root: String, field: String, current: Variant, value: Variant) -> Variant:
	match typeof(current):
		TYPE_INT, TYPE_FLOAT:
			if not (value is float or value is int) or not is_finite(float(value)) or absf(float(value)) > 100000000.0:
				return null
			var minimum := 0.0
			var maximum := 100000000.0
			match field:
				"energy": maximum = voyage.deck.power.CAPACITY
				"charge": maximum = voyage.body.shield.capacity
				"fuel": maximum = voyage.fuel_capacity()
				"health": maximum = 100.0 if root == "crew" else 1.0
				"tier", "rank": maximum = 2.0
				"hazard": maximum = Voyage.Galaxy.HAZARDS.size() - 1
				"stage": maximum = Voyage.Galaxy.CloakedDerelict.Stage.size() - 1
				"lab", "supply_sector":
					minimum = -1.0
					maximum = voyage.galaxy.systems.size() - 1
				"beneficiary":
					minimum = -1.0
					maximum = voyage.galaxy.empire_count - 1
				"heading", "angular_velocity", "reputation", "relations": minimum = -100.0
				"mass_scale", "thrust_scale", "turn_scale", "simulation_speed":
					minimum = 0.01
					maximum = 20.0
			if float(value) < minimum or float(value) > maximum or (current is int and float(value) != floorf(value)):
				return null
			return int(value) if current is int else float(value)
		TYPE_BOOL, TYPE_STRING:
			return value if typeof(value) == typeof(current) else null
		TYPE_VECTOR2:
			if value is Array and value.size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int):
				var vector := Vector2(value[0], value[1])
				return vector if vector.is_finite() and vector.length() <= 10000000 else null
	return null
