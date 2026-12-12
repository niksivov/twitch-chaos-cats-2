extends Node2D

## Контроллер игры: запускает матч из лобби (игроки, таймер, магазин)
## или демо-матч при прямом запуске сцены.

const PLAYERS_COUNT := 8
const SHOP_SIZE := 8
const TURN_DELAY := 2.0
const DEFAULT_TURN_SECONDS := 60
const MIN_TURN_SECONDS := 5
const MAX_TURN_SECONDS := 600
const SCORING_PRE_DELAY := 0.5
const SCORING_DELAY := 2.0
const ROUND_DELAY := 0.8
const SCORE_START_HOLD := 0.6
const SCORE_STEP_TIME := 1.0
const SCORE_TEAM_HOLD := 1.0
const GAME_OVER_HOLD := 3.0
## Пауза после приземления иконки, перед поп-апом покупки.
const PURCHASE_LANDING_HOLD := 0.18
## Сколько показывается подсказка ?XY в нижней рамке команды.
const BOOSTER_INFO_HOLD := 6.0
const PURCHASE_FALLBACK_COLOR := Color(0.686, 0.416, 1.0, 1.0)
## Цвет таймера хода: на старте зелёный, к нулю через жёлтый и оранжевый в красный.
const TIMER_HUE_START := 0.36
const TIMER_HUE_END := 0.0
const TIMER_SATURATION := 0.8
const TIMER_VALUE := 1.0
const ENDGAME_SCENE := "res://scenes/endgame.tscn"
const TEAM_VICTORY_SCENE := "res://scenes/team_victory.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const DEFAULT_AVATAR: Texture2D = preload("res://assets/avatars/default_avatar.png")
const AVATAR_COMMAND := "!avatar"

var _match := MatchState.new()
var _autoplay_running := false
## Матч запущен из лобби: играем игроками из SessionConfig и по таймеру хода.
var _from_lobby := false
## Длительность хода в секундах для матча из лобби.
var _turn_seconds := DEFAULT_TURN_SECONDS
## Размер магазина для матча из лобби (1–8).
var _shop_size := SHOP_SIZE
## Стартовое количество монет для матча из лобби (6–27).
var _starting_coins := MatchState.START_COINS
## 0 — играть до конца, иначе остановиться после указанного раунда (для записи).
var _stop_after_round := 0
## Сколько демо-игроков брать в матч (по умолчанию все 8; для записи можно задать меньше).
var _players_count := PLAYERS_COUNT
## Задержка перед ходом автопилота; можно переопределить аргументом --turn-delay=N.
var _turn_delay := TURN_DELAY
## Ждём команду текущего игрока из чата.
var _awaiting_command := false
## Команда, принятая от чата: {"type": "buy", "slot": N} или {"type": "skip"}.
var _pending_command: Dictionary = {}
## Идёт возврат в лобби по команде стримера !reset.
var _resetting := false
## Очередь подсказок ?XY в нижних рамках команд: 6 секунд на бустер.
var _booster_info_queue: Array[Dictionary] = []
var _booster_info_running := false
## Растёт при сбросе очереди: старый показ завершается, не трогая UI.
var _booster_info_generation := 0

## Онлайн-режим: состояние приходит с сервера, локального матча и чата нет.
var _online := false
var _online_players: Dictionary = {}
var _online_catalog: Dictionary = {}
var _online_timer := 0
var _online_event_running := false
var _online_event_queue: Array[Dictionary] = []
var _online_draining := false
var _online_scoring_active := false
var _online_state_count := 0

@onready var _round_number: Label = $UILayer/Root/Zones/TopZone/InfoWindow/Content/InfoContent/TopRow/RoundCell/RoundNumber
@onready var _timer_label: Label = $UILayer/Root/Zones/TopZone/InfoWindow/Content/InfoContent/TopRow/TimerCell/TimerLabel
@onready var _turn_label: Label = $UILayer/Root/Zones/TopZone/InfoWindow/Content/InfoContent/TopRow/TurnCell/TurnLabel
@onready var _player_name: Label = $UILayer/Root/Zones/TopZone/InfoWindow/Content/InfoContent/TopRow/TurnCell/PlayerName
@onready var _order_slots: Array = [
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot1,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot2,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot3,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot4,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot5,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot6,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot7,
	$UILayer/Root/Zones/TopZone/OrderWindow/Content/OrderContent/SlotsRow/Slot8,
]
@onready var _shop_slots: Array = [
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster1,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster2,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster3,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster4,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster5,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster6,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster7,
	$UILayer/Root/Zones/SecondZone/ShopWindow/Content/ShopContent/SlotsRow/Booster8,
]
@onready var _team1_cards: Array = [
	$UILayer/Root/Zones/MiddleZone/Team1Window/Content/CardsRow/Player1,
	$UILayer/Root/Zones/MiddleZone/Team1Window/Content/CardsRow/Player2,
	$UILayer/Root/Zones/MiddleZone/Team1Window/Content/CardsRow/Player3,
	$UILayer/Root/Zones/MiddleZone/Team1Window/Content/CardsRow/Player4,
]
@onready var _team2_cards: Array = [
	$UILayer/Root/Zones/MiddleZone/Team2Window/Content/CardsRow/Player1,
	$UILayer/Root/Zones/MiddleZone/Team2Window/Content/CardsRow/Player2,
	$UILayer/Root/Zones/MiddleZone/Team2Window/Content/CardsRow/Player3,
	$UILayer/Root/Zones/MiddleZone/Team2Window/Content/CardsRow/Player4,
]
@onready var _team1_score: TeamScoreFrame = $UILayer/Root/Zones/BottomZone/Team1Frame as TeamScoreFrame
@onready var _team2_score: TeamScoreFrame = $UILayer/Root/Zones/BottomZone/Team2Frame as TeamScoreFrame
@onready var _purchase_popup: PurchasePopup = $UILayer/Root/PurchasePopup as PurchasePopup
@onready var _purchase_flight: PurchaseFlight = $UILayer/Root/PurchaseFlight as PurchaseFlight
@onready var _score_popup: ScorePopup = $UILayer/Root/ScorePopup as ScorePopup
@onready var _round_results_popup: RoundResultsPopup = $UILayer/Root/RoundResultsPopup as RoundResultsPopup
@onready var _round_start_popup: RoundStartPopup = $UILayer/Root/RoundStartPopup as RoundStartPopup
@onready var _booster_tooltip: BoosterTooltip = $UILayer/Root/BoosterTooltip as BoosterTooltip
@onready var _mentor_hint: MentorHint = $UILayer/Root/MentorHint as MentorHint
@onready var _info_window: Control = $UILayer/Root/Zones/TopZone/InfoWindow
@onready var _shop_window: Control = $UILayer/Root/Zones/SecondZone/ShopWindow


func _ready() -> void:
	_online = NetworkClient.is_online()
	_connect_booster_tooltips()
	_round_start_popup.display_finished.connect(_on_round_start_popup_finished)
	if _online:
		_setup_online()
		return
	_stop_after_round = _read_stop_after_round()
	_players_count = _read_players_count()
	_turn_delay = _read_turn_delay()
	_from_lobby = not SessionConfig.players.is_empty()
	# Чат — общий autoload, поэтому он переживает переход из лобби в игру.
	if not ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.connect(_on_chat_message)
	if not ChatService.chat_disconnected.is_connected(_on_chat_disconnected):
		ChatService.chat_disconnected.connect(_on_chat_disconnected)
	if not ChatService.chat_error.is_connected(_on_chat_error):
		ChatService.chat_error.connect(_on_chat_error)
	var players: Array[PlayerData] = []
	var turn_order_mode := MatchState.TurnOrderMode.COINS_THEN_WINS
	var afk_mode := MatchState.AfkMode.RANDOM_PURCHASE
	var first_round_mode := MatchState.FirstRoundMode.MANUAL
	var team_mode := MatchState.TeamMode.CHANGE_EACH_ROUND
	if _from_lobby:
		_turn_seconds = clampi(SessionConfig.turn_seconds, MIN_TURN_SECONDS, MAX_TURN_SECONDS)
		_shop_size = clampi(SessionConfig.shop_size, 1, SHOP_SIZE)
		_starting_coins = clampi(SessionConfig.starting_coins, MatchState.MIN_START_COINS, MatchState.MAX_START_COINS)
		turn_order_mode = SessionConfig.turn_order_mode
		afk_mode = SessionConfig.afk_mode
		first_round_mode = SessionConfig.first_round_mode
		team_mode = SessionConfig.team_mode
		players.assign(SessionConfig.players)
	else:
		players = _load_players()
	var boosters := _load_boosters()
	if _from_lobby and not SessionConfig.disabled_booster_ids.is_empty():
		var enabled_boosters: Array[BoosterData] = []
		for booster in boosters:
			if booster != null and not SessionConfig.disabled_booster_ids.has(booster.id):
				enabled_boosters.append(booster)
		boosters = enabled_boosters
	if players.is_empty():
		push_error("Game: не удалось загрузить игроков")
		return
	if boosters.is_empty():
		push_error("Game: не удалось загрузить бустеры")
		return
	_match.setup(
		players, boosters, _shop_size, _starting_coins, turn_order_mode, afk_mode, first_round_mode,
		team_mode
	)
	_match.start_round()
	_update_ui()
	if _from_lobby:
		print("MATCH START: players=%d boosters=%d turn=%ds shop=%d coins=%d turn_order=%d first_round=%d afk=%d teams=%d (lobby)" % [
			players.size(), boosters.size(), _turn_seconds, _shop_size, _starting_coins,
			turn_order_mode, first_round_mode, afk_mode, team_mode,
		])
	else:
		print("MATCH START: players=%d boosters=%d turn_delay=%.1f" % [players.size(), boosters.size(), _turn_delay])
	await _show_round_start()
	if not is_inside_tree():
		return
	_autoplay_running = true
	_autoplay_loop()


func _exit_tree() -> void:
	_autoplay_running = false
	_awaiting_command = false
	if _online:
		if NetworkClient.state_received.is_connected(_on_network_state):
			NetworkClient.state_received.disconnect(_on_network_state)
		if NetworkClient.event_received.is_connected(_on_network_event):
			NetworkClient.event_received.disconnect(_on_network_event)
		if NetworkClient.timer_tick.is_connected(_on_network_timer):
			NetworkClient.timer_tick.disconnect(_on_network_timer)
		return
	if ChatService.chat_message.is_connected(_on_chat_message):
		ChatService.chat_message.disconnect(_on_chat_message)
	if ChatService.chat_disconnected.is_connected(_on_chat_disconnected):
		ChatService.chat_disconnected.disconnect(_on_chat_disconnected)
	if ChatService.chat_error.is_connected(_on_chat_error):
		ChatService.chat_error.disconnect(_on_chat_error)


func _autoplay_loop() -> void:
	while _autoplay_running:
		if _match.is_game_over():
			_update_ui()
			print("GAME OVER: winner=%s" % (_match.game_winner.nickname if _match.game_winner != null else "—"))
			await get_tree().create_timer(GAME_OVER_HOLD).timeout
			if not _autoplay_running or not is_inside_tree():
				return
			if "--quit-on-game-over" in OS.get_cmdline_user_args():
				get_tree().quit()
				return
			MatchResults.match_state = _match
			var next_scene := ENDGAME_SCENE
			if _match.get_winning_team() > 0:
				next_scene = TEAM_VICTORY_SCENE
			get_tree().change_scene_to_file(next_scene)
			return
		if _match.phase == MatchState.Phase.PURCHASE:
			if _match.is_auto_first_round():
				await _auto_purchase_round()
				if _match.phase == MatchState.Phase.SCORING:
					await _resolve_round()
				continue
			_update_ui()
			var action: Dictionary = await _wait_for_turn()
			if not _autoplay_running or not is_inside_tree() or action.is_empty():
				return
			await _take_turn(action)
			if _match.phase == MatchState.Phase.SCORING:
				await _resolve_round()
		elif _match.phase == MatchState.Phase.SCORING:
			await _resolve_round()
		else:
			return


## Автоматический первый раунд в локальной игре: каждый игрок по очереди
## покупает случайный доступный бустер из пула. Без анимации доставки,
## только обычный поп-ап покупки. Магазин в этом раунде пустой.
func _auto_purchase_round() -> void:
	while _autoplay_running and is_inside_tree() \
			and _match.phase == MatchState.Phase.PURCHASE \
			and _match.is_auto_first_round():
		_update_ui()
		var player := _match.get_current_player()
		if player == null:
			return
		var purchase := _match.auto_buy_for_current_player()
		if purchase.is_empty():
			continue
		var acquired: BoosterData = purchase.get("acquired")
		if acquired == null:
			continue
		_refresh_buyer_card(player)
		_booster_tooltip.hide_tooltip()
		print("R1 AUTO: %s buys %s (coins %d)" % [
			player.nickname, acquired.display_name, player.coins,
		])
		_purchase_popup.show_purchase(
			player.avatar,
			player.nickname,
			player.nick_color,
			tr(acquired.display_name),
			acquired.icon,
			tr(acquired.description),
		)
		await _purchase_popup.display_finished
		if not _autoplay_running or not is_inside_tree():
			return
	_update_ui()


## Обновляет карточку покупателя после автопокупки, не меняя активного
## игрока и не трогая остальной UI.
func _refresh_buyer_card(player: PlayerData) -> void:
	var card := _find_player_card(player)
	if card == null:
		return
	_prepare_buyer_card(card, player, -1)
	card.highlighted_booster_index = _match.get_last_purchase_index(player)


## Ждёт ход: в демо-режиме — фиксированная задержка, в матче из лобби —
## обратный отсчёт с приёмом команд чата. Возвращает действие:
## {"type": "buy", "slot": N}, {"type": "skip"}, {"type": "timeout"}
## или {"type": "demo"}.
func _wait_for_turn() -> Dictionary:
	if not _from_lobby:
		await get_tree().create_timer(_turn_delay).timeout
		return {"type": "demo"}
	var remaining := float(_turn_seconds)
	var shown := _turn_seconds
	_timer_label.text = _format_timer(shown)
	_update_timer_color(shown, _turn_seconds)
	_pending_command.clear()
	_awaiting_command = true
	while remaining > 0.0:
		await get_tree().create_timer(0.1).timeout
		if not _autoplay_running or not is_inside_tree():
			_awaiting_command = false
			return {}
		# Команда пришла раньше таймера — сразу отменяем отсчёт.
		if not _pending_command.is_empty():
			_awaiting_command = false
			var action := _pending_command
			_pending_command = {}
			return action
		remaining -= 0.1
		var next_shown := int(ceil(maxf(remaining, 0.0)))
		if next_shown != shown:
			shown = next_shown
			_timer_label.text = _format_timer(shown)
			_update_timer_color(shown, _turn_seconds)
	_awaiting_command = false
	return {"type": "timeout"}


func _take_turn(action: Dictionary) -> void:
	_clear_booster_info()
	var player := _match.get_current_player()
	if player == null:
		return
	var round_number := _match.round_number
	var turn_number := _match.turn_index + 1
	var action_type: String = str(action.get("type", "timeout"))
	var timed_out := action_type == "timeout"
	var explicit_skip := action_type == "skip"
	var turn_note := ""
	var slot := -1
	match action_type:
		"buy":
			slot = int(action.get("slot", -1))
		"skip":
			turn_note = " (!0)"
		"timeout":
			# Режим АФК решает ядро матча. При обрыве чата исключение
			# не применяется: ход просто пропускается.
			var timeout_action := _match.resolve_timeout_action(ChatService.is_chat_connected())
			action_type = str(timeout_action.get("type", "skip"))
			if action_type == "buy":
				slot = int(timeout_action.get("slot", -1))
			turn_note = " (timeout)"
		_:
			# Демо-автопилот покупает случайный бустер, на который хватает монет.
			slot = _match.find_random_affordable_slot()
	if action_type == "skip" or slot < 0:
		print("R%d T%d: %s skips (coins %d)%s" % [round_number, turn_number, player.nickname, player.coins, turn_note])
		_match.skip_turn(explicit_skip)
		_update_ui()
		if timed_out:
			_show_mentor_timeout()
		return
	var booster: BoosterData = _match.shop[slot]
	var shop_slot: BoosterSlotCard = _shop_slots[slot]
	var buyer_card := _find_player_card(player)
	if not _match.buy_from_slot(slot):
		print("R%d T%d: %s skips (buy rejected, coins %d)%s" % [round_number, turn_number, player.nickname, player.coins, turn_note])
		_match.skip_turn()
		_update_ui()
		if timed_out:
			_show_mentor_timeout()
		return
	print("R%d T%d: %s buys %s (coins %d)%s" % [round_number, turn_number, player.nickname, booster.display_name, player.coins, turn_note])
	# Летит именно тот бустер, которым покупка стала после превращений
	# («Ртуть», «Мел», «Маска», «Ключ» и т. п.).
	var acquired: BoosterData = _match.catalog.get(_match.get_last_purchase_booster_id())
	if acquired == null:
		acquired = booster
	await _play_purchase_animation(
		shop_slot,
		buyer_card,
		player,
		acquired,
		_match.get_last_purchase_index(player),
	)
	if not _autoplay_running or not is_inside_tree():
		return
	# Поп-ап появляется только после приземления иконки и вспышки рамки.
	_purchase_popup.show_purchase(
		player.avatar,
		player.nickname,
		player.nick_color,
		tr(booster.display_name),
		booster.icon,
		tr(booster.description),
	)
	# Не начинаем следующий ход, пока поп-ап не покажется полностью.
	await _purchase_popup.display_finished
	if not _autoplay_running or not is_inside_tree():
		return
	_update_ui()
	if timed_out:
		_show_mentor_timeout()
	else:
		_maybe_show_mentor_first_purchase(player)


## Анимация покупки: карточка магазина приподнимается и вспыхивает, иконка
## отделяется и летит по дуге в ячейку покупателя, там вспыхивает рамка.
func _play_purchase_animation(
	shop_slot: BoosterSlotCard,
	buyer_card: TeamPlayerCard,
	buyer: PlayerData,
	acquired: BoosterData,
	target_index: int,
) -> void:
	if shop_slot == null or acquired == null:
		return
	_booster_tooltip.hide_tooltip()
	var from_rect := shop_slot.get_icon_global_rect()
	var has_cell := target_index >= 0 and buyer_card != null
	var to_rect := from_rect
	if buyer_card != null:
		if has_cell:
			to_rect = buyer_card.get_booster_cell_global_rect(target_index)
		else:
			to_rect = buyer_card.get_boosters_grid_global_rect()
	if to_rect.size == Vector2.ZERO:
		to_rect = Rect2(from_rect.position, from_rect.size)
	var price_color: Color = TeamPlayerCard.BOOSTER_PRICE_COLORS.get(acquired.price, PURCHASE_FALLBACK_COLOR)
	# Карточка магазина реагирует на покупку.
	var lift := shop_slot.play_purchase_lift()
	await lift.finished
	if not is_inside_tree():
		return
	# Иконка отрывается, карточка гаснет, и сразу начинается полёт.
	shop_slot.hide_icon_for_purchase()
	shop_slot.fade_out_for_purchase()
	# Ячейка-цель уже существует, но её иконка спрятана до приземления.
	if buyer_card != null and has_cell:
		_prepare_buyer_card(buyer_card, buyer, target_index)
	var flight_finished := _purchase_flight.finished
	_purchase_flight.play(acquired.icon, from_rect, to_rect, price_color)
	await flight_finished
	if not is_inside_tree():
		return
	# К этому моменту карточка магазина давно погасла.
	shop_slot.clear()
	if buyer_card != null:
		if has_cell:
			buyer_card.reveal_purchased_booster(target_index)
		else:
			# «Штамп-карта» и подобные бустеры не занимают отдельный слот:
			# обновляем карточку и показываем волну по всей сетке.
			_prepare_buyer_card(buyer_card, buyer, -1)
			buyer_card.play_purchase_wave()
	await get_tree().create_timer(PURCHASE_LANDING_HOLD).timeout


## Обновляет только карточку покупателя, не трогая окно хода и остальные зоны.
func _prepare_buyer_card(card: TeamPlayerCard, player: PlayerData, acquired_index: int) -> void:
	card.player = player
	card.booster_icons = _booster_icons_for(player)
	card.booster_prices = _booster_prices_for(player)
	card.booster_colors = _booster_colors_for(player)
	card.booster_names = _booster_names_for(player)
	card.booster_descriptions = _booster_descriptions_for(player)
	card.highlighted_booster_index = -1
	if acquired_index >= 0:
		card.hide_booster_for_purchase(acquired_index)


## Подключает наведение на бустеры всех карточек команд к окну подсказки.
func _connect_booster_tooltips() -> void:
	for card in _team1_cards:
		card.booster_hovered.connect(_on_booster_hovered)
		card.booster_unhovered.connect(_on_booster_unhovered)
	for card in _team2_cards:
		card.booster_hovered.connect(_on_booster_hovered)
		card.booster_unhovered.connect(_on_booster_unhovered)


func _on_booster_hovered(anchor_rect: Rect2, booster_name: String, description: String, price: int, colors: int) -> void:
	if not _can_show_booster_tooltip():
		return
	_booster_tooltip.show_booster(booster_name, description, price, colors, anchor_rect)


func _on_booster_unhovered() -> void:
	_booster_tooltip.hide_tooltip()


## Подсказка не показывается поверх поп-апов и во время анимации покупки.
func _can_show_booster_tooltip() -> bool:
	if _online_event_running or _purchase_flight.visible:
		return false
	return not (_purchase_popup.visible or _score_popup.visible \
		or _round_results_popup.visible or _round_start_popup.visible)


## Покупка не состоялась из-за нехватки монет: плашка над аватаркой игрока.
func _show_insufficient_coins(player: PlayerData) -> void:
	var card := _find_player_card(player)
	if card != null:
		card.show_purchase_error(tr("Не хватает монет"))


## Находит карточку игрока в окнах команд по текущему составу.
func _find_player_card(player: PlayerData) -> TeamPlayerCard:
	for card in _team1_cards:
		if card.player == player:
			return card
	for card in _team2_cards:
		if card.player == player:
			return card
	return null


func _resolve_round() -> void:
	_clear_booster_info()
	_update_ui()
	await get_tree().create_timer(SCORING_PRE_DELAY).timeout
	if not _autoplay_running or not is_inside_tree():
		return
	var result := _match.finish_round()
	if result.is_empty():
		return
	var correction_text := ""
	if int(result.get("correction_team", 0)) != 0:
		correction_text = " correction=Team%d +%.1f%%" % [
			int(result.get("correction_team", 0)),
			float(result.get("correction_percent", 0.0)),
		]
	print("Round %d: Team1=%d Team2=%d%s%s" % [
		_match.round_number,
		result.get("team1_score", MatchState.START_SCORE),
		result.get("team2_score", MatchState.START_SCORE),
		" (draw)" if result.get("draw", false) else "",
		correction_text,
	])
	await _play_score_popup(result)
	if not _autoplay_running or not is_inside_tree():
		return
	var winners: Array[PlayerData] = []
	winners.assign(result.get("winners", []))
	var losers: Array[PlayerData] = []
	losers.assign(result.get("losers", []))
	var changes: Dictionary = result.get("player_changes", {})
	_booster_tooltip.hide_tooltip()
	_round_results_popup.show_results(winners, losers, changes)
	_show_mentor_round_results()
	await _round_results_popup.display_finished
	if not _autoplay_running or not is_inside_tree():
		return
	_update_ui()
	if _stop_after_round > 0 and _match.round_number >= _stop_after_round:
		print("AUTOPLAY STOP: after round %d" % _match.round_number)
		await get_tree().create_timer(GAME_OVER_HOLD).timeout
		if is_inside_tree():
			get_tree().quit()
		return
	await get_tree().create_timer(SCORING_DELAY).timeout
	if not _autoplay_running or not is_inside_tree():
		return
	if _match.is_game_over():
		_update_ui()
		return
	_match.start_round()
	_update_ui()
	# После исключения АФК-игроков в игре мог остаться один участник:
	# тогда раунд не начинается, а матч сразу завершается.
	if _match.is_game_over():
		return
	await _show_round_start()
	if not _autoplay_running or not is_inside_tree():
		return
	await get_tree().create_timer(ROUND_DELAY).timeout


## Показывает поп-ап «Раунд N» и ждёт его закрытия.
func _show_round_start() -> void:
	_clear_booster_info()
	_booster_tooltip.hide_tooltip()
	_round_start_popup.show_round(_match.round_number)
	await _round_start_popup.display_finished


## Показывает поп-ап подсчёта сначала для команды 1, затем для команды 2.
func _play_score_popup(result: Dictionary) -> void:
	_booster_tooltip.hide_tooltip()
	_purchase_popup.hide_popup()
	var bonuses: Dictionary = result.get("booster_bonuses", {})
	await _play_team_score(1, result, bonuses)
	if not _sequence_active():
		return
	await _play_team_score(2, result, bonuses)
	if not _sequence_active():
		return
	_score_popup.hide_popup()


## Идёт ли ещё показ игровой последовательности: в локальной игре — автопилот,
## в онлайн-режиме — сцена всё ещё на экране.
func _sequence_active() -> bool:
	if not is_inside_tree():
		return false
	return _online or _autoplay_running


## Применяет бонусы команды по одному: процент становится зелёным,
## а счёт набегает до значения с учётом этого бустера.
func _play_team_score(team: int, result: Dictionary, bonuses_by_player: Dictionary) -> void:
	var team_players := _match.get_team_players_in_turn_order(team)
	_score_popup.set_team_players(team_players, _match.catalog, bonuses_by_player)
	_score_popup.show_team(team)
	if team == 1:
		_show_mentor_scoring()
	var correction_team := int(result.get("correction_team", 0))
	var has_correction := correction_team == team
	var correction_percent := float(result.get("correction_percent", 0.0))
	var correction_multiplier := float(result.get("correction_multiplier", 1.0))
	if has_correction:
		_score_popup.set_correction(true, correction_percent, correction_multiplier)
	# Даём увидеть исходное состояние: 1 000 000 и все проценты белые.
	await get_tree().create_timer(SCORE_START_HOLD).timeout
	if not _sequence_active():
		return
	var base := float(MatchState.START_SCORE)
	var cumulative := 1.0
	for column_index in team_players.size():
		var player: PlayerData = team_players[column_index]
		var player_bonuses: Array = bonuses_by_player.get(player, [])
		for booster_index in player.boosters.size():
			# Пустой слот (бустер украден «Ключом») не показывается и не считается.
			if player.boosters[booster_index].is_empty():
				continue
			var bonus := float(player_bonuses[booster_index]) if booster_index < player_bonuses.size() else 0.0
			cumulative *= 1.0 + bonus / 100.0
			_score_popup.mark_bonus_applied(column_index, booster_index)
			var step_tween := _score_popup.animate_score(roundi(base * cumulative), SCORE_STEP_TIME)
			await step_tween.finished
			if not _sequence_active():
				return
	var animated_score := roundi(base * cumulative)
	if has_correction:
		_score_popup.mark_correction_applied()
		var corrected_score := roundi(base * cumulative * correction_multiplier)
		if corrected_score != animated_score:
			var correction_tween := _score_popup.animate_score(corrected_score, SCORE_STEP_TIME)
			await correction_tween.finished
			if not _sequence_active():
				return
		animated_score = corrected_score
	var target := int(result.get("team1_score" if team == 1 else "team2_score", MatchState.START_SCORE))
	if animated_score != target:
		var final_tween := _score_popup.animate_score(target, SCORE_STEP_TIME)
		await final_tween.finished
	if team == 1:
		_team1_score.score = target
	else:
		_team2_score.score = target
	await get_tree().create_timer(SCORE_TEAM_HOLD).timeout


func _update_ui() -> void:
	_round_number.text = str(max(1, _match.round_number))
	# В онлайн-режиме таймер приходит с сервера, в матче из лобби
	# стартует с полной длительности хода.
	if _online:
		if _match.phase == MatchState.Phase.PURCHASE and _online_timer > 0:
			_timer_label.text = _format_timer(_online_timer)
			_update_timer_color(_online_timer, _turn_seconds)
		else:
			_timer_label.text = "00"
			_reset_timer_color()
	elif _from_lobby and _match.phase == MatchState.Phase.PURCHASE \
			and not _match.is_auto_first_round():
		_timer_label.text = _format_timer(_turn_seconds)
		_update_timer_color(_turn_seconds, _turn_seconds)
	else:
		_timer_label.text = "00"
		_reset_timer_color()
	_update_info()
	_update_order_slots()
	_update_team_cards()
	_update_shop()
	_update_scores()


func _format_timer(seconds: int) -> String:
	return "%02d" % maxi(0, seconds)


## Красит цифры таймера: зелёный на старте хода, красный к нулю.
func _update_timer_color(seconds_left: int, total_seconds: int) -> void:
	var ratio := clampf(float(seconds_left) / float(maxi(total_seconds, 1)), 0.0, 1.0)
	var hue := lerpf(TIMER_HUE_END, TIMER_HUE_START, ratio)
	_timer_label.add_theme_color_override(
		"font_color", Color.from_hsv(hue, TIMER_SATURATION, TIMER_VALUE)
	)


## Вне активного хода таймер снова белый.
func _reset_timer_color() -> void:
	_timer_label.add_theme_color_override("font_color", Color.WHITE)


func _update_info() -> void:
	if _match.is_game_over():
		_turn_label.text = tr("ПОБЕДИТЕЛЬ")
		var winner := _match.game_winner
		_player_name.text = winner.nickname if winner != null else "—"
		_player_name.add_theme_color_override("font_color", winner.nick_color if winner != null else Color.WHITE)
		return
	if _match.phase == MatchState.Phase.SCORING:
		if _match.round_resolved:
			if _match.is_draw:
				_turn_label.text = tr("НИЧЬЯ")
			else:
				var winning_team := 1 if _match.team_scores[1] > _match.team_scores[2] else 2
				_turn_label.text = tr("ПОБЕДА КОМАНДЫ %d") % winning_team
		else:
			_turn_label.text = tr("ПОДСЧЁТ ОЧКОВ")
		_player_name.text = "—"
		_player_name.add_theme_color_override("font_color", Color.WHITE)
		return
	var current := _match.get_current_player()
	if _match.is_auto_first_round():
		_turn_label.text = tr("АВТОПОКУПКА")
		_player_name.text = current.nickname if current != null else "—"
		_player_name.add_theme_color_override("font_color", current.nick_color if current != null else Color.WHITE)
		return
	_turn_label.text = tr("ХОД ИГРОКА")
	_player_name.text = current.nickname if current != null else "—"
	_player_name.add_theme_color_override("font_color", current.nick_color if current != null else Color.WHITE)


func _update_order_slots() -> void:
	for index in _order_slots.size():
		var slot = _order_slots[index]
		if index < _match.turn_order.size():
			var player: PlayerData = _match.turn_order[index]
			slot.visible = true
			slot.modulate.a = 1.0
			slot.player = player
			slot.active = _match.phase == MatchState.Phase.PURCHASE and index == _match.turn_index
			# В свой ход аватар цветной, у остальных ЧБ. Во время подсчёта
			# очков активного игрока нет — все остаются цветными.
			slot.avatar_grayscale = _match.phase == MatchState.Phase.PURCHASE and index != _match.turn_index
		else:
			# Слот остаётся в ряду прозрачным: карточки игроков сохраняют
			# свою ширину, а на месте выбывших остаётся пустое место.
			slot.clear()
			slot.visible = true
			slot.modulate.a = 0.0


func _update_team_cards() -> void:
	_fill_team_cards(_team1_cards, _match.get_team_players_in_turn_order(1))
	_fill_team_cards(_team2_cards, _match.get_team_players_in_turn_order(2))


func _fill_team_cards(cards: Array, team_players: Array[PlayerData]) -> void:
	for index in cards.size():
		var card = cards[index]
		if index < team_players.size():
			var player: PlayerData = team_players[index]
			card.visible = true
			card.player = player
			card.booster_icons = _booster_icons_for(player)
			card.booster_prices = _booster_prices_for(player)
			card.booster_colors = _booster_colors_for(player)
			card.booster_names = _booster_names_for(player)
			card.booster_descriptions = _booster_descriptions_for(player)
			card.highlighted_booster_index = _match.get_last_purchase_index(player)
			var is_current := player == _match.get_current_player()
			card.active = is_current
			# В свой ход аватар цветной, у остальных ЧБ. Во время подсчёта
			# очков активного игрока нет — все остаются цветными.
			card.avatar_grayscale = _match.phase == MatchState.Phase.PURCHASE and not is_current
		else:
			card.clear()
			card.visible = false


func _booster_icons_for(player: PlayerData) -> Array[Texture2D]:
	var icons: Array[Texture2D] = []
	for booster_id in player.boosters:
		var data: BoosterData = _match.catalog.get(booster_id)
		icons.append(data.icon if data != null else null)
	return icons


func _booster_prices_for(player: PlayerData) -> Array[int]:
	var prices: Array[int] = []
	for booster_id in player.boosters:
		var data: BoosterData = _match.catalog.get(booster_id)
		prices.append(data.price if data != null else 0)
	return prices


func _booster_colors_for(player: PlayerData) -> Array[int]:
	var colors: Array[int] = []
	for booster_id in player.boosters:
		var data: BoosterData = _match.catalog.get(booster_id)
		colors.append(data.colors if data != null else 0)
	return colors


func _booster_names_for(player: PlayerData) -> Array[String]:
	var names: Array[String] = []
	for booster_id in player.boosters:
		var data: BoosterData = _match.catalog.get(booster_id)
		names.append(tr(data.display_name) if data != null else "")
	return names


func _booster_descriptions_for(player: PlayerData) -> Array[String]:
	var descriptions: Array[String] = []
	for booster_id in player.boosters:
		var data: BoosterData = _match.catalog.get(booster_id)
		descriptions.append(tr(data.description) if data != null else "")
	return descriptions


func _update_shop() -> void:
	for index in _shop_slots.size():
		var slot = _shop_slots[index]
		slot.booster_number = index + 1
		var booster: BoosterData = _match.shop[index] if index < _match.shop.size() else null
		if booster != null:
			slot.show_card()
			slot.booster = booster
		else:
			slot.clear()


func _update_scores() -> void:
	_team1_score.score = int(_match.team_scores.get(1, MatchState.START_SCORE))
	_team2_score.score = int(_match.team_scores.get(2, MatchState.START_SCORE))


## Подсказка ?XY: X — сквозной номер игрока на экране, Y — номер его
## бустера. Команду может отправить любой зритель, пока тикает таймер.
func _try_show_booster_info(text: String) -> void:
	if not _from_lobby or not _awaiting_command:
		return
	if _match.phase != MatchState.Phase.PURCHASE:
		return
	var parsed := _match.parse_booster_info_command(text)
	if parsed.is_empty():
		return
	var team := int(parsed.get("team", 0))
	var booster := parsed.get("booster") as BoosterData
	if (team != 1 and team != 2) or booster == null:
		return
	_enqueue_booster_info(team, booster)
	_show_mentor_booster_info(team)


func _enqueue_booster_info(team: int, booster: BoosterData) -> void:
	_booster_info_queue.append({"team": team, "booster": booster})
	if _booster_info_running:
		return
	_booster_info_running = true
	_run_booster_info_queue(_booster_info_generation)


## Показывает подсказки по очереди, по 6 секунд на бустер.
func _run_booster_info_queue(generation: int) -> void:
	while generation == _booster_info_generation and not _booster_info_queue.is_empty():
		var info: Dictionary = _booster_info_queue.pop_front()
		var frame: TeamScoreFrame = _team1_score if int(info.get("team", 1)) == 1 else _team2_score
		frame.show_booster(info.get("booster") as BoosterData)
		await get_tree().create_timer(BOOSTER_INFO_HOLD).timeout
		if generation != _booster_info_generation or not is_inside_tree():
			return
		frame.hide_booster()
	if generation == _booster_info_generation:
		_booster_info_running = false


## Скрывает подсказки и очищает очередь: ход закончился или сменилась фаза.
func _clear_booster_info() -> void:
	_booster_info_generation += 1
	_booster_info_queue.clear()
	_booster_info_running = false
	_team1_score.hide_booster()
	_team2_score.hide_booster()


# --- Наставник ---------------------------------------------------------------

## Режим наставника работает в матче из лобби и в онлайн-клиенте, но не
## в демо-автопилке при прямом запуске game.tscn.
func _mentor_mode_available() -> bool:
	return _online or _from_lobby


func _show_mentor_step(step: String, text: String, highlight: Control) -> void:
	if not _mentor_mode_available():
		return
	if not MentorState.should_show(step):
		return
	MentorState.mark_seen(step)
	_mentor_hint.show_hint(text, highlight)


func _on_round_start_popup_finished() -> void:
	_maybe_show_mentor_first_turn()


## Первый ход: показываем, чем игрок действует в магазине.
func _maybe_show_mentor_first_turn() -> void:
	if not _mentor_mode_available():
		return
	if not MentorState.should_show(MentorState.STEP_GAME_FIRST_TURN):
		return
	if _match.phase != MatchState.Phase.PURCHASE or _match.is_auto_first_round():
		return
	if _match.get_current_player() == null:
		return
	if _round_start_popup.visible or _purchase_popup.visible \
			or _score_popup.visible or _round_results_popup.visible:
		return
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_TURN,
		tr("Ход игрока: он пишет !N, чтобы купить бустер, или !0, чтобы пропустить ход."),
		_shop_window
	)


func _maybe_show_mentor_first_purchase(player: PlayerData) -> void:
	if not MentorState.should_show(MentorState.STEP_GAME_FIRST_PURCHASE):
		return
	var card := _find_player_card(player)
	if card == null:
		return
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_PURCHASE,
		tr("Бустер куплен и останется у игрока. Он увеличит счёт его команды или даст другие бонусы."),
		card
	)


func _show_mentor_booster_info(team: int) -> void:
	var frame: Control = _team1_score if team == 1 else _team2_score
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_BOOSTER_INFO,
		tr("Команда ?XY показывает бустер игрока в нижней рамке его команды."),
		frame
	)


func _show_mentor_timeout() -> void:
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_TIMEOUT,
		tr("Время вышло. В Настройках матча Вы можете решить, как поступать с АФК игроком"),
		_info_window
	)


func _show_mentor_scoring() -> void:
	var highlight := _score_popup.get_node_or_null(
		"Card/Content/ScoreContent/ScoreLabel"
	) as Control
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_SCORING,
		tr("Подсчёт очков: бустеры игроков увеличивают счёт команды."),
		highlight if highlight != null else _score_popup
	)


func _show_mentor_round_results() -> void:
	var highlight := _round_results_popup.get_node_or_null(
		"Card/Content/Results/WinnersSection"
	) as Control
	_show_mentor_step(
		MentorState.STEP_GAME_FIRST_ROUND_RESULTS,
		tr("Итоги раунда: победители получают победу и монеты, проигравшие — монеты."),
		highlight if highlight != null else _round_results_popup
	)


# --- Онлайн-режим ------------------------------------------------------------

## Подключается к состоянию сервера и собирает каталог бустеров для карточек.
func _setup_online() -> void:
	for booster in _load_boosters():
		_online_catalog[booster.id] = booster
	NetworkClient.state_received.connect(_on_network_state)
	NetworkClient.event_received.connect(_on_network_event)
	NetworkClient.timer_tick.connect(_on_network_timer)
	var state := NetworkClient.state
	if state.is_empty():
		return
	_online_state_count += 1
	_ingest_online_state(state)
	_update_ui()
	# Сервер присылает событие начала раунда сразу после состояния, но сцена
	# игры создаётся на кадр позже и может его не застать. Первый раунд
	# показываем сами, если матч только начался.
	var match_data: Dictionary = state.get("match", {})
	if int(match_data.get("round", 0)) == 1 \
			and str(match_data.get("phase", "")) == "purchase" \
			and int(match_data.get("timer", 0)) == 0:
		_round_start_popup.show_round(1)
	_maybe_show_mentor_first_turn()


## Обновляет зеркало состояния матча из данных сервера. Сами правила
## считает сервер, клиент только показывает.
func _ingest_online_state(state: Dictionary) -> void:
	_turn_seconds = clampi(
		int(state.get("turn_seconds", DEFAULT_TURN_SECONDS)), MIN_TURN_SECONDS, MAX_TURN_SECONDS
	)
	_match.first_round_mode = int(state.get("first_round_mode", MatchState.FirstRoundMode.MANUAL))
	var players_in: Array = state.get("players", [])
	var view_players: Array[PlayerData] = []
	for player_data in players_in:
		if typeof(player_data) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = player_data
		var player_id := str(info.get("id", ""))
		if player_id.is_empty():
			continue
		var player := _online_players.get(player_id) as PlayerData
		if player == null:
			player = PlayerData.new()
			_online_players[player_id] = player
		player.twitch_login = str(info.get("login", ""))
		player.nickname = str(info.get("nickname", ""))
		player.team = int(info.get("team", 0))
		player.coins = int(info.get("coins", 0))
		# Победы в онлайн-режиме приходят готовым числом.
		player.round_history.clear()
		player.bonus_wins = int(info.get("wins", 0))
		player.boosters.clear()
		for booster_id in info.get("boosters", []):
			player.boosters.append(str(booster_id))
		player.booster_rounds.clear()
		player.turn_number = int(info.get("turn", 0))
		player.turn_excluded = bool(info.get("excluded", false))
		player.eliminated = bool(info.get("eliminated", false))
		player.nick_color = NetProtocol.color_from_hex(str(info.get("color", "")))
		var avatar_index := int(info.get("avatar_index", 0))
		player.avatar_slot = int(info.get("avatar_slot", 0))
		player.avatar_index = avatar_index
		player.avatar = PlayerAvatars.get_avatar_by_number(avatar_index)
		if player.avatar == null and bool(info.get("avatar", false)):
			player.avatar = DEFAULT_AVATAR
		view_players.append(player)
	_match.players.assign(view_players)

	var match_data: Dictionary = state.get("match", {})
	if match_data.is_empty():
		return
	_match.catalog = _online_catalog
	_match.round_number = int(match_data.get("round", 0))
	_match.turn_index = int(match_data.get("turn_index", 0))
	_match.round_resolved = bool(match_data.get("resolved", false))
	_match.is_draw = bool(match_data.get("draw", false))
	_match.team_scores = {
		1: int(match_data.get("score1", MatchState.START_SCORE)),
		2: int(match_data.get("score2", MatchState.START_SCORE)),
	}
	_online_timer = int(match_data.get("timer", 0))

	var order: Array[PlayerData] = []
	for player_id in match_data.get("order", []):
		var ordered := _online_players.get(str(player_id)) as PlayerData
		if ordered != null:
			order.append(ordered)
	_match.turn_order.assign(order)

	_match.shop.clear()
	# Пустой id — купленный слот: сохраняем позицию, чтобы номера карточек
	# и команды чата !1–!8 совпадали с сервером.
	for booster_id in match_data.get("shop", []):
		_match.shop.append(_online_catalog.get(str(booster_id)) as BoosterData)

	_match.last_purchase_player = _online_players.get(
		str(match_data.get("last_player", "")), null
	) as PlayerData
	_match.last_purchase_index = int(match_data.get("last_index", -1))
	_match.last_purchase_id = ""
	_match.game_winner = _online_players.get(
		str(match_data.get("winner", "")), null
	) as PlayerData

	match str(match_data.get("phase", "purchase")):
		"scoring":
			_match.phase = MatchState.Phase.SCORING
		"game_over":
			_match.phase = MatchState.Phase.GAME_OVER
		_:
			_match.phase = MatchState.Phase.PURCHASE


func _on_network_state(state: Dictionary) -> void:
	if str(state.get("phase", "")) != "game":
		_clear_booster_info()
		return
	var turn_marker := _online_turn_marker()
	_online_state_count += 1
	_ingest_online_state(state)
	# Смена аватара по !avatar видна сразу, даже если сейчас идёт поп-ап.
	_refresh_avatars()
	if turn_marker != _online_turn_marker():
		_clear_booster_info()
	var match_data: Dictionary = state.get("match", {})
	if str(match_data.get("phase", "")) == "scoring":
		_online_scoring_active = true
	if _online_event_running or _online_draining:
		return
	# Состояние до наград можно показать: на экране ещё нет итогов раунда.
	# Состояние с наградами ждёт поп-апа подсчёта очков.
	if _online_scoring_active and _match.round_resolved:
		return
	_update_ui()


func _on_network_timer(seconds: int) -> void:
	_online_timer = maxi(0, seconds)
	if not _online_scoring_active and not _online_event_running \
			and _match.phase == MatchState.Phase.PURCHASE:
		_timer_label.text = _format_timer(_online_timer)
		if _online_timer > 0:
			_update_timer_color(_online_timer, _turn_seconds)
		else:
			_reset_timer_color()


## Отпечаток текущего хода: при его смене подсказки ?XY сбрасываются.
func _online_turn_marker() -> String:
	return "%d/%d/%d" % [_match.round_number, _match.turn_index, _match.phase]


func _on_network_event(event_name: String, data: Dictionary) -> void:
	# Подсказки ?XY показываются сразу и не задерживают анимации покупки
	# и подсчёта очков.
	if event_name == "booster_info":
		_handle_online_booster_info(data)
		return
	# Неудачная покупка показывается сразу и не задерживает ход.
	if event_name == "purchase_error":
		_handle_online_purchase_error(data)
		return
	_online_event_queue.append({"e": event_name, "d": data})
	_drain_online_events()


## События сервера проигрываются строго по одному, чтобы анимации не
## накладывались друг на друга.
func _drain_online_events() -> void:
	if _online_draining:
		return
	_online_draining = true
	while not _online_event_queue.is_empty() and is_inside_tree():
		var entry: Dictionary = _online_event_queue.pop_front()
		_online_event_running = true
		await _handle_online_event(str(entry.get("e", "")), entry.get("d", {}))
		_online_event_running = false
	_online_draining = false
	_maybe_show_mentor_first_turn()
	if is_inside_tree() and not _online_scoring_active:
		_update_ui()


func _handle_online_event(event_name: String, data: Dictionary) -> void:
	match event_name:
		"round_start":
			await _handle_online_round_start(data)
		"purchase":
			await _handle_online_purchase(data)
		"scoring":
			await _handle_online_scoring(data)
		"round_results":
			await _handle_online_round_results(data)


## Подсказка ?XY приходит с сервера: бустер уже найден по номеру игрока
## и ячейки, клиент только показывает его в нижней рамке команды.
func _handle_online_booster_info(data: Dictionary) -> void:
	if _match.phase != MatchState.Phase.PURCHASE:
		return
	# Ход уже завершён и проигрывается анимация — подсказка не нужна.
	if _online_event_running or _online_scoring_active:
		return
	var booster := _online_catalog.get(str(data.get("booster", ""))) as BoosterData
	if booster == null:
		return
	var team := int(data.get("team", 0))
	if team != 1 and team != 2:
		return
	_enqueue_booster_info(team, booster)
	_show_mentor_booster_info(team)


## Сервер сообщил, что покупка не прошла. Сейчас причина одна — монеты.
func _handle_online_purchase_error(data: Dictionary) -> void:
	if str(data.get("reason", "")) != "coins":
		return
	if _match.phase != MatchState.Phase.PURCHASE:
		return
	var player := _online_players.get(str(data.get("player", "")), null) as PlayerData
	if player == null:
		return
	_show_insufficient_coins(player)


func _handle_online_round_start(data: Dictionary) -> void:
	_online_scoring_active = false
	_clear_booster_info()
	_update_ui()
	var round_number := int(data.get("round", _match.round_number))
	if round_number <= 0:
		return
	_booster_tooltip.hide_tooltip()
	_round_start_popup.show_round(round_number)
	await _round_start_popup.display_finished


func _handle_online_purchase(data: Dictionary) -> void:
	_clear_booster_info()
	var buyer := _online_players.get(str(data.get("buyer", "")), null) as PlayerData
	if buyer == null:
		return
	var acquired_id := str(data.get("acquired", ""))
	var acquired := _online_catalog.get(acquired_id) as BoosterData
	if acquired == null:
		return
	var shop_index := int(data.get("shop_slot", -1))
	var shop_slot = null
	if shop_index >= 0 and shop_index < _shop_slots.size():
		shop_slot = _shop_slots[shop_index]
	var target_index := int(data.get("target_index", -1))
	var buyer_card := _find_player_card(buyer)
	var state_mark := _online_state_count
	# До приземления карточка покупателя уже знает, какой бустер появится.
	if buyer_card != null and target_index >= 0:
		while buyer.boosters.size() <= target_index:
			buyer.boosters.append("")
		buyer.boosters[target_index] = acquired_id
	if bool(data.get("auto", false)):
		# Автопокупка первого раунда: без анимации доставки, сразу поп-ап.
		_booster_tooltip.hide_tooltip()
		_refresh_buyer_card(buyer)
		if buyer_card != null:
			buyer_card.highlighted_booster_index = target_index
	else:
		await _play_purchase_animation(shop_slot, buyer_card, buyer, acquired, target_index)
	if not is_inside_tree():
		return
	_purchase_popup.show_purchase(
		buyer.avatar,
		buyer.nickname,
		buyer.nick_color,
		tr(acquired.display_name),
		acquired.icon,
		tr(acquired.description),
	)
	await _purchase_popup.display_finished
	if not is_inside_tree():
		return
	# Ждём состояние после покупки: оно приходит позже анимации и содержит
	# очищенный слот магазина и ход следующего игрока.
	if _online_state_count == state_mark:
		await _wait_for_online_state(state_mark, 2.0)
	# Если раунд уже завершён, итоги покажет поп-ап подсчёта очков,
	# а не обновление игрового экрана.
	if is_inside_tree() and not _match.round_resolved:
		_update_ui()
	if not bool(data.get("auto", false)):
		if bool(data.get("timeout", false)):
			_show_mentor_timeout()
		else:
			_maybe_show_mentor_first_purchase(buyer)


func _wait_for_online_state(mark: int, timeout: float) -> void:
	var left := timeout
	while is_inside_tree() and _online_state_count == mark and left > 0.0:
		await get_tree().create_timer(0.05).timeout
		left -= 0.05


func _handle_online_scoring(data: Dictionary) -> void:
	_online_scoring_active = true
	_clear_booster_info()
	var bonuses := _online_bonuses_by_player(data.get("bonuses", {}))
	var result := {
		"team1_score": int(data.get("team1_score", MatchState.START_SCORE)),
		"team2_score": int(data.get("team2_score", MatchState.START_SCORE)),
		"draw": bool(data.get("draw", false)),
		"correction_team": int(data.get("correction_team", 0)),
		"correction_percent": float(data.get("correction_percent", 0.0)),
		"correction_multiplier": float(data.get("correction_multiplier", 1.0)),
		"booster_bonuses": bonuses,
	}
	await _play_score_popup(result)


func _handle_online_round_results(data: Dictionary) -> void:
	_clear_booster_info()
	var winners: Array[PlayerData] = []
	for player_id in data.get("winners", []):
		var player := _online_players.get(str(player_id), null) as PlayerData
		if player != null:
			winners.append(player)
	var losers: Array[PlayerData] = []
	for player_id in data.get("losers", []):
		var player := _online_players.get(str(player_id), null) as PlayerData
		if player != null:
			losers.append(player)
	var changes_in: Dictionary = data.get("changes", {})
	var changes := {}
	for player_id in changes_in.keys():
		var player := _online_players.get(str(player_id), null) as PlayerData
		if player == null:
			continue
		var change: Dictionary = changes_in[player_id]
		changes[player] = change
		player.coins = int(change.get("coins_after", player.coins))
		player.round_history.clear()
		player.bonus_wins = int(change.get("wins_after", player.wins))
	_booster_tooltip.hide_tooltip()
	_round_results_popup.show_results(winners, losers, changes)
	_show_mentor_round_results()
	await _round_results_popup.display_finished
	_online_scoring_active = false
	if is_inside_tree():
		_update_ui()


func _online_bonuses_by_player(raw: Dictionary) -> Dictionary:
	var bonuses := {}
	for player_id in raw.keys():
		var player := _online_players.get(str(player_id), null) as PlayerData
		if player != null:
			bonuses[player] = raw[player_id]
	return bonuses


## Читает --stop-after-round=N из аргументов после «--».
func _read_stop_after_round() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stop-after-round="):
			return max(0, int(arg.get_slice("=", 1)))
	return 0


## Читает --players=N из аргументов после «--» (от 2 до 8).
func _read_players_count() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--players="):
			return clampi(int(arg.get_slice("=", 1)), 2, PLAYERS_COUNT)
	return PLAYERS_COUNT


## Читает --turn-delay=SECONDS из аргументов после «--».
func _read_turn_delay() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--turn-delay="):
			return clampf(float(arg.get_slice("=", 1)), 0.5, 30.0)
	return TURN_DELAY


func _load_players() -> Array[PlayerData]:
	var result: Array[PlayerData] = []
	for index in _players_count:
		var path := "res://resources/players/player_%d.tres" % (index + 1)
		var resource := load(path) as PlayerData
		if resource == null:
			push_warning("Player resource not found: %s" % path)
			continue
		var player := resource.duplicate(true) as PlayerData
		if player != null:
			result.append(player)
	return result


func _load_boosters() -> Array[BoosterData]:
	return NetProtocol.load_all_boosters()


## Принимает команды из чата: !reset от стримера (логин совпадает с каналом)
## в любой момент игры, а !1–!8 и !0 — только от текущего игрока в его ход.
func _on_chat_message(login: String, display_name: String, user_id: String, text: String) -> void:
	if _from_lobby and not _resetting and text.strip_edges().to_lower() == "!reset" and _is_streamer(login):
		_reset_to_lobby()
		return
	# !avatar работает у любого зарегистрированного игрока в любой момент игры.
	if _from_lobby and not _resetting and text.strip_edges().to_lower() == AVATAR_COMMAND:
		_cycle_player_avatar(login, user_id)
		return
	if _from_lobby and _awaiting_command and text.strip_edges().begins_with("?"):
		_try_show_booster_info(text)
		return
	if not _from_lobby or not _awaiting_command:
		return
	if _match.phase != MatchState.Phase.PURCHASE:
		return
	var player := _match.get_current_player()
	if player == null or not _is_current_player_message(player, login, user_id):
		return
	var command := text.strip_edges()
	if command == "!0":
		_pending_command = {"type": "skip"}
		_awaiting_command = false
		print("CHAT: %s skips (!0)" % player.nickname)
		return
	if command.length() != 2 or not command.begins_with("!"):
		return
	var digit := command.substr(1)
	if not digit.is_valid_int():
		return
	var slot_number := int(digit)
	if slot_number < 1 or slot_number > _match.shop.size():
		return
	var slot_index := slot_number - 1
	var booster: BoosterData = _match.shop[slot_index]
	if booster == null:
		return
	if booster.price > player.coins:
		_show_insufficient_coins(player)
		print("CHAT: %s не хватает монет на !%d" % [player.nickname, slot_number])
		return
	if not _match.can_buy_slot(slot_index):
		return
	_pending_command = {"type": "buy", "slot": slot_index}
	_awaiting_command = false
	print("CHAT: %s buys !%d" % [player.nickname, slot_number])


## Пишет ли стример канала: его логин совпадает с названием канала.
func _is_streamer(login: String) -> bool:
	var channel := SessionConfig.channel.strip_edges().to_lower()
	if channel.is_empty():
		return false
	return login.strip_edges().to_lower() == channel


## !avatar: переключает аватар зарегистрированного игрока на следующий в наборе.
func _cycle_player_avatar(login: String, user_id: String) -> void:
	var player := _find_player_by_chat(login, user_id)
	if player == null or not player.cycle_avatar_index():
		return
	player.avatar = PlayerAvatars.get_avatar_by_number(player.avatar_index)
	if player.avatar == null:
		player.avatar = DEFAULT_AVATAR
	_refresh_avatars()
	print("CHAT: %s сменил аватар на #%d (!avatar)" % [player.nickname, player.avatar_index])


func _find_player_by_chat(login: String, user_id: String) -> PlayerData:
	var uid := user_id.strip_edges()
	if not uid.is_empty():
		for player in _match.players:
			if player.twitch_id == uid:
				return player
	var login_lower := login.strip_edges().to_lower()
	if login_lower.is_empty():
		return null
	for player in _match.players:
		if player.twitch_login == login_lower:
			return player
	return null


## Обновляет только аватары на карточках, не перестраивая остальной UI.
func _refresh_avatars() -> void:
	for slot in _order_slots:
		if slot.player != null:
			slot.avatar_texture = slot.player.avatar
	for card in _team1_cards:
		if card.player != null:
			card.avatar_texture = card.player.avatar
	for card in _team2_cards:
		if card.player != null:
			card.avatar_texture = card.player.avatar


## Возвращает в лобби: очищает игроков, настройки сохраняет; чат остаётся подключённым.
func _reset_to_lobby() -> void:
	if _resetting:
		return
	_resetting = true
	_autoplay_running = false
	_awaiting_command = false
	_pending_command = {}
	_clear_booster_info()
	SessionConfig.players.clear()
	print("GAME: !reset от стримера, игроки очищены, возврат в лобби")
	get_tree().call_deferred("change_scene_to_file", LOBBY_SCENE)


## Совпадает ли сообщение чата с текущим игроком. Основной ключ — Twitch ID,
## запасной — логин (например, если в одном из сообщений не было user-id).
func _is_current_player_message(player: PlayerData, login: String, user_id: String) -> bool:
	var uid := user_id.strip_edges()
	if not uid.is_empty() and player.twitch_id == uid:
		return true
	var login_lower := login.strip_edges().to_lower()
	if not player.twitch_login.is_empty():
		return player.twitch_login == login_lower
	return player.twitch_id == login_lower


func _on_chat_disconnected() -> void:
	if _from_lobby:
		print("GAME CHAT: соединение потеряно, ходы пойдут по таймеру")


func _on_chat_error(code: String) -> void:
	if _from_lobby:
		print("GAME CHAT ERROR: %s" % TwitchChat.error_text(code, ChatService.get_channel()))
