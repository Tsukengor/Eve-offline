extends RefCounted

const Galaxy = preload("res://flight/galaxy.gd")


static func confirm_removal(parent: Node, saved: Dictionary, refresh: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.title = "Удалить сохранение"
	dialog.dialog_text = "Удалить этот слот?\n\n%s" % Galaxy.slot_label(saved)
	dialog.ok_button_text = "Удалить"
	dialog.cancel_button_text = "Отмена"
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.canceled.connect(func() -> void:
		dialog.hide()
		dialog.queue_free())
	dialog.confirmed.connect(func() -> void:
		dialog.hide()
		var result := Galaxy.remove_slot(saved)
		dialog.queue_free()
		refresh.call()
		if result != OK:
			_show_removal_error(parent, result))
	parent.add_child(dialog)
	dialog.popup_centered(Vector2i(530, 180))
	dialog.get_cancel_button().grab_focus()


static func _show_removal_error(parent: Node, error: Error) -> void:
	var dialog := AcceptDialog.new()
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.title = "Удалить сохранение"
	dialog.dialog_text = "Слот изменился. Выберите его заново." if error == ERR_BUSY else "Не удалось удалить сохранение."
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(func() -> void:
		dialog.hide()
		dialog.queue_free())
	parent.add_child(dialog)
	dialog.popup_centered()
