class_name PasteLineEdit
extends LineEdit

## Поле ввода с вставкой по Ctrl+V/Cmd+V независимо от раскладки:
## встроенный LineEdit ищет клавишу по символьному коду, поэтому
## в русской раскладке Ctrl+V не срабатывает.

var _web_paste_pending := false
var _web_paste_callback: Variant = null


func _ready() -> void:
	if _is_web():
		_web_paste_callback = JavaScriptBridge.create_callback(_on_web_clipboard_read)


func _exit_tree() -> void:
	if _web_paste_callback == null:
		return
	var window: Variant = JavaScriptBridge.get_interface("window")
	if window != null:
		window.__tccClipboardResult = null
	_web_paste_callback = null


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
	accept_event()
	if _is_web():
		_request_web_paste()
		return
	_insert_paste_text(DisplayServer.clipboard_get())


## В Web DisplayServer.clipboard_get() возвращает устаревший кеш, а
## браузерный Clipboard API читает буфер асинхронно. Ждём ответ через
## мост из web/shell.html и только потом вставляем текст.
func _request_web_paste() -> void:
	if _web_paste_pending or _web_paste_callback == null:
		return
	var window: Variant = JavaScriptBridge.get_interface("window")
	if window == null:
		_insert_paste_text(DisplayServer.clipboard_get())
		return
	_web_paste_pending = true
	window.__tccClipboardResult = _web_paste_callback
	window.__tccReadClipboard()


func _on_web_clipboard_read(args: Array) -> void:
	_web_paste_pending = false
	var clip_text: Variant = null
	if not args.is_empty():
		clip_text = args[0]
	if not is_inside_tree() or get_viewport().gui_get_focus_owner() != self:
		return
	if clip_text == null:
		# Браузер не дал доступ к буферу (например, страница открыта по http).
		_insert_paste_text(DisplayServer.clipboard_get())
		return
	_insert_paste_text(str(clip_text))


func _insert_paste_text(raw_text: String) -> void:
	var pasted := _prepare_paste(raw_text)
	pasted = pasted.replace("\r", "").replace("\n", "").replace("\t", "").strip_edges()
	if pasted.is_empty():
		return
	if max_length > 0:
		var room := max_length - (text.length() - get_selected_text().length())
		if room <= 0:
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


static func _is_web() -> bool:
	return OS.has_feature("web")


## Наследники могут привести вставляемый текст к нужному виду.
func _prepare_paste(text: String) -> String:
	return text
