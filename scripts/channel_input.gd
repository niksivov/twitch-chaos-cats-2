extends PasteLineEdit

## Поле канала Twitch: вставка сразу нормализуется, поэтому ссылка
## twitch.tv/... не обрезается ограничением длины поля.


func _prepare_paste(text: String) -> String:
	var cleaned := text.replace("\r", "").replace("\n", "").replace("\t", "")
	return NetProtocol.normalize_channel(cleaned)
