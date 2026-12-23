extends VBoxContainer

const Voyage = preload("res://flight/voyage_state.gd")
const Story = Voyage.Galaxy.CloakedDerelict
const Deck = preload("res://deck/deck_simulation.gd")
const TeamPicker = preload("res://ui/away_team_picker.gd")


var _voyage: Voyage
var _story: Story
var _text: Label
var _actions: VBoxContainer


func _ready() -> void:
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_text)
	_actions = VBoxContainer.new()
	add_child(_actions)


func open(voyage: Voyage) -> void:
	_voyage = voyage
	_story = voyage.galaxy.derelict
	_contact()


func _show_page(content: String) -> void:
	_text.text = content
	for control in _actions.get_children():
		_actions.remove_child(control)
		control.queue_free()


func _contact() -> void:
	_voyage.recall_away_team()
	_show_page(Story.INTRO)
	_button("Выйти на связь", func() -> void:
		_text.text = Story.INTRO + "\n\nНи голосовой канал, ни аварийная частота не отвечают.")
	_button("Высадка", _select_team)
	_button("Уничтожить корабль", func() -> void:
		if _voyage.destroy_derelict():
			_show_page(Story.SALVAGE))


func _select_team() -> void:
	_show_page("Выберите членов экипажа для выхода в скафандрах.")
	var picker := TeamPicker.new()
	_actions.add_child(picker)
	var launch := _button("Отправить группу", func() -> void:
		if _voyage.board_derelict(picker.selected_members()):
			_aboard())
	picker.selection_changed.connect(func() -> void: launch.disabled = picker.selected_members().is_empty())
	picker.set_roster(_voyage.deck.crew)
	_button("Назад", _contact)


func _aboard() -> void:
	var names := PackedStringArray()
	for member in _voyage.away_team:
		names.append("%s (%s)" % [member.title, member.role])
	var content := "%s\n\nНа борту: %s." % [Story.BOARDING, ", ".join(names)]
	if _story.evacuation_found:
		content += "\n\n" + Story.CLUES
	_show_page(content)
	if not _story.evacuation_found:
		_button("Осмотреть следы экипажа", func() -> void:
			_voyage.inspect_derelict()
			_aboard())
	_button("Осмотреть крепление оружия", _choose_operator)
	_button("Вернуться на свой корабль", _contact)


func _choose_operator() -> void:
	_show_page("Установка повреждена. По креплениям проходит контур защиты от захвата. При ошибке корабль детонирует, и вся высадившаяся группа погибнет. Кто будет снимать оружие?")
	var operators := OptionButton.new()
	_actions.add_child(operators)
	for member in _voyage.away_team:
		var chance := 100 if member.specialty == Deck.ENGINEER else 50
		operators.add_item("%s · %s · %d%%" % [member.title, member.role, chance])
		if member.specialty == Deck.ENGINEER:
			operators.select(operators.item_count - 1)
	_button("Снять оружие", func() -> void:
		var outcome := _voyage.remove_derelict_weapon(_voyage.away_team[operators.selected])
		if not outcome.is_empty():
			_show_page(outcome))
	_button("Назад", _aboard)


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 33.0
	button.pressed.connect(action)
	_actions.add_child(button)
	return button
