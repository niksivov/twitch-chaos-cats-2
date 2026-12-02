class_name PasteLineEdit
extends LineEdit

## Поле ввода с вставкой по Ctrl+V/Cmd+V независимо от раскладки:
## встроенный LineEdit ищет клавишу по символьному коду, поэтому
## в русской раскладке Ctrl+V не срабатывает.


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if not editable or not shortcut_keys_enabled:
		return
	var paste_modifier := key.ctrl_pressed or key.meta_pressed
	var paste_key := key.physical_keycode == KEY_V or key.keycode == KEY_V
	if not paste_modifier or not paste_key:
		return
	var pasted := _prepare_paste(DisplayServer.clipboard_get())
	pasted = pasted.replace("\r", "").replace("\n", "").replace("\t", "").strip_edges()
	if pasted.is_empty():
		accept_event()
		return
	if max_length > 0:
		var room := max_length - (text.length() - get_selected_text().length())
		if room <= 0:
			accept_event()
			return
		pasted = pasted.substr(0, room)
	# delete_text заменяет выделение и планирует сигнал text_changed,
	# чтобы фильтры полей (цифры, канал) сработали после вставки.
	if has_selection():
		delete_text(get_selection_from_column(), get_selection_to_column())
		deselect()
	else:
		delete_text(caret_column, caret_column)
	insert_text_at_caret(pasted)
	accept_event()


## Наследники могут привести вставляемый текст к нужному виду.
func _prepare_paste(text: String) -> String:
	return text
