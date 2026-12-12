extends Node2D

## Лобби: в локальном режиме подключается к чату канала и собирает игроков
## по !join, в онлайн-режиме показывает состояние сервера и отправляет ему
## настройки, старт и закрытие лобби.

const MAIN_SCENE := "res://scenes/main.tscn"
const GAME_SCENE := "res://scenes/game.tscn"
const BOOSTER_ROW_SCENE: PackedScene = preload("res://scenes/booster_settings_row.tscn")
const PLAYER_CARD_SCENE: PackedScene = preload("res://scenes/lobby_player_card.tscn")
const DEFAULT_AVATAR: Texture2D = preload("res://assets/avatars/default_avatar.png")
const UI_FONT: FontFile = preload("res://assets/fonts/RussoOne-Regular.ttf")
const JOIN_COMMAND := "!join"
const AVATAR_COMMAND := "!avatar"
const RESET_COMMAND := "!reset"
const MIN_PLAYERS := 2
const DEFAULT_TURN_SECONDS := 60
const MIN_TURN_SECONDS := 5
const MAX_TURN_SECONDS := 600
const DEFAULT_SHOP_SIZE := 8
const MIN_SHOP_SIZE := 1
const MAX_SHOP_SIZE := 8
const DEFAULT_STARTING_COINS := 6
const MIN_STARTING_COINS := 6
const MAX_STARTING_COINS := 27
const DEFAULT_TURN_ORDER_MODE := MatchState.TurnOrderMode.COINS_THEN_WINS
const DEFAULT_AFK_MODE := MatchState.AfkMode.RANDOM_PURCHASE
const DEFAULT_FIRST_ROUND_MODE := MatchState.FirstRoundMode.MANUAL
const DEFAULT_TEAM_MODE := MatchState.TeamMode.CHANGE_EACH_ROUND
const WINDOW_HEIGHT_COLLAPSED := 690.0
const WINDOW_MARGIN_VERTICAL := 112.0
const CONTENT_SEPARATION := 12.0
const CONTENT_GAPS := 6.0
const SETTINGS_ANIM_TIME := 0.22

@onready var _lobby_window: Control = $UILayer/Root/LobbyWindow
@onready var _status_label: Label = $UILayer/Root/LobbyWindow/Margin/Content/PlayersLabel
@onready var _players_grid: VBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/PlayersGrid
@onready var _players_row1: HBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/PlayersGrid/Row1
@onready var _players_row2: HBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/PlayersGrid/Row2
@onready var _buttons_row: HBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/ButtonsRow
@onready var _divider: TextureRect = $UILayer/Root/LobbyWindow/Margin/Content/Divider
@onready var _settings_toggle: Button = $UILayer/Root/LobbyWindow/Margin/Content/SettingsToggle
@onready var _settings_reveal: Control = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal
@onready var _settings_scroll: ScrollContainer = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll
@onready var _settings_arrow: TextureRect = $UILayer/Root/LobbyWindow/Margin/Content/SettingsToggle/ToggleRow/Arrow
@onready var _timer_input: LineEdit = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/TimerRow/TimerInput
@onready var _boosters_input: LineEdit = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/BoostersRow/BoostersInput
@onready var _coins_input: LineEdit = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/CoinsRow/CoinsInput
@onready var _turn_order_option: OptionButton = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/TurnOrderRow/TurnOrderOption
@onready var _first_round_option: OptionButton = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/FirstRoundRow/FirstRoundOption
@onready var _afk_option: OptionButton = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/AfkRow/AfkOption
@onready var _mode_section: VBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/ModeSection
@onready var _mode_individual: LobbyModeCard = $UILayer/Root/LobbyWindow/Margin/Content/ModeSection/ModeRow/IndividualCard
@onready var _mode_team: LobbyModeCard = $UILayer/Root/LobbyWindow/Margin/Content/ModeSection/ModeRow/TeamCard
@onready var _boosters_header: Label = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/BoostersHeader
@onready var _boosters_list: VBoxContainer = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/BoostersList
@onready var _play_button: Button = $UILayer/Root/LobbyWindow/Margin/Content/ButtonsRow/PlayButton
@onready var _back_button: Button = $UILayer/Root/LobbyWindow/Margin/Content/ButtonsRow/BackButton
@onready var _mentor_check: CheckBox = $UILayer/Root/LobbyWindow/Margin/Content/SettingsReveal/SettingsScroll/SettingsPanel/MentorRow/MentorCheck
@onready var _mentor_hint: MentorHint = $UILayer/Root/MentorHint as MentorHint

var _players: Array[PlayerData] = []
var _booster_catalog: Array[BoosterData] = []
var _booster_rows: Dictionary = {}
var _chat_connected := false
var _starting := false
var _leaving := false
var _online := false
var _syncing := false
var _settings_open := false
var _settings_tween: Tween
var _saved_settings_json := ""
var _mentor_player_count := 0
var _player_cards: Array[LobbyPlayerCard] = []


func _ready() -> void:
	_online = NetworkClient.is_online()
	_localize_options()
	_setup_mentor()
	_settings_toggle.pressed.connect(_on_settings_toggle_pressed)
	_settings_arrow.resized.connect(_update_settings_toggle)
	_turn_order_option.item_selected.connect(_on_turn_order_selected)
	_first_round_option.item_selected.connect(_on_first_round_selected)
	_afk_option.item_selected.connect(_on_afk_selected)
	_mode_individual.chosen.connect(_on_mode_chosen)
	_mode_team.chosen.connect(_on_mode_chosen)
	_style_turn_order_popup()
	_style_first_round_popup()
	_style_afk_popup()
	_turn_order_option.selected = _clamp_turn_order_mode(SessionConfig.turn_order_mode)
	_first_round_option.selected = _clamp_first_round_mode(SessionConfig.first_round_mode)
	_afk_option.selected = _clamp_afk_mode(SessionConfig.afk_mode)
	_update_mode_cards(SessionConfig.team_mode)
	_update_settings_toggle.call_deferred()
	_build_booster_list()
	if _online:
		_setup_online()
		_schedule_mentor_intro()
		return
	if SessionConfig.channel.is_empty():
		get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)
		return
	_players = SessionConfig.players
	_refresh_players_grid()
	_timer_input.text = str(clampi(SessionConfig.turn_seconds, MIN_TURN_SECONDS, MAX_TURN_SECONDS))
	_boosters_input.text = str(clampi(SessionConfig.shop_size, MIN_SHOP_SIZE, MAX_SHOP_SIZE))
	_coins_input.text = str(clampi(SessionConfig.starting_coins, MIN_STARTING_COINS, MAX_STARTING_COINS))
	_play_button.pressed.connect(_on_play_pressed)
	_back_button.pressed.connect(_on_back_pressed)

	if not ChatService.chat_connected.is_connected(_on_chat_connected):
		ChatService.chat_connected.connect(_on_chat_connected)
	if not ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.connect(_on_chat_message)
	if not ChatService.chat_disconnected.is_connected(_on_chat_disconnected):
		ChatService.chat_disconnected.connect(_on_chat_disconnected)
	if not ChatService.chat_error.is_connected(_on_chat_error):
		ChatService.chat_error.connect(_on_chat_error)

	_chat_connected = ChatService.is_chat_connected() and ChatService.get_channel() == SessionConfig.channel
	if _chat_connected:
		_update_status()
	else:
		_status_label.text = tr("Подключение к чату #%s…") % SessionConfig.channel
		ChatService.connect_to_channel(SessionConfig.channel)
	_schedule_mentor_intro()


## Отписывается от общего чата; само соединение остаётся жить для игры.
func _exit_tree() -> void:
	if _online:
		if NetworkClient.state_received.is_connected(_on_network_state):
			NetworkClient.state_received.disconnect(_on_network_state)
		if NetworkClient.notice.is_connected(_on_network_notice):
			NetworkClient.notice.disconnect(_on_network_notice)
		if NetworkClient.error.is_connected(_on_network_error):
			NetworkClient.error.disconnect(_on_network_error)
		return
	if ChatService.chat_connected.is_connected(_on_chat_connected):
		ChatService.chat_connected.disconnect(_on_chat_connected)
	if ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.disconnect(_on_chat_message)
	if ChatService.chat_disconnected.is_connected(_on_chat_disconnected):
		ChatService.chat_disconnected.disconnect(_on_chat_disconnected)
	if ChatService.chat_error.is_connected(_on_chat_error):
		ChatService.chat_error.disconnect(_on_chat_error)


# --- Онлайн-режим ------------------------------------------------------------

func _setup_online() -> void:
	_play_button.pressed.connect(_on_play_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_timer_input.text_submitted.connect(_on_settings_submitted)
	_boosters_input.text_submitted.connect(_on_settings_submitted)
	_coins_input.text_submitted.connect(_on_settings_submitted)
	_timer_input.focus_exited.connect(_send_settings)
	_boosters_input.focus_exited.connect(_send_settings)
	_coins_input.focus_exited.connect(_send_settings)
	NetworkClient.state_received.connect(_on_network_state)
	NetworkClient.notice.connect(_on_network_notice)
	NetworkClient.error.connect(_on_network_error)
	if NetworkClient.state.is_empty():
		_status_label.text = tr("Ожидание состояния сервера…")
	else:
		_apply_network_state(NetworkClient.state)


func _on_network_state(state: Dictionary) -> void:
	if str(state.get("phase", "")) != "lobby":
		return
	_apply_network_state(state)


func _apply_network_state(state: Dictionary) -> void:
	_syncing = true
	var channel := str(state.get("channel", SessionConfig.channel))
	var max_players := int(state.get("max_players", SessionConfig.max_players))
	var turn_seconds := int(state.get("turn_seconds", DEFAULT_TURN_SECONDS))
	var shop_size := int(state.get("shop_size", DEFAULT_SHOP_SIZE))
	var starting_coins := clampi(
		int(state.get("starting_coins", DEFAULT_STARTING_COINS)), MIN_STARTING_COINS, MAX_STARTING_COINS
	)
	var turn_order_mode := _clamp_turn_order_mode(
		int(state.get("turn_order_mode", SessionConfig.turn_order_mode))
	)
	var first_round_mode := _clamp_first_round_mode(
		int(state.get("first_round_mode", SessionConfig.first_round_mode))
	)
	var afk_mode := _clamp_afk_mode(int(state.get("afk_mode", SessionConfig.afk_mode)))
	var team_mode := _clamp_team_mode(int(state.get("team_mode", SessionConfig.team_mode)))
	SessionConfig.channel = channel
	SessionConfig.max_players = max_players
	SessionConfig.turn_seconds = turn_seconds
	SessionConfig.shop_size = shop_size
	SessionConfig.starting_coins = starting_coins
	SessionConfig.turn_order_mode = turn_order_mode
	SessionConfig.first_round_mode = first_round_mode
	SessionConfig.afk_mode = afk_mode
	SessionConfig.team_mode = team_mode
	if not _timer_input.has_focus():
		_timer_input.text = str(turn_seconds)
	if not _boosters_input.has_focus():
		_boosters_input.text = str(shop_size)
	if not _coins_input.has_focus():
		_coins_input.text = str(starting_coins)
	if _turn_order_option.selected != turn_order_mode:
		_turn_order_option.selected = turn_order_mode
	if _first_round_option.selected != first_round_mode:
		_first_round_option.selected = first_round_mode
	if _afk_option.selected != afk_mode:
		_afk_option.selected = afk_mode
	_update_mode_cards(team_mode)
	if state.has("disabled_booster_ids"):
		var disabled := _parse_disabled_booster_ids(state.get("disabled_booster_ids"))
		SessionConfig.disabled_booster_ids.assign(disabled)
		_apply_booster_checkboxes(disabled)

	var state_players: Array = state.get("players", [])
	var count := state_players.size()
	var chat_status := str(state.get("chat", "connecting"))
	match chat_status:
		"connected":
			var header := ""
			if count >= max_players:
				header = tr("Набор завершён. Игроки (%d/%d):") % [count, max_players]
			else:
				header = tr("Напишите в чат !join. Игроки (%d/%d):") % [count, max_players]
			_status_label.text = header
		"error":
			var error_code := str(state.get("chat_error", ""))
			_status_label.text = tr("%s\nПроверьте название канала и интернет.") % TwitchChat.error_text(
				error_code, channel
			)
		"disconnected":
			_status_label.text = tr("Соединение с чатом #%s потеряно. Переподключение…") % channel
		_:
			_status_label.text = tr("Подключение к чату #%s…") % channel
	_refresh_online_players_grid(state_players)
	# Сервер прислал текущие настройки — запоминаем их в браузере по каналу.
	# При следующем создании сессии клиент передаст их в hello.
	var snapshot := {
		"turn_seconds": turn_seconds,
		"shop_size": shop_size,
		"starting_coins": starting_coins,
		"turn_order_mode": turn_order_mode,
		"first_round_mode": first_round_mode,
		"afk_mode": afk_mode,
		"team_mode": team_mode,
		"disabled_booster_ids": SessionConfig.disabled_booster_ids.duplicate(),
	}
	var snapshot_json := JSON.stringify(snapshot)
	if snapshot_json != _saved_settings_json:
		_saved_settings_json = snapshot_json
		WebSettingsStore.save_channel(channel, snapshot)
	_syncing = false


func _on_settings_submitted(_text: String) -> void:
	_send_settings()


func _send_settings() -> void:
	if _online:
		if _syncing or _leaving:
			return
		_sync_booster_settings()
		var turn_seconds := _read_number(_timer_input, DEFAULT_TURN_SECONDS, MIN_TURN_SECONDS, MAX_TURN_SECONDS)
		var shop_size := _read_number(_boosters_input, DEFAULT_SHOP_SIZE, MIN_SHOP_SIZE, MAX_SHOP_SIZE)
		var starting_coins := _read_number(
			_coins_input, DEFAULT_STARTING_COINS, MIN_STARTING_COINS, MAX_STARTING_COINS
		)
		var turn_order_mode := _clamp_turn_order_mode(_turn_order_option.selected)
		var first_round_mode := _clamp_first_round_mode(_first_round_option.selected)
		var afk_mode := _clamp_afk_mode(_afk_option.selected)
		var team_mode := _current_team_mode()
		_syncing = true
		_timer_input.text = str(turn_seconds)
		_boosters_input.text = str(shop_size)
		_coins_input.text = str(starting_coins)
		_syncing = false
		NetworkClient.send_command({
			"c": "settings",
			"turn_seconds": turn_seconds,
			"shop_size": shop_size,
			"starting_coins": starting_coins,
			"turn_order_mode": turn_order_mode,
			"first_round_mode": first_round_mode,
			"afk_mode": afk_mode,
			"team_mode": team_mode,
			"disabled_booster_ids": SessionConfig.disabled_booster_ids.duplicate(),
		})


func _on_network_notice(message: String) -> void:
	_starting = false
	_status_label.text = message


func _on_network_error(message: String) -> void:
	_starting = false
	_status_label.text = message


# --- Настройки матча ---------------------------------------------------------

## Переводит пункты выпадающих списков: Godot не переводит их автоматически.
func _localize_options() -> void:
	_localize_option(_turn_order_option, [
		tr("Монеты, потом победы"),
		tr("Победы, потом монеты"),
	])
	_localize_option(_first_round_option, [
		tr("Ручной"),
		tr("Автоматический"),
	])
	_localize_option(_afk_option, [
		tr("Случайная покупка бустера"),
		tr("Пропуск хода"),
		tr("Исключение из игры"),
	])


func _localize_option(option: OptionButton, labels: Array[String]) -> void:
	var visible_count := mini(option.item_count, labels.size())
	for index in visible_count:
		option.set_item_text(index, labels[index])


## Оформляет выпадающий список очереди в стиле остальных полей.
func _style_turn_order_popup() -> void:
	_style_option_popup(_turn_order_option)


## Оформляет выпадающий список первого раунда в стиле остальных полей.
func _style_first_round_popup() -> void:
	_style_option_popup(_first_round_option)


## Оформляет выпадающий список АФК в стиле остальных полей.
func _style_afk_popup() -> void:
	_style_option_popup(_afk_option)


func _style_option_popup(option: OptionButton) -> void:
	var popup := option.get_popup()
	popup.add_theme_font_override("font", UI_FONT)
	popup.add_theme_font_size_override("font_size", 16)
	popup.add_theme_color_override("font_color", Color.WHITE)
	popup.add_theme_color_override("font_hover_color", Color.WHITE)
	popup.add_theme_color_override("font_accelerator_color", Color(1, 1, 1, 0.6))
	popup.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	popup.add_theme_constant_override("item_start_padding", 18)
	popup.add_theme_constant_override("item_end_padding", 18)
	popup.add_theme_constant_override("v_separation", 6)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.0470588, 0.027451, 0.0980392, 0.98)
	panel.border_color = Color(0.568627, 0.27451, 1, 0.55)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(10)
	popup.add_theme_stylebox_override("panel", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.2, 0.1, 0.34, 0.95)
	hover.border_color = Color(0.686275, 0.415686, 1, 0.8)
	hover.set_border_width_all(2)
	hover.set_corner_radius_all(6)
	popup.add_theme_stylebox_override("hover", hover)


## Выбор принципа очереди: сразу сохраняется в сессии и уходит на сервер.
func _on_turn_order_selected(index: int) -> void:
	SessionConfig.turn_order_mode = _clamp_turn_order_mode(index)
	if _online:
		_send_settings()


## Выбор режима первого раунда: сразу сохраняется в сессии и уходит на сервер.
func _on_first_round_selected(index: int) -> void:
	SessionConfig.first_round_mode = _clamp_first_round_mode(index)
	if _online:
		_send_settings()


## Выбор режима АФК: сразу сохраняется в сессии и уходит на сервер.
func _on_afk_selected(index: int) -> void:
	SessionConfig.afk_mode = _clamp_afk_mode(index)
	if _online:
		_send_settings()


## Выбор режима игры: сразу сохраняется в сессии и уходит на сервер.
func _on_mode_chosen(mode: int) -> void:
	var selected_mode := _clamp_team_mode(mode)
	SessionConfig.team_mode = selected_mode
	_update_mode_cards(selected_mode)
	if _online:
		_send_settings()


## Подсвечивает карточку выбранного режима; вторая остаётся невыбранной.
func _update_mode_cards(mode: int) -> void:
	var selected_mode := _clamp_team_mode(mode)
	_mode_individual.selected = selected_mode == MatchState.TeamMode.CHANGE_EACH_ROUND
	_mode_team.selected = selected_mode == MatchState.TeamMode.STATIC


## Текущий выбранный режим игры по карточкам.
func _current_team_mode() -> int:
	var cards: Array[LobbyModeCard] = [_mode_individual, _mode_team]
	for card in cards:
		if card.selected:
			return _clamp_team_mode(card.mode_value)
	return _clamp_team_mode(SessionConfig.team_mode)


func _clamp_turn_order_mode(mode: int) -> int:
	return mode if mode == MatchState.TurnOrderMode.WINS_THEN_COINS else DEFAULT_TURN_ORDER_MODE


func _clamp_first_round_mode(mode: int) -> int:
	return mode if mode == MatchState.FirstRoundMode.AUTO else DEFAULT_FIRST_ROUND_MODE


func _clamp_afk_mode(mode: int) -> int:
	if mode == MatchState.AfkMode.SKIP or mode == MatchState.AfkMode.ELIMINATE:
		return mode
	return DEFAULT_AFK_MODE


func _clamp_team_mode(mode: int) -> int:
	return mode if mode == MatchState.TeamMode.STATIC else DEFAULT_TEAM_MODE


# --- Бустеры в пуле ----------------------------------------------------------

## Строит список всех бустеров: по умолчанию включены все, снятые с пула
## хранятся в SessionConfig.disabled_booster_ids.
func _build_booster_list() -> void:
	_booster_catalog = NetProtocol.load_all_boosters()
	_booster_catalog.sort_custom(
		func(a: BoosterData, b: BoosterData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)
	var known := {}
	for booster in _booster_catalog:
		known[booster.id] = true
	var valid_disabled: Array[String] = []
	for booster_id in SessionConfig.disabled_booster_ids:
		if known.has(booster_id) and not valid_disabled.has(booster_id):
			valid_disabled.append(booster_id)
	# В пуле всегда должен остаться хотя бы один бустер.
	if not _booster_catalog.is_empty() and valid_disabled.size() >= _booster_catalog.size():
		valid_disabled.pop_back()
	SessionConfig.disabled_booster_ids.assign(valid_disabled)
	for booster in _booster_catalog:
		var row = BOOSTER_ROW_SCENE.instantiate()
		_boosters_list.add_child(row)
		row.setup(booster, not SessionConfig.disabled_booster_ids.has(booster.id))
		row.booster_toggled.connect(_on_booster_toggled)
		_booster_rows[booster.id] = row
	_update_boosters_header()


## Обновляет заголовок «Бустеры в пуле (N из M)».
func _update_boosters_header() -> void:
	_boosters_header.text = tr("Бустеры в пуле (%d из %d)") % [
		_checked_booster_count(), _booster_catalog.size()
	]


func _checked_booster_count() -> int:
	var count := 0
	for booster_id in _booster_rows.keys():
		var row = _booster_rows[booster_id]
		if row.is_checked():
			count += 1
	return count


## Снятие галочки сразу убирает бустер из SessionConfig; последний бустер
## снять нельзя, иначе матч начнётся с пустым магазином.
func _on_booster_toggled(booster_id: String, enabled: bool) -> void:
	if not enabled and _checked_booster_count() == 0:
		var row = _booster_rows.get(booster_id)
		if row != null:
			row.set_checked(true)
		return
	if enabled:
		SessionConfig.disabled_booster_ids.erase(booster_id)
	elif not SessionConfig.disabled_booster_ids.has(booster_id):
		SessionConfig.disabled_booster_ids.append(booster_id)
	_update_boosters_header()
	if _online:
		_send_settings()


## Считывает текущее состояние галочек в SessionConfig перед стартом/отправкой.
func _sync_booster_settings() -> void:
	var disabled: Array[String] = []
	for booster_id in _booster_rows.keys():
		var row = _booster_rows[booster_id]
		if not row.is_checked():
			disabled.append(str(booster_id))
	SessionConfig.disabled_booster_ids.assign(disabled)
	_update_boosters_header()


func _parse_disabled_booster_ids(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return result
	for raw_id in value:
		var booster_id := str(raw_id)
		if _booster_rows.has(booster_id) and not result.has(booster_id):
			result.append(booster_id)
	return result


func _apply_booster_checkboxes(disabled: Array[String]) -> void:
	for booster_id in _booster_rows.keys():
		var row = _booster_rows[booster_id]
		row.set_checked(not disabled.has(str(booster_id)))
	_update_boosters_header()


## Раскрывает или сворачивает панель с настройками матча, увеличивая окно
## до всей высоты экрана.
func _on_settings_toggle_pressed() -> void:
	_settings_open = not _settings_open
	_animate_settings_panel()
	_update_settings_toggle()


## Плавно меняет высоту окна; панель настроек занимает всё свободное место,
## а её содержимое при нехватке высоты прокручивается.
func _animate_settings_panel() -> void:
	if _settings_tween != null and _settings_tween.is_valid():
		_settings_tween.kill()
	# При раскрытых настройках карточки игроков прячутся, чтобы панель
	# настроек сохранила прежнюю высоту.
	if _settings_open:
		_players_grid.visible = false
	var target_height := WINDOW_HEIGHT_COLLAPSED
	var target_panel_height := 0.0
	if _settings_open:
		# Настройки раскрываются на всю высоту экрана и остаются по центру.
		target_height = maxf(WINDOW_HEIGHT_COLLAPSED, get_viewport_rect().size.y)
		target_panel_height = _get_expanded_panel_height(target_height)
	var half_height := target_height * 0.5
	var panel_height := _settings_reveal.size.y
	_settings_reveal.visible = true
	_settings_reveal.clip_contents = true
	_settings_reveal.size_flags_vertical = Control.SIZE_FILL
	_settings_reveal.custom_minimum_size = Vector2(0, panel_height)
	if _settings_open:
		_settings_scroll.scroll_vertical = 0
	_settings_tween = create_tween().set_parallel(true)
	_settings_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_settings_tween.tween_property(
		_settings_reveal, "custom_minimum_size:y", target_panel_height, SETTINGS_ANIM_TIME
	)
	_settings_tween.tween_property(
		_lobby_window, "offset_top", -half_height, SETTINGS_ANIM_TIME
	)
	_settings_tween.tween_property(
		_lobby_window, "offset_bottom", half_height, SETTINGS_ANIM_TIME
	)
	_settings_tween.finished.connect(_on_settings_animation_finished)


## Сколько высоты остаётся панели настроек в раскрытом окне: всё, что не
## заняли подпись игроков, кнопки, разделитель и переключатель.
func _get_expanded_panel_height(window_height: float) -> float:
	var fixed_height := _status_label.size.y + _mode_section.size.y + _buttons_row.size.y \
		+ _divider.size.y + _settings_toggle.size.y \
		+ CONTENT_SEPARATION * CONTENT_GAPS
	return maxf(0.0, window_height - WINDOW_MARGIN_VERTICAL - fixed_height)


## После раскрытия снимает обрезку, после сворачивания прячет панель.
func _on_settings_animation_finished() -> void:
	if _settings_open:
		_settings_reveal.clip_contents = false
	else:
		_settings_reveal.visible = false
		_settings_reveal.custom_minimum_size = Vector2.ZERO
		_players_grid.visible = true


## Стрелка вниз в свёрнутом виде и вверх в раскрытом.
func _update_settings_toggle() -> void:
	_settings_arrow.pivot_offset = _settings_arrow.size * 0.5
	_settings_arrow.rotation_degrees = -90.0 if _settings_open else 90.0


# --- Наставник ---------------------------------------------------------------

## Подключает чекбокс режима наставника и подсказку. Настройка локальная:
## на сервер она не уходит.
func _setup_mentor() -> void:
	_mentor_check.set_pressed_no_signal(MentorState.enabled)
	_update_mentor_check_text()
	_mentor_check.toggled.connect(_on_mentor_toggled)
	_mentor_hint.disabled.connect(_on_mentor_disabled_by_hint)


func _on_mentor_toggled(pressed: bool) -> void:
	MentorState.set_enabled(pressed)
	_update_mentor_check_text()
	if pressed:
		_schedule_mentor_intro()
	else:
		_mentor_hint.hide_hint()


func _on_mentor_disabled_by_hint() -> void:
	_mentor_check.set_pressed_no_signal(false)
	_update_mentor_check_text()


func _update_mentor_check_text() -> void:
	_mentor_check.text = tr("Включён") if MentorState.enabled else tr("Выключен")


## В лобби без игроков показываем, как зайти в игру.
func _schedule_mentor_intro() -> void:
	if not MentorState.should_show(MentorState.STEP_LOBBY_INTRO):
		return
	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree() or _leaving or _starting:
		return
	if _mentor_player_count > 0:
		return
	_show_mentor(
		MentorState.STEP_LOBBY_INTRO,
		tr("Зрители заходят в игру командой !join в чате Twitch."),
		_status_label
	)


## Реакция на изменение числа зарегистрированных игроков.
func _mentor_on_players_changed(count: int) -> void:
	var previous := _mentor_player_count
	_mentor_player_count = count
	if count == 1 and previous == 0:
		_show_mentor_after_frame(
			MentorState.STEP_LOBBY_FIRST_JOIN,
			tr("Игрок зарегистрирован: его ник и аватар появятся в матче."),
			_players_grid
		)
	if count >= MIN_PLAYERS and previous < MIN_PLAYERS:
		_show_mentor_after_frame(
			MentorState.STEP_LOBBY_READY,
			tr("Игроков достаточно. Нажмите «Играть», когда все соберутся."),
			_play_button
		)
	if count == 0 and previous > 0:
		_schedule_mentor_intro()


func _show_mentor_after_frame(step: String, text: String, highlight: Control) -> void:
	if not MentorState.should_show(step):
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_show_mentor(step, text, highlight)


func _show_mentor(step: String, text: String, highlight: Control) -> void:
	if not MentorState.should_show(step):
		return
	MentorState.mark_seen(step)
	_mentor_hint.show_hint(text, highlight)


# --- Кнопки ------------------------------------------------------------------

func _on_play_pressed() -> void:
	if _starting:
		return
	if _online:
		var state_players: Array = NetworkClient.state.get("players", [])
		if state_players.size() < MIN_PLAYERS:
			_status_label.text = tr("Для старта нужно минимум %d игрока. Сейчас %d.") % [
				MIN_PLAYERS, state_players.size()
			]
			return
		if _checked_booster_count() == 0:
			_status_label.text = tr("Включите хотя бы один бустер в настройках.")
			return
		_sync_booster_settings()
		var online_turn := _read_number(_timer_input, DEFAULT_TURN_SECONDS, MIN_TURN_SECONDS, MAX_TURN_SECONDS)
		var online_shop := _read_number(_boosters_input, DEFAULT_SHOP_SIZE, MIN_SHOP_SIZE, MAX_SHOP_SIZE)
		var online_coins := _read_number(
			_coins_input, DEFAULT_STARTING_COINS, MIN_STARTING_COINS, MAX_STARTING_COINS
		)
		var online_mode := _clamp_turn_order_mode(_turn_order_option.selected)
		var online_first_round := _clamp_first_round_mode(_first_round_option.selected)
		var online_afk := _clamp_afk_mode(_afk_option.selected)
		var online_team_mode := _current_team_mode()
		_timer_input.text = str(online_turn)
		_boosters_input.text = str(online_shop)
		_coins_input.text = str(online_coins)
		_starting = true
		NetworkClient.send_command({
			"c": "start",
			"turn_seconds": online_turn,
			"shop_size": online_shop,
			"starting_coins": online_coins,
			"turn_order_mode": online_mode,
			"first_round_mode": online_first_round,
			"afk_mode": online_afk,
			"team_mode": online_team_mode,
			"disabled_booster_ids": SessionConfig.disabled_booster_ids.duplicate(),
		})
		return
	if _players.size() < MIN_PLAYERS:
		_status_label.text = tr("Для старта нужно минимум %d игрока. Сейчас %d.") % [
			MIN_PLAYERS, _players.size()
		]
		return
	if _checked_booster_count() == 0:
		_status_label.text = tr("Включите хотя бы один бустер в настройках.")
		return
	_sync_booster_settings()
	var turn_seconds := _read_number(_timer_input, DEFAULT_TURN_SECONDS, MIN_TURN_SECONDS, MAX_TURN_SECONDS)
	var shop_size := _read_number(_boosters_input, DEFAULT_SHOP_SIZE, MIN_SHOP_SIZE, MAX_SHOP_SIZE)
	var starting_coins := _read_number(
		_coins_input, DEFAULT_STARTING_COINS, MIN_STARTING_COINS, MAX_STARTING_COINS
	)
	_timer_input.text = str(turn_seconds)
	_boosters_input.text = str(shop_size)
	_coins_input.text = str(starting_coins)
	SessionConfig.turn_seconds = turn_seconds
	SessionConfig.shop_size = shop_size
	SessionConfig.starting_coins = starting_coins
	SessionConfig.turn_order_mode = _clamp_turn_order_mode(_turn_order_option.selected)
	SessionConfig.first_round_mode = _clamp_first_round_mode(_first_round_option.selected)
	SessionConfig.afk_mode = _clamp_afk_mode(_afk_option.selected)
	SessionConfig.team_mode = _current_team_mode()
	_starting = true
	print("LOBBY: старт матча, игроков %d, ход %d с, магазин %d, монеты %d, очередь %d, первый раунд %d, АФК %d, режим игры %d" % [
		_players.size(), turn_seconds, shop_size, starting_coins,
		SessionConfig.turn_order_mode, SessionConfig.first_round_mode, SessionConfig.afk_mode,
		SessionConfig.team_mode,
	])
	get_tree().change_scene_to_file(GAME_SCENE)


## Сбрасывает лобби и возвращает на стартовый экран.
func _on_back_pressed() -> void:
	if _leaving:
		return
	if _online:
		_leaving = true
		_status_label.text = tr("Возврат…")
		SessionConfig.disabled_booster_ids.clear()
		NetworkClient.send_command({"c": "close"})
		return
	_leaving = true
	ChatService.disconnect_chat()
	_chat_connected = false
	_players.clear()
	SessionConfig.players.clear()
	SessionConfig.channel = ""
	SessionConfig.max_players = 8
	SessionConfig.turn_seconds = DEFAULT_TURN_SECONDS
	SessionConfig.shop_size = DEFAULT_SHOP_SIZE
	SessionConfig.starting_coins = DEFAULT_STARTING_COINS
	SessionConfig.turn_order_mode = DEFAULT_TURN_ORDER_MODE
	SessionConfig.first_round_mode = DEFAULT_FIRST_ROUND_MODE
	SessionConfig.afk_mode = DEFAULT_AFK_MODE
	SessionConfig.team_mode = DEFAULT_TEAM_MODE
	SessionConfig.disabled_booster_ids.clear()
	print("LOBBY: лобби сброшено, возврат в main")
	get_tree().change_scene_to_file(MAIN_SCENE)


# --- Локальный чат -----------------------------------------------------------

func _on_chat_connected() -> void:
	_chat_connected = true
	print("CHAT: подключено к #%s" % SessionConfig.channel)
	_update_status()


func _on_chat_disconnected() -> void:
	_chat_connected = false
	print("CHAT: соединение потеряно")
	_status_label.text = tr("Соединение с чатом #%s потеряно. Переподключение…") % SessionConfig.channel


func _on_chat_error(code: String) -> void:
	_chat_connected = false
	print("CHAT ERROR: %s" % code)
	_status_label.text = tr("%s\nПроверьте название канала и интернет.") % TwitchChat.error_text(
		code, SessionConfig.channel
	)


func _on_chat_message(login: String, display_name: String, user_id: String, text: String) -> void:
	if _leaving or _starting:
		return
	var command := text.strip_edges().to_lower()
	if command == RESET_COMMAND and _is_streamer(login):
		_reset_players()
		return
	if command == AVATAR_COMMAND:
		_cycle_player_avatar(login, user_id)
		return
	if command != JOIN_COMMAND:
		return
	if _players.size() >= SessionConfig.max_players:
		_update_status()
		return

	var identity := user_id.strip_edges()
	if identity.is_empty():
		identity = login.to_lower()
	for player in _players:
		if player.twitch_id == identity:
			return

	var nickname := display_name.strip_edges()
	if nickname.is_empty():
		nickname = login
	var player := PlayerData.new()
	player.twitch_id = identity
	player.twitch_login = login.to_lower()
	player.nickname = nickname
	# Цвет ника закрепляется за порядком регистрации — в матче он будет тот же.
	player.nick_color = PlayerData.NICK_COLORS[_players.size() % PlayerData.NICK_COLORS.size()]
	# Место регистрации задаёт набор аватаров; стартовый аватар выбирается случайно.
	player.avatar_slot = _players.size() + 1
	player.avatar_index = PlayerAvatars.random_avatar_number(player.avatar_slot)
	player.avatar = PlayerAvatars.get_avatar_by_number(player.avatar_index)
	if player.avatar == null:
		player.avatar = DEFAULT_AVATAR
	_players.append(player)
	SessionConfig.players = _players
	print("LOBBY: %s joined (%d/%d)" % [nickname, _players.size(), SessionConfig.max_players])
	_update_status()


## !reset стримера в лобби: очищает список игроков, настройки остаются.
func _reset_players() -> void:
	if _leaving or _starting:
		return
	_players.clear()
	SessionConfig.players.clear()
	print("LOBBY: !reset от стримера, список игроков очищен")
	_update_status()


## Пишет ли сообщение владелец канала (стример).
func _is_streamer(login: String) -> bool:
	var channel := SessionConfig.channel.strip_edges().to_lower()
	return not channel.is_empty() and login.strip_edges().to_lower() == channel


## !avatar: переключает аватар зарегистрированного игрока на следующий в наборе.
func _cycle_player_avatar(login: String, user_id: String) -> void:
	var player := _find_player_by_chat(login, user_id)
	if player == null or not player.cycle_avatar_index():
		return
	player.avatar = PlayerAvatars.get_avatar_by_number(player.avatar_index)
	if player.avatar == null:
		player.avatar = DEFAULT_AVATAR
	print("LOBBY: %s сменил аватар на #%d (!avatar)" % [player.nickname, player.avatar_index])
	_update_status()


func _find_player_by_chat(login: String, user_id: String) -> PlayerData:
	var uid := user_id.strip_edges()
	if not uid.is_empty():
		for player in _players:
			if player.twitch_id == uid:
				return player
	var login_lower := login.strip_edges().to_lower()
	if login_lower.is_empty():
		return null
	for player in _players:
		if player.twitch_login == login_lower:
			return player
	return null


func _update_status() -> void:
	_refresh_players_grid()
	if not _chat_connected:
		return
	var count := _players.size()
	var total := SessionConfig.max_players
	var header: String
	if count >= total:
		header = tr("Набор завершён. Игроки (%d/%d):") % [count, total]
	else:
		header = tr("Напишите в чат !join. Игроки (%d/%d):") % [count, total]
	_status_label.text = header


## Перестраивает карточки по списку PlayerData (оффлайн-лобби).
func _refresh_players_grid() -> void:
	var cards: Array[Dictionary] = []
	for player in _players:
		cards.append({
			"nickname": player.nickname,
			"color": player.nick_color,
			"avatar": player.avatar,
			"starting_team": clampi(player.starting_team, 0, 2),
			"player": player,
		})
	_rebuild_player_cards(cards)
	_mentor_on_players_changed(cards.size())


## Перестраивает карточки по игрокам из состояния сервера (онлайн-лобби).
func _refresh_online_players_grid(state_players: Array) -> void:
	var cards: Array[Dictionary] = []
	for raw in state_players:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var avatar := PlayerAvatars.get_avatar_by_number(int(info.get("avatar_index", 0)))
		if avatar == null:
			avatar = DEFAULT_AVATAR
		cards.append({
			"id": str(info.get("id", "")),
			"nickname": str(info.get("nickname", "")),
			"color": NetProtocol.color_from_hex(str(info.get("color", ""))),
			"avatar": avatar,
			"starting_team": clampi(int(info.get("starting_team", 0)), 0, 2),
		})
	_rebuild_player_cards(cards)
	_mentor_on_players_changed(cards.size())


## Раскладывает карточки по два ряда по четыре; ряды центрируются.
func _rebuild_player_cards(cards: Array[Dictionary]) -> void:
	_clear_player_row(_players_row1)
	_clear_player_row(_players_row2)
	_player_cards.clear()
	for index in cards.size():
		var card: LobbyPlayerCard = PLAYER_CARD_SCENE.instantiate()
		var row := _players_row1 if index < 4 else _players_row2
		row.add_child(card)
		var data: Dictionary = cards[index]
		var color: Color = data.get("color", Color.WHITE)
		var avatar: Texture2D = data.get("avatar", null)
		card.setup(
			str(data.get("nickname", "")),
			color,
			avatar,
			int(data.get("starting_team", 0))
		)
		var player: PlayerData = data.get("player", null)
		if player != null:
			card.team_changed.connect(_on_offline_team_changed.bind(player))
		else:
			card.team_changed.connect(_on_online_team_changed.bind(str(data.get("id", ""))))
		_player_cards.append(card)
	_update_team_limits()


## Оффлайн: выбор сразу пишется в игрока, команда уйдёт в матч.
func _on_offline_team_changed(team: int, player: PlayerData) -> void:
	player.starting_team = clampi(team, 0, 2)
	_update_team_limits()


## Онлайн: выбор уходит на сервер, карточки перестроятся по его состоянию.
func _on_online_team_changed(team: int, player_id: String) -> void:
	if player_id.is_empty():
		return
	NetworkClient.send_command({
		"c": "player_team",
		"player": player_id,
		"team": clampi(team, 0, 2),
	})


## Не даёт заполнить команду сверх ceil(N/2): невыбранные варианты в
## выпадающих списках отключаются, текущий выбор карточки остаётся доступным.
func _update_team_limits() -> void:
	var max_team_size := (_player_cards.size() + 1) / 2
	var count1 := 0
	var count2 := 0
	for card in _player_cards:
		if card.get_team() == 1:
			count1 += 1
		elif card.get_team() == 2:
			count2 += 1
	for card in _player_cards:
		card.set_team_limits(count1 >= max_team_size, count2 >= max_team_size)


func _clear_player_row(row: HBoxContainer) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()


## Читает число из поля и ограничивает диапазоном; пустое поле даёт значение по умолчанию.
func _read_number(input: LineEdit, default_value: int, min_value: int, max_value: int) -> int:
	if input.text.is_empty() or not input.text.is_valid_int():
		return default_value
	return clampi(int(input.text), min_value, max_value)
