extends PasteLineEdit

## Поле стартового количества монет: только цифры и диапазон 0–27.

const DEFAULT_COINS := 7
const MIN_COINS := 0
const MAX_COINS := 27


func _ready() -> void:
	text_changed.connect(_on_text_changed)
	focus_exited.connect(_on_focus_exited)


func _on_text_changed(new_text: String) -> void:
	var filtered := ""
	for ch in new_text:
		if ch >= "0" and ch <= "9":
			filtered += ch
	if filtered.length() > 2:
		filtered = filtered.substr(0, 2)
	if filtered != new_text:
		var caret := caret_column
		text = filtered
		caret_column = mini(caret, text.length())


func _on_focus_exited() -> void:
	if text.is_empty():
		text = str(DEFAULT_COINS)
		return
	text = str(clampi(int(text), MIN_COINS, MAX_COINS))
