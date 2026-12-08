extends Node

## Переключает сцены онлайн-клиента по фазе, которую прислал сервер:
## лобби → игра → конец игры. В локальном режиме ничего не делает.

const MAIN_SCENE := "res://scenes/main.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const GAME_SCENE := "res://scenes/game.tscn"
const ENDGAME_SCENE := "res://scenes/endgame.tscn"
const TEAM_VICTORY_SCENE := "res://scenes/team_victory.tscn"

var _switching := false


func _ready() -> void:
	NetworkClient.state_received.connect(_on_state_received)
	NetworkClient.session_closed.connect(_on_session_closed)


func _on_state_received(new_state: Dictionary) -> void:
	if not NetworkClient.is_online():
		return
	var target := _scene_for_state(new_state)
	if target.is_empty():
		return
	_change_scene(target)


## Сцена по фазе сервера. В конце игры с постоянными командами
## показывается отдельный экран победы команды.
func _scene_for_state(state: Dictionary) -> String:
	match str(state.get("phase", "")):
		"lobby":
			return LOBBY_SCENE
		"game":
			return GAME_SCENE
		"endgame":
			var match_data: Dictionary = state.get("match", {})
			if int(match_data.get("winning_team", 0)) > 0:
				return TEAM_VICTORY_SCENE
			return ENDGAME_SCENE
	return ""


func _on_session_closed() -> void:
	if not NetworkClient.is_online():
		return
	_change_scene(MAIN_SCENE)


func _change_scene(path: String) -> void:
	if _switching:
		return
	var current := get_tree().current_scene
	if current != null and current.scene_file_path == path:
		return
	_switching = true
	get_tree().call_deferred("change_scene_to_file", path)
	await get_tree().process_frame
	await get_tree().process_frame
	_switching = false
	# Пока шла смена сцены, могло прийти новое состояние.
	if not NetworkClient.state.is_empty():
		var target := _scene_for_state(NetworkClient.state)
		if not target.is_empty():
			var scene := get_tree().current_scene
			if scene == null or scene.scene_file_path != target:
				_change_scene(target)
