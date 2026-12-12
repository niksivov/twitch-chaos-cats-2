extends Node2D

## Экран победы команды в режиме постоянных команд: ники и аватары
## всех участников победившей команды.

const CARD_SCENE: PackedScene = preload("res://scenes/team_victory_player.tscn")
const DEFAULT_AVATAR: Texture2D = preload("res://assets/avatars/default_avatar.png")
const MAIN_SCENE := "res://scenes/main.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const RESET_COMMAND := "!reset"
const DEFAULT_MAX_PLAYERS := 8
const DEFAULT_TURN_SECONDS := 60
const DEFAULT_SHOP_SIZE := 8
const DEFAULT_STARTING_COINS := 6
const DEFAULT_TURN_ORDER_MODE := MatchState.TurnOrderMode.COINS_THEN_WINS
const DEFAULT_AFK_MODE := MatchState.AfkMode.RANDOM_PURCHASE
const DEFAULT_FIRST_ROUND_MODE := MatchState.FirstRoundMode.MANUAL
const DEFAULT_TEAM_MODE := MatchState.TeamMode.CHANGE_EACH_ROUND

const TEAM_COLORS := {
	1: Color(1.0, 0.45, 0.1, 1.0),
	2: Color(0.15, 0.95, 1.0, 1.0),
}
const TEAM_NAMES := {
	1: "ОРАНЖЕВАЯ КОМАНДА",
	2: "БИРЮЗОВАЯ КОМАНДА",
}

@onready var _title: Label = $UILayer/Root/Table/Content/Column/Title
@onready var _subtitle: Label = $UILayer/Root/Table/Content/Column/Subtitle
@onready var _players_row: HBoxContainer = $UILayer/Root/Table/Content/Column/WinnersRow
@onready var _continue_button: Button = $UILayer/Root/ContinueButton

var _leaving := false
var _online := false


func _ready() -> void:
	_online = NetworkClient.is_online()
	_continue_button.pressed.connect(_on_continue_pressed)
	_schedule_auto_quit()
	if _online:
		_setup_online()
		return
	if not ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.connect(_on_chat_message)
	var state := MatchResults.match_state
	if state == null:
		push_warning("TeamVictory: результат матча не найден")
		return
	var team := state.get_winning_team()
	if team <= 0:
		push_warning("TeamVictory: победившая команда не определена")
		return
	var players: Array[PlayerData] = []
	for player in state.players:
		if player.team == team and not player.eliminated:
			players.append(player)
	_show_team(team, players)


func _exit_tree() -> void:
	if ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.disconnect(_on_chat_message)


## В онлайн-режиме команда и участники собираются из состояния сервера.
func _setup_online() -> void:
	var state := NetworkClient.state
	if state.is_empty():
		push_warning("TeamVictory: состояние сервера не найдено")
		return
	var raw_match: Variant = state.get("match", {})
	if typeof(raw_match) != TYPE_DICTIONARY:
		push_warning("TeamVictory: данные матча не найдены")
		return
	var match_data: Dictionary = raw_match
	var team := int(match_data.get("winning_team", 0))
	if team <= 0:
		push_warning("TeamVictory: победившая команда не определена")
		return
	var raw_players: Variant = state.get("players", [])
	if typeof(raw_players) != TYPE_ARRAY:
		return
	var players: Array[PlayerData] = []
	for raw in raw_players:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		if int(info.get("team", 0)) != team:
			continue
		if bool(info.get("eliminated", false)):
			continue
		var player := PlayerData.new()
		player.nickname = str(info.get("nickname", ""))
		player.team = team
		player.nick_color = NetProtocol.color_from_hex(str(info.get("color", "")))
		var avatar_index := int(info.get("avatar_index", 0))
		player.avatar_slot = int(info.get("avatar_slot", 0))
		player.avatar_index = avatar_index
		player.avatar = PlayerAvatars.get_avatar_by_number(avatar_index)
		if player.avatar == null and bool(info.get("avatar", false)):
			player.avatar = DEFAULT_AVATAR
		players.append(player)
	_show_team(team, players)


func _show_team(team: int, players: Array[PlayerData]) -> void:
	var team_color: Color = TEAM_COLORS.get(team, Color.WHITE)
	_title.text = tr("ПОБЕДА КОМАНДЫ %d") % team
	_subtitle.text = tr(str(TEAM_NAMES.get(team, "")))
	_subtitle.add_theme_color_override("font_color", team_color)
	for player in players:
		var card: TeamVictoryPlayer = CARD_SCENE.instantiate()
		_players_row.add_child(card)
		card.setup(player, team_color)


## Для записи видео: завершает процесс через --endgame-hold=SECONDS.
func _schedule_auto_quit() -> void:
	var hold := _read_endgame_hold()
	if hold <= 0.0:
		return
	await get_tree().create_timer(hold).timeout
	if not _leaving:
		get_tree().quit()


func _read_endgame_hold() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--endgame-hold="):
			return clampf(float(arg.get_slice("=", 1)), 0.5, 120.0)
	return 0.0


## !reset стримера на экране победы: стирает результаты и возвращает в лобби.
func _on_chat_message(login: String, _display_name: String, _user_id: String, text: String) -> void:
	if _leaving or text.strip_edges().to_lower() != RESET_COMMAND:
		return
	if not _is_streamer(login):
		return
	_leaving = true
	MatchResults.match_state = null
	SessionConfig.players.clear()
	print("TEAM VICTORY: !reset от стримера, игроки очищены, возврат в лобби")
	get_tree().change_scene_to_file(LOBBY_SCENE)


## Пишет ли сообщение владелец канала (стример).
func _is_streamer(login: String) -> bool:
	var channel := SessionConfig.channel.strip_edges().to_lower()
	return not channel.is_empty() and login.strip_edges().to_lower() == channel


## «Продолжить»: стирает историю завершённой игры и возвращает к регистрации.
func _on_continue_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	if _online:
		_continue_button.disabled = true
		if not NetworkClient.send_command({"c": "close"}):
			_leaving = false
			_continue_button.disabled = false
			return
		SessionConfig.disabled_booster_ids.clear()
		return
	MatchResults.match_state = null
	SessionConfig.players.clear()
	SessionConfig.channel = ""
	SessionConfig.max_players = DEFAULT_MAX_PLAYERS
	SessionConfig.turn_seconds = DEFAULT_TURN_SECONDS
	SessionConfig.shop_size = DEFAULT_SHOP_SIZE
	SessionConfig.starting_coins = DEFAULT_STARTING_COINS
	SessionConfig.turn_order_mode = DEFAULT_TURN_ORDER_MODE
	SessionConfig.first_round_mode = DEFAULT_FIRST_ROUND_MODE
	SessionConfig.afk_mode = DEFAULT_AFK_MODE
	SessionConfig.team_mode = DEFAULT_TEAM_MODE
	SessionConfig.disabled_booster_ids.clear()
	ChatService.disconnect_chat()
	print("TEAM VICTORY: история матча очищена, возврат в main")
	get_tree().change_scene_to_file(MAIN_SCENE)
