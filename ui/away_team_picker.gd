extends VBoxContainer

signal selection_changed

const Deck = preload("res://deck/deck_simulation.gd")

var _members: Array[Deck.CrewMember] = []
var _choices: Array[CheckBox] = []


func set_roster(roster: Array[Deck.CrewMember]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_members.clear()
	_choices.clear()
	for member in roster:
		if member.health <= 0.0:
			continue
		var choice := CheckBox.new()
		choice.text = "%s · %s" % [member.title, member.role]
		choice.toggled.connect(func(_selected: bool) -> void: selection_changed.emit())
		add_child(choice)
		_members.append(member)
		_choices.append(choice)
	if _members.is_empty():
		var empty := Label.new()
		empty.text = "На борту нет экипажа, способного высадиться."
		add_child(empty)
	selection_changed.emit()


func selected_members() -> Array[Deck.CrewMember]:
	var result: Array[Deck.CrewMember] = []
	for index in _members.size():
		if _choices[index].button_pressed and _members[index].health > 0.0:
			result.append(_members[index])
	return result
