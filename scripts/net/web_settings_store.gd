class_name WebSettingsStore
extends RefCounted

## Хранит настройки лобби по каналу в localStorage браузера.
## Работает только в Web-сборке; на десктопе и в оффлайн-режиме ничего не делает.

const KEY_PREFIX := "tcc.settings."
const SETTINGS_KEYS := [
	"turn_seconds",
	"shop_size",
	"starting_coins",
	"turn_order_mode",
	"first_round_mode",
	"afk_mode",
	"team_mode",
	"disabled_booster_ids",
]


## Возвращает сохранённые настройки канала или пустой словарь.
static func load_channel(channel: String) -> Dictionary:
	if not _is_web() or channel.is_empty():
		return {}
	var raw := _eval(
		"(function(){try{var v=window.localStorage.getItem(%s);return v===null?'':v;}catch(e){return '';}})()"
		% JSON.stringify(KEY_PREFIX + channel)
	)
	if raw.is_empty():
		return {}
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var result := {}
	for key in SETTINGS_KEYS:
		if parsed.has(key):
			result[key] = parsed[key]
	return result


## Сохраняет настройки канала; поля вне SETTINGS_KEYS отбрасываются.
static func save_channel(channel: String, settings: Dictionary) -> void:
	if not _is_web() or channel.is_empty():
		return
	var payload := {}
	for key in SETTINGS_KEYS:
		if settings.has(key):
			payload[key] = settings[key]
	if payload.is_empty():
		return
	_eval(
		"(function(){try{window.localStorage.setItem(%s,%s);return '1';}catch(e){return '';}})()"
		% [JSON.stringify(KEY_PREFIX + channel), JSON.stringify(JSON.stringify(payload))]
	)


static func _is_web() -> bool:
	return OS.has_feature("web")


static func _eval(code: String) -> String:
	var result = JavaScriptBridge.eval(code, true)
	if result == null:
		return ""
	return str(result)
