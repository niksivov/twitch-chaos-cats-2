extends Node

## Язык интерфейса на этом устройстве: autoload `LocaleState`.
## При первом запуске берётся из языка браузера/системы (русский → RU,
## остальные → EN) и запоминается в user://locale.cfg. Сервер язык не хранит:
## у каждого зрителя свой переключатель на главном экране.

signal locale_changed(locale: String)

const CONFIG_PATH := "user://locale.cfg"
const CONFIG_SECTION := "locale"
const CONFIG_KEY := "language"
const SUPPORTED_LOCALES: Array[String] = ["ru", "en"]
const DEFAULT_LOCALE := "ru"

var locale := DEFAULT_LOCALE


func _ready() -> void:
	var saved := _load_saved_locale()
	if saved.is_empty():
		saved = _detect_system_locale()
	apply_locale(saved, false)


## Переключает язык и сохраняет выбор на устройстве.
func apply_locale(code: String, save := true) -> void:
	var normalized := code.to_lower()
	if not SUPPORTED_LOCALES.has(normalized):
		normalized = DEFAULT_LOCALE
	if normalized == locale and TranslationServer.get_locale() == normalized:
		if save:
			_save_locale()
		return
	locale = normalized
	TranslationServer.set_locale(normalized)
	if save:
		_save_locale()
	locale_changed.emit(normalized)


func _load_saved_locale() -> String:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return ""
	var value := str(config.get_value(CONFIG_SECTION, CONFIG_KEY, "")).to_lower()
	return value if SUPPORTED_LOCALES.has(value) else ""


func _detect_system_locale() -> String:
	return "ru" if OS.get_locale_language().to_lower() == "ru" else "en"


func _save_locale() -> void:
	var config := ConfigFile.new()
	config.set_value(CONFIG_SECTION, CONFIG_KEY, locale)
	config.save(CONFIG_PATH)
