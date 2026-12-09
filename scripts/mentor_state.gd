extends Node

## Локальное состояние режима наставника: включён ли он и какие шаги
## уже показывались. Настройка хранится на устройстве и на сервер не уходит.

signal enabled_changed(value: bool)

const CONFIG_PATH := "user://mentor_state.cfg"

const STEP_LOBBY_INTRO := "lobby_intro"
const STEP_LOBBY_FIRST_JOIN := "lobby_first_join"
const STEP_LOBBY_READY := "lobby_ready"
const STEP_GAME_FIRST_TURN := "game_first_turn"
const STEP_GAME_FIRST_PURCHASE := "game_first_purchase"
const STEP_GAME_FIRST_BOOSTER_INFO := "game_first_booster_info"
const STEP_GAME_FIRST_TIMEOUT := "game_first_timeout"
const STEP_GAME_FIRST_SCORING := "game_first_scoring"
const STEP_GAME_FIRST_ROUND_RESULTS := "game_first_round_results"

var enabled := true

var _seen: Dictionary = {}


func _ready() -> void:
	_load()


## Показывать ли ещё этот шаг. Просмотренные шаги не повторяются.
func should_show(step: String) -> bool:
	return enabled and not _seen.has(step)


## Шаг показан: больше его не показываем, даже после повторного включения.
func mark_seen(step: String) -> void:
	if _seen.has(step):
		return
	_seen[step] = true
	_save()


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	_save()
	enabled_changed.emit(enabled)


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	enabled = bool(config.get_value("mentor", "enabled", true))
	var raw_steps: Variant = config.get_value("mentor", "seen", PackedStringArray())
	var raw_type := typeof(raw_steps)
	if raw_type == TYPE_ARRAY or raw_type == TYPE_PACKED_STRING_ARRAY:
		for step in raw_steps:
			_seen[str(step)] = true


func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("mentor", "enabled", enabled)
	var steps := PackedStringArray()
	for step in _seen.keys():
		steps.append(str(step))
	config.set_value("mentor", "seen", steps)
	config.save(CONFIG_PATH)
