class_name MatchState
extends RefCounted

## Состояние матча: пул бустеров, магазин, раунды, команды, очередь ходов,
## покупки, подсчёт очков и конец игры.

enum Phase {
	PURCHASE,
	SCORING,
	GAME_OVER,
}

## Принцип формирования очереди хода со второго раунда.
## COINS_THEN_WINS — больше монет, затем меньше побед;
## WINS_THEN_COINS — меньше побед, затем больше монет.
enum TurnOrderMode {
	COINS_THEN_WINS,
	WINS_THEN_COINS,
}

## Что делать с игроком, у которого истёк таймер хода.
## RANDOM_PURCHASE — случайная доступная покупка; SKIP — пропуск хода;
## ELIMINATE — пропуск хода и исключение из игры со следующего раунда.
enum AfkMode {
	RANDOM_PURCHASE,
	SKIP,
	ELIMINATE,
}

## Как проходит первый раунд.
## MANUAL — обычные ходы и магазин; AUTO — пустой магазин и автопокупка
## по одному случайному бустеру из пула каждому игроку.
enum FirstRoundMode {
	MANUAL,
	AUTO,
}

## Как формируются команды.
## CHANGE_EACH_ROUND — случайное деление в начале каждого раунда;
## STATIC — случайное деление только в первом раунде, дальше составы не меняются.
enum TeamMode {
	CHANGE_EACH_ROUND,
	STATIC,
}

const START_SCORE := 1000000
const START_COINS := 6
const MIN_START_COINS := 6
const MAX_START_COINS := 27
const MAX_ROUNDS := 9
const WIN_TARGET := 5
const MAX_SHOP_SIZE := 8

var players: Array[PlayerData] = []
var pool: Array[BoosterData] = []
var shop: Array[BoosterData] = []
## Снимок пула на начало автоматического первого раунда: автопокупки
## выбирают бустеры только из него, а возвращённые копии особых бустеров
## становятся доступны со следующего раунда, как и в обычном магазине.
var _auto_pool: Array[BoosterData] = []
var catalog: Dictionary = {}
var shop_size: int = 8
var turn_order_mode: int = TurnOrderMode.COINS_THEN_WINS
var afk_mode: int = AfkMode.RANDOM_PURCHASE
var first_round_mode: int = FirstRoundMode.MANUAL
var team_mode: int = TeamMode.CHANGE_EACH_ROUND
var round_number: int = 0
var turn_order: Array[PlayerData] = []
var turn_index: int = 0
var phase: int = Phase.PURCHASE
var round_resolved: bool = false
var team_scores: Dictionary = {1: START_SCORE, 2: START_SCORE}
var previous_losers: Array[PlayerData] = []
var winners: Array[PlayerData] = []
var losers: Array[PlayerData] = []
var is_draw: bool = false
var game_winner: PlayerData = null
## Последний купленный в матче бустер: игрок и индекс в его списке.
var last_purchase_player: PlayerData = null
var last_purchase_index: int = -1
## id последнего купленного в игре бустера, даже если он не занял слот.
var last_purchase_id: String = ""
## Время начала матча в миллисекундах и число целых минут, зафиксированное
## на начало текущего подсчёта очков.
var match_start_msec: int = 0
var scoring_match_minutes: int = 0
## Игроки, которые провалили ход по таймеру в режиме ELIMINATE и будут
## исключены в начале следующего раунда.
var _pending_afk_elimination: Array[PlayerData] = []


## Подготавливает матч: сбрасывает игроков и собирает пул бустеров.
func setup(
	new_players: Array[PlayerData],
	all_boosters: Array[BoosterData],
	new_shop_size: int = 8,
	new_starting_coins: int = START_COINS,
	new_turn_order_mode: int = TurnOrderMode.COINS_THEN_WINS,
	new_afk_mode: int = AfkMode.RANDOM_PURCHASE,
	new_first_round_mode: int = FirstRoundMode.MANUAL,
	new_team_mode: int = TeamMode.CHANGE_EACH_ROUND
) -> void:
	players.assign(new_players)
	if new_turn_order_mode == TurnOrderMode.WINS_THEN_COINS:
		turn_order_mode = TurnOrderMode.WINS_THEN_COINS
	else:
		turn_order_mode = TurnOrderMode.COINS_THEN_WINS
	afk_mode = _normalize_afk_mode(new_afk_mode)
	first_round_mode = _normalize_first_round_mode(new_first_round_mode)
	team_mode = _normalize_team_mode(new_team_mode)
	pool.clear()
	_auto_pool.clear()
	for booster in all_boosters:
		pool.append(booster)
	shop_size = clampi(new_shop_size, 1, MAX_SHOP_SIZE)
	catalog.clear()
	for booster in all_boosters:
		if booster == null or booster.id.is_empty():
			continue
		catalog[booster.id] = booster
	round_number = 0
	turn_index = 0
	phase = Phase.PURCHASE
	round_resolved = false
	game_winner = null
	last_purchase_player = null
	last_purchase_index = -1
	last_purchase_id = ""
	previous_losers.clear()
	winners.clear()
	losers.clear()
	is_draw = false
	_pending_afk_elimination.clear()
	team_scores = {1: START_SCORE, 2: START_SCORE}
	match_start_msec = Time.get_ticks_msec()
	scoring_match_minutes = 0
	# У каждого игрока свой цвет ника: палитра из 8 цветов без повторов.
	for index in players.size():
		var player := players[index]
		player.nick_color = PlayerData.NICK_COLORS[index % PlayerData.NICK_COLORS.size()]
		player.coins = clampi(new_starting_coins, MIN_START_COINS, MAX_START_COINS)
		player.boosters.clear()
		player.booster_rounds.clear()
		player.round_history.clear()
		player.round_purchases.clear()
		player.team = 0
		player.turn_number = 0
		player.turn_excluded = false
		player.eliminated = false
		player.bonus_wins = 0
		player.explicit_skips = 0


## Ограничивает режим АФК тремя допустимыми значениями.
func _normalize_afk_mode(mode: int) -> int:
	if mode == AfkMode.SKIP or mode == AfkMode.ELIMINATE:
		return mode
	return AfkMode.RANDOM_PURCHASE


## Ограничивает режим первого раунда двумя допустимыми значениями.
func _normalize_first_round_mode(mode: int) -> int:
	return mode if mode == FirstRoundMode.AUTO else FirstRoundMode.MANUAL


## Ограничивает режим команд двумя допустимыми значениями.
func _normalize_team_mode(mode: int) -> int:
	return mode if mode == TeamMode.STATIC else TeamMode.CHANGE_EACH_ROUND


## Идёт ли автоматический первый раунд.
func is_auto_first_round() -> bool:
	return round_number == 1 and first_round_mode == FirstRoundMode.AUTO


## Начинает новый раунд: команды, очередь хода и магазин.
func start_round() -> void:
	if phase == Phase.GAME_OVER or game_winner != null:
		return
	round_number += 1
	if round_number > MAX_ROUNDS:
		game_winner = _choose_winner_by_wins(players)
		phase = Phase.GAME_OVER
		return
	# АФК-игроки исключаются именно со следующего раунда: в раунде, где
	# истёк их таймер, они ещё считаются обычными участниками.
	_apply_pending_eliminations()
	var active_players := _get_active_players()
	if active_players.size() <= 1:
		# Остался один — он победитель. Не осталось никого — побеждает тот,
		# у кого больше побед, затем монет, затем случайный из лидеров.
		game_winner = active_players[0] if not active_players.is_empty() else _choose_winner_by_wins(players)
		phase = Phase.GAME_OVER
		return
	# При постоянных командах состав задаётся только в первом раунде.
	# Выбывшие за АФК всё равно убираются из команды и очереди.
	if team_mode == TeamMode.CHANGE_EACH_ROUND or round_number == 1:
		_assign_teams()
	else:
		_clear_eliminated_teams()
	_build_turn_order()
	if is_auto_first_round():
		# В автоматическом первом раунде магазин пустой: каждый игрок
		# получает случайный бустер прямо из пула.
		shop.clear()
		_auto_pool.assign(pool)
	else:
		_auto_pool.clear()
		_form_shop()
	turn_index = 0
	# Если ходить некому, раунд сразу переходит к подсчёту очков.
	phase = Phase.PURCHASE if not turn_order.is_empty() else Phase.SCORING
	round_resolved = false
	team_scores = {1: START_SCORE, 2: START_SCORE}
	winners.clear()
	losers.clear()
	is_draw = false


func get_current_player() -> PlayerData:
	if phase != Phase.PURCHASE:
		return null
	if turn_index < 0 or turn_index >= turn_order.size():
		return null
	return turn_order[turn_index]


func get_team_players(team: int) -> Array[PlayerData]:
	var result: Array[PlayerData] = []
	for player in players:
		if player.eliminated:
			continue
		if player.team == team:
			result.append(player)
	return result


## Игроки команды в порядке их хода в текущем раунде: по turn_order,
## затем исключённые из очереди (turn_number == 0) в конце.
func get_team_players_in_turn_order(team: int) -> Array[PlayerData]:
	if turn_order.is_empty():
		return get_team_players(team)
	var result: Array[PlayerData] = []
	for player in turn_order:
		if player.team == team:
			result.append(player)
	for player in players:
		if player.eliminated:
			continue
		if player.team == team and player.turn_number == 0:
			result.append(player)
	return result


## Игрок по сквозному номеру на экране: Team1 1..K слева направо, затем
## Team2 K+1..N. Порядок совпадает с карточками команд текущего раунда.
func get_player_by_display_number(number: int) -> PlayerData:
	if number <= 0:
		return null
	var team1 := get_team_players_in_turn_order(1)
	if number <= team1.size():
		return team1[number - 1]
	var team2 := get_team_players_in_turn_order(2)
	var index := number - team1.size() - 1
	if index >= 0 and index < team2.size():
		return team2[index]
	return null


## Разбирает команду чата ?XY: X — сквозной номер игрока на экране,
## Y — номер ячейки его бустера. Возвращает {} при неверном формате,
## пустой ячейке или неизвестном бустере.
func parse_booster_info_command(text: String) -> Dictionary:
	var command := text.strip_edges()
	if command.length() != 3 or not command.begins_with("?"):
		return {}
	var digits := command.substr(1)
	if not digits[0].is_valid_int() or not digits[1].is_valid_int():
		return {}
	var player := get_player_by_display_number(int(digits[0]))
	if player == null:
		return {}
	var booster_index := int(digits[1]) - 1
	if booster_index < 0 or booster_index >= player.boosters.size():
		return {}
	var booster_id := player.boosters[booster_index]
	if booster_id.is_empty():
		return {}
	var booster: BoosterData = catalog.get(booster_id)
	if booster == null:
		return {}
	return {"player": player, "team": player.team, "booster": booster}


## Индекс последнего купленного бустера указанного игрока или -1.
func get_last_purchase_index(player: PlayerData) -> int:
	if player == null or player != last_purchase_player:
		return -1
	if last_purchase_index < 0 or last_purchase_index >= player.boosters.size():
		return -1
	if player.boosters[last_purchase_index].is_empty():
		return -1
	return last_purchase_index


## id последнего купленного в игре бустера (с учётом копирования) или "".
func get_last_purchase_booster_id() -> String:
	return last_purchase_id


## Суммарное число побед игроков команды, противоположной указанному игроку.
func _count_opponent_wins(player: PlayerData) -> int:
	var team := player.team
	if team != 1 and team != 2:
		return 0
	var opponent_team := 2 if team == 1 else 1
	var total := 0
	for other in players:
		if other.team == opponent_team:
			total += other.wins
	return total


## Есть ли у игрока бустер, который делает все его остальные бустеры зелеными.
func _has_greening_booster(player: PlayerData) -> bool:
	for booster_id in player.boosters:
		if booster_id.is_empty():
			continue
		var data: BoosterData = catalog.get(booster_id)
		if data != null and data.makes_owner_boosters_green:
			return true
	return false


## Есть ли у игрока бустер, который делает все его остальные бустеры фиолетовыми.
func _has_purpling_booster(player: PlayerData) -> bool:
	for booster_id in player.boosters:
		if booster_id.is_empty():
			continue
		var data: BoosterData = catalog.get(booster_id)
		if data != null and data.makes_owner_boosters_purple:
			return true
	return false


## Считает фиолетовые бустеры в игре, которые при текущем подсчёте дают
## не меньше min_bonus процентов. Копии бустеров с эффектом «Посоха»
## не учитываются, чтобы эффект не считал сам себя.
func _count_qualifying_purple_boosters(bonuses_by_player: Dictionary, min_bonus: float) -> int:
	var count := 0
	for player in players:
		if player.eliminated:
			continue
		var has_roller := _has_purpling_booster(player)
		var bonuses: Array = bonuses_by_player.get(player, [])
		for booster_index in player.boosters.size():
			var booster_id := player.boosters[booster_index]
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data == null or data.bonus_per_qualifying_purple_booster_in_game > 0.0:
				continue
			if data.purple_units_with_roller(has_roller) == 0:
				continue
			var bonus := 0.0
			if booster_index < bonuses.size():
				bonus = float(bonuses[booster_index])
			if bonus >= min_bonus:
				count += 1
	return count


## Добавляет цвета бустера в список для цветовых эффектов. Если у владельца
## есть «Кисть», незеленый бустер дополнительно считается зеленым; если есть
## «Валик», нефиолетовый бустер дополнительно считается фиолетовым.
func _append_booster_colors(target: Array[int], booster: BoosterData, owner_has_brush: bool, owner_has_roller: bool) -> void:
	target.append(booster.colors)
	var green_units := booster.green_units_with_brush(owner_has_brush)
	# Одна зеленая запись уже есть в colors, если бустер зеленый.
	var already_green := 1 if (booster.colors & 2) != 0 else 0
	for extra in green_units - already_green:
		target.append(2)
	if (booster.colors & 16) == 0 and owner_has_roller:
		target.append(16)


## Можно ли текущему игроку купить бустер из указанного слота магазина.
func can_buy_slot(slot_index: int) -> bool:
	if phase != Phase.PURCHASE:
		return false
	if slot_index < 0 or slot_index >= shop.size():
		return false
	var booster: BoosterData = shop[slot_index]
	if booster == null:
		return false
	var player := get_current_player()
	if player == null:
		return false
	if booster.price > player.coins:
		return false
	if booster.fills_empty_slots_on_purchase:
		return _count_owned_boosters(player) < PlayerData.MAX_BOOSTERS
	return player.has_free_booster_slot()


## Номер случайного доступного по цене бустера или -1.
func find_random_affordable_slot() -> int:
	var candidates: Array[int] = []
	for index in shop.size():
		if can_buy_slot(index):
			candidates.append(index)
	if candidates.is_empty():
		return -1
	return int(candidates.pick_random())


## Номер первого доступного по цене бустера или -1.
func find_first_affordable_slot() -> int:
	for index in shop.size():
		if can_buy_slot(index):
			return index
	return -1


## Действие по истёкшему таймеру хода с учётом настройки «Что делать с АФК
## игроком?». allow_elimination=false (например, при обрыве чата) не исключает
## игрока, а просто пропускает ход. В режиме ELIMINATE исключение применяется
## в начале следующего раунда, в текущем игрок остаётся обычным участником.
func resolve_timeout_action(allow_elimination: bool = true) -> Dictionary:
	var player := get_current_player()
	if player == null:
		return {"type": "skip"}
	match afk_mode:
		AfkMode.SKIP:
			return {"type": "skip"}
		AfkMode.ELIMINATE:
			if allow_elimination and not _pending_afk_elimination.has(player):
				_pending_afk_elimination.append(player)
			return {"type": "skip"}
	var slot := find_random_affordable_slot()
	if slot >= 0:
		return {"type": "buy", "slot": slot}
	return {"type": "skip"}


## Общая часть покупки: превращения, списание монет и эффекты «при покупке».
## Возвращает полученный бустер и индекс занятого слота (-1, если бустер
## не занимает слот, например «Штамп-карта»). Пустой словарь — покупка не удалась.
func _complete_purchase(player: PlayerData, booster: BoosterData) -> Dictionary:
	# «Ртуть» может превратиться в копию покупки прошлого раунда, тогда
	# срабатывают эффекты именно этой копии (например, монеты за «Слиток»).
	var acquired := _resolve_purchased_booster(player, booster)
	# «Штамп-карта» не занимает слот: она только заполняет пустые.
	var occupies_slot := not booster.fills_empty_slots_on_purchase
	var owned_boosters_before := _count_owned_boosters(player)
	# Кэшбэк «Свиньи-копилки»: процент берётся по бустерам, которые уже были
	# у покупателя до этой покупки (сам покупаемый бустер не считается).
	var cashback_percent := _get_cashback_percent(player)
	# «Пластилины», купленные раньше: эта покупка превратит их в свои копии.
	var pending_plasticines := _collect_next_purchase_indexes(player)
	var acquired_index := -1
	if occupies_slot:
		if not player.add_booster(acquired.id, round_number):
			return {}
		acquired_index = player.boosters.size() - 1
	last_purchase_player = player
	last_purchase_index = acquired_index
	last_purchase_id = acquired.id
	player.coins -= booster.price
	if cashback_percent > 0.0:
		player.coins += roundi(float(booster.price) * cashback_percent / 100.0)
	_apply_purchase_effects(player, acquired, owned_boosters_before, acquired_index)
	# «Ключ» забирает случайный бустер у противника и становится его копией.
	if acquired.steals_opponent_booster:
		var stolen := _steal_random_opponent_booster(player)
		if stolen != null:
			acquired = stolen
			last_purchase_id = stolen.id
			if acquired_index >= 0:
				player.boosters[acquired_index] = stolen.id
				player.set_booster_round(acquired_index, round_number)
			_apply_purchase_effects(player, stolen, owned_boosters_before, acquired_index)
	player.set_round_purchase(round_number, acquired.id)
	for index in pending_plasticines:
		# «Метла» могла уже удалить «Пластилин» из его ячейки.
		var pending_data: BoosterData = catalog.get(player.boosters[index])
		if pending_data == null or not pending_data.copies_next_purchase:
			continue
		player.boosters[index] = acquired.id
		player.set_booster_round(index, round_number)
		_apply_purchase_effects(player, acquired, _count_owned_boosters(player), index)
	return {"acquired": acquired, "target_index": acquired_index}


## Покупка бустера текущим игроком. Возвращает false, если ход невозможен.
func buy_from_slot(slot_index: int) -> bool:
	if not can_buy_slot(slot_index):
		return false
	var booster: BoosterData = shop[slot_index]
	var player := get_current_player()
	var purchase := _complete_purchase(player, booster)
	if purchase.is_empty():
		return false
	var acquired: BoosterData = purchase.get("acquired")
	shop[slot_index] = null
	if acquired.returns_copy_to_pool:
		pool.append(acquired)
	# «Корона» и её копии могут сразу принести победный порог: игра
	# заканчивается немедленно, без подсчёта очков и ходов остальных игроков.
	if not _check_win_target():
		_advance_turn()
	return true


## Случайный бустер из пула, который текущий игрок может оплатить и взять.
func find_random_auto_booster() -> BoosterData:
	var player := get_current_player()
	if player == null:
		return null
	var candidates: Array[BoosterData] = []
	for booster in _auto_pool:
		if booster == null or booster.id.is_empty():
			continue
		if booster.price > player.coins:
			continue
		if booster.fills_empty_slots_on_purchase:
			if _count_owned_boosters(player) >= PlayerData.MAX_BOOSTERS:
				continue
		elif not player.has_free_booster_slot():
			continue
		candidates.append(booster)
	if candidates.is_empty():
		return null
	return candidates[randi() % candidates.size()]


## Автопокупка в автоматическом первом раунде: текущий игрок покупает
## случайный доступный бустер из пула. Возвращает данные для анимации
## или пустой словарь, если ход пришлось пропустить.
func auto_buy_for_current_player() -> Dictionary:
	if phase != Phase.PURCHASE or not is_auto_first_round():
		return {}
	var player := get_current_player()
	if player == null:
		return {}
	var booster := find_random_auto_booster()
	if booster == null:
		_advance_turn()
		return {}
	var purchase := _complete_purchase(player, booster)
	if purchase.is_empty():
		_advance_turn()
		return {}
	pool.erase(booster)
	_auto_pool.erase(booster)
	var acquired: BoosterData = purchase.get("acquired")
	if acquired.returns_copy_to_pool:
		pool.append(acquired)
	if not _check_win_target():
		_advance_turn()
	return {
		"booster": booster,
		"acquired": acquired,
		"target_index": int(purchase.get("target_index", -1)),
	}


## Забирает случайный бустер у игрока противоположной команды. Слот
## противника остаётся пустым до конца игры. Возвращает украденный бустер
## или null, если у противников нет бустеров.
func _steal_random_opponent_booster(player: PlayerData) -> BoosterData:
	if player.team != 1 and player.team != 2:
		return null
	var opponent_team := 2 if player.team == 1 else 1
	var candidates: Array[Dictionary] = []
	for other in players:
		if other.team != opponent_team:
			continue
		for index in other.boosters.size():
			var booster_id := other.boosters[index]
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data != null:
				candidates.append({"player": other, "index": index, "booster": data})
	if candidates.is_empty():
		return null
	var chosen: Dictionary = candidates[randi() % candidates.size()]
	var victim: PlayerData = chosen["player"]
	var victim_index: int = chosen["index"]
	var stolen: BoosterData = chosen["booster"]
	victim.boosters[victim_index] = ""
	victim.set_booster_round(victim_index, 0)
	return stolen


## «Чёрный бумеранг»: превращает до count случайных бустеров противников
## в бустер target_id. Кандидаты — все непустые слоты игроков противоположной
## команды, поэтому превратиться могут бустеры одного или нескольких игроков.
## Слот остаётся занятым новым бустером, эффекты «при покупке» не запускаются.
func _convert_random_opponent_boosters(player: PlayerData, target_id: String, count: int) -> void:
	if count <= 0 or target_id.is_empty() or not catalog.has(target_id):
		return
	if player.team != 1 and player.team != 2:
		return
	var opponent_team := 2 if player.team == 1 else 1
	var candidates: Array[Dictionary] = []
	for other in players:
		if other.team != opponent_team or other.eliminated:
			continue
		for index in other.boosters.size():
			if other.boosters[index].is_empty():
				continue
			candidates.append({"player": other, "index": index})
	for step in mini(count, candidates.size()):
		var chosen: Dictionary = candidates[randi() % candidates.size()]
		candidates.erase(chosen)
		var victim: PlayerData = chosen["player"]
		var victim_index: int = chosen["index"]
		victim.boosters[victim_index] = target_id
		victim.set_booster_round(victim_index, round_number)


## Число реально купленных бустеров: пустые слоты не считаются.
func _count_owned_boosters(player: PlayerData) -> int:
	var total := 0
	for booster_id in player.boosters:
		if not booster_id.is_empty():
			total += 1
	return total


## Суммарный процент кэшбэка по всем имеющимся у игрока копиям.
func _get_cashback_percent(player: PlayerData) -> float:
	var percent := 0.0
	for booster_id in player.boosters:
		if booster_id.is_empty():
			continue
		var data: BoosterData = catalog.get(booster_id)
		if data != null:
			percent += data.cashback_percent_on_purchase
	return percent


## Применяет эффекты бустера, срабатывающие при покупке.
func _apply_purchase_effects(player: PlayerData, booster: BoosterData, owned_boosters_before: int, source_index: int = -1, allow_upgrade: bool = true) -> void:
	player.coins += booster.coins_on_purchase
	player.bonus_wins += booster.wins_on_purchase
	player.coins += booster.coins_per_owner_booster_on_purchase * owned_boosters_before
	if booster.coins_per_opponent_win_on_purchase > 0:
		player.coins += booster.coins_per_opponent_win_on_purchase * _count_opponent_wins(player)
	if booster.steal_coins_on_purchase > 0:
		for other in players:
			if other.eliminated:
				continue
			if other.coins >= 1:
				var stolen := mini(booster.steal_coins_on_purchase, other.coins)
				other.coins -= stolen
				player.coins += stolen
	if booster.excludes_owner_from_turns:
		player.turn_excluded = true
	if booster.removes_owned_boosters_on_purchase:
		_remove_owned_boosters(player, source_index)
	if booster.fills_empty_slots_on_purchase:
		_fill_empty_booster_slots(player, booster)
	if booster.upgrades_owned_boosters_by_price and allow_upgrade:
		_upgrade_owned_boosters(player, source_index)
	if booster.converts_opponent_boosters_count > 0:
		_convert_random_opponent_boosters(
			player,
			booster.converts_opponent_boosters_to_id,
			booster.converts_opponent_boosters_count
		)


## «Метла»: удаляет все ранее купленные бустеры владельца, кроме самого
## купленного. Ячейки остаются пустыми, в пул ничего не возвращается.
func _remove_owned_boosters(player: PlayerData, source_index: int) -> void:
	for index in player.boosters.size():
		if index == source_index:
			continue
		if player.boosters[index].is_empty():
			continue
		player.boosters[index] = ""
		player.set_booster_round(index, 0)


## «Волшебная палочка»: все бустеры владельца ценой 2 и 4, бывшие у него
## до покупки, заменяются на случайные копии из каталога ценой на 2 больше.
## Старые бустеры удаляются из игры и в пул не возвращаются.
func _upgrade_owned_boosters(player: PlayerData, source_index: int) -> void:
	var upgrades: Array[Dictionary] = []
	for index in player.boosters.size():
		if index == source_index:
			continue
		var booster_id := player.boosters[index]
		if booster_id.is_empty():
			continue
		var data: BoosterData = catalog.get(booster_id)
		if data == null or (data.price != 2 and data.price != 4):
			continue
		upgrades.append({"index": index, "price": data.price})
	for upgrade in upgrades:
		var index: int = upgrade["index"]
		var price: int = upgrade["price"]
		# Предыдущая замена могла оказаться «Метлой» и очистить этот слот.
		var current: BoosterData = catalog.get(player.boosters[index])
		if current == null or current.price != price:
			continue
		var chosen := _random_catalog_booster_by_price(price + 2)
		if chosen == null:
			continue
		player.boosters[index] = chosen.id
		player.set_booster_round(index, round_number)
		_apply_transformed_booster(player, index, chosen)
		if _check_win_target():
			return


## Случайный бустер из каталога указанной цены (копия, источник остаётся на месте).
func _random_catalog_booster_by_price(price: int) -> BoosterData:
	var candidates: Array[BoosterData] = []
	for value in catalog.values():
		var data := value as BoosterData
		if data != null and data.price == price:
			candidates.append(data)
	if candidates.is_empty():
		return null
	return candidates[randi() % candidates.size()]


## Заменяет слот на полученный бустер и применяет его эффекты «при покупке».
## Копирующие и крадущие бустеры раскрываются один раз, как при обычной покупке.
func _apply_transformed_booster(player: PlayerData, index: int, booster: BoosterData) -> void:
	var acquired := _resolve_purchased_booster(player, booster)
	if acquired.steals_opponent_booster:
		var stolen := _steal_random_opponent_booster(player)
		if stolen != null:
			acquired = _resolve_purchased_booster(player, stolen)
	var owned_before := maxi(0, _count_owned_boosters(player) - 1)
	if acquired.fills_empty_slots_on_purchase:
		player.boosters[index] = ""
		player.set_booster_round(index, 0)
	else:
		player.boosters[index] = acquired.id
		player.set_booster_round(index, round_number)
	_apply_purchase_effects(player, acquired, owned_before, index, false)
	if acquired.returns_copy_to_pool:
		pool.append(acquired)


## Заполняет все пустые слоты игрока (до 9) копиями случайных бустеров
## из пула, магазина и других игроков. Купленная карта слот не занимает.
func _fill_empty_booster_slots(player: PlayerData, source: BoosterData) -> void:
	var candidates := _collect_fill_candidates(player, source.fill_empty_slots_prices)
	if candidates.is_empty():
		return
	var chosen: BoosterData
	for index in player.boosters.size():
		if not player.boosters[index].is_empty():
			continue
		chosen = candidates[randi() % candidates.size()]
		player.boosters[index] = chosen.id
		player.set_booster_round(index, round_number)
	while player.boosters.size() < PlayerData.MAX_BOOSTERS:
		chosen = candidates[randi() % candidates.size()]
		player.boosters.append(chosen.id)
		player.booster_rounds.append(round_number)


## Бустеры, которые могут попасть в пустые слоты: копии из пула, магазина
## и слотов других игроков. Сами заполняющие карты не выбираются; если задан
## список цен, подходят только бустеры этих цен.
func _collect_fill_candidates(player: PlayerData, allowed_prices: Array[int]) -> Array[BoosterData]:
	var candidates: Array[BoosterData] = []
	for booster in pool:
		_add_fill_candidate(candidates, booster, allowed_prices)
	for booster in shop:
		_add_fill_candidate(candidates, booster, allowed_prices)
	for other in players:
		if other == player or other.eliminated:
			continue
		for booster_id in other.boosters:
			var data: BoosterData = catalog.get(booster_id)
			_add_fill_candidate(candidates, data, allowed_prices)
	return candidates


func _add_fill_candidate(candidates: Array[BoosterData], booster: BoosterData, allowed_prices: Array[int]) -> void:
	if booster == null or booster.id.is_empty():
		return
	if booster.fills_empty_slots_on_purchase:
		return
	if not allowed_prices.is_empty() and not allowed_prices.has(booster.price):
		return
	candidates.append(booster)


## Индексы «Пластилинов», которые ждут следующую покупку владельца.
func _collect_next_purchase_indexes(player: PlayerData) -> Array[int]:
	var result: Array[int] = []
	for index in player.boosters.size():
		var data: BoosterData = catalog.get(player.boosters[index])
		if data != null and data.copies_next_purchase:
			result.append(index)
	return result


## Возвращает бустер, который фактически получает игрок: «Ртуть» — копию
## покупки владельца в прошлом раунде, «Мел» — копию последнего купленного
## в игре бустера любого игрока, «Маска» — копию случайного бустера ценой 6.
func _resolve_purchased_booster(player: PlayerData, booster: BoosterData) -> BoosterData:
	if booster.copies_last_purchase:
		var last_id := get_last_purchase_booster_id()
		if last_id.is_empty():
			return booster
		var last: BoosterData = catalog.get(last_id)
		return last if last != null else booster
	if booster.copies_previous_purchase:
		var previous_id := player.get_round_purchase(round_number - 1)
		if previous_id.is_empty():
			return booster
		var previous: BoosterData = catalog.get(previous_id)
		return previous if previous != null else booster
	if booster.copies_random_booster_of_price > 0:
		var candidates := _collect_booster_copies_by_price(booster.copies_random_booster_of_price)
		if candidates.is_empty():
			return booster
		return candidates[randi() % candidates.size()]
	if booster.copies_random_green_booster:
		var green_candidates := _collect_green_booster_copies(booster)
		if green_candidates.is_empty():
			return booster
		return green_candidates[randi() % green_candidates.size()]
	return booster


## Копии бустеров указанной цены из пула, магазина и слотов всех игроков,
## включая самого покупателя.
func _collect_booster_copies_by_price(price: int) -> Array[BoosterData]:
	var candidates: Array[BoosterData] = []
	for booster in pool:
		if booster != null and booster.price == price:
			candidates.append(booster)
	for booster in shop:
		if booster != null and booster.price == price:
			candidates.append(booster)
	for other in players:
		if other.eliminated:
			continue
		for booster_id in other.boosters:
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data != null and data.price == price:
				candidates.append(data)
	return candidates


## Копии бустеров с зелёным цветом (включая многоцветные) из пула, магазина
## и слотов всех игроков. Сам покупаемый бустер в кандидаты не входит.
func _collect_green_booster_copies(source: BoosterData) -> Array[BoosterData]:
	var candidates: Array[BoosterData] = []
	for booster in pool:
		_add_green_copy_candidate(candidates, booster, source)
	for booster in shop:
		_add_green_copy_candidate(candidates, booster, source)
	for other in players:
		if other.eliminated:
			continue
		for booster_id in other.boosters:
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			_add_green_copy_candidate(candidates, data, source)
	return candidates


func _add_green_copy_candidate(
	candidates: Array[BoosterData], booster: BoosterData, source: BoosterData
) -> void:
	if booster == null or booster == source:
		return
	if (booster.colors & 2) == 0:
		return
	candidates.append(booster)


## Пропуск хода. explicit_skip=true — ход пропущен командой !0 и идёт в счёт
## эффектов вроде «Стакана»; пропуск по таймеру и автопропуск не считаются.
func skip_turn(explicit_skip: bool = false) -> bool:
	if phase != Phase.PURCHASE:
		return false
	if explicit_skip:
		var player := get_current_player()
		if player != null:
			player.explicit_skips += 1
	_advance_turn()
	return true


func is_game_over() -> bool:
	return phase == Phase.GAME_OVER


## Номер победившей команды в режиме постоянных команд.
## 0 — команда не определена: обычный режим, игра не завершена
## или победитель остался без команды.
func get_winning_team() -> int:
	if team_mode != TeamMode.STATIC or phase != Phase.GAME_OVER or game_winner == null:
		return 0
	if game_winner.team == 1 or game_winner.team == 2:
		return game_winner.team
	return 0


## Сколько целых минут прошло с начала матча.
func get_elapsed_full_minutes() -> int:
	if match_start_msec == 0:
		return 0
	return maxi(0, (Time.get_ticks_msec() - match_start_msec) / 60000)


## Завершает раунд: возвращает некупленные бустеры, считает очки, награды
## и историю, проверяет конец игры.
func finish_round() -> Dictionary:
	if phase != Phase.SCORING:
		return {}
	# Время матча фиксируется один раз на начало подсчёта и одинаково
	# для обеих команд.
	scoring_match_minutes = get_elapsed_full_minutes()
	for booster in shop:
		if booster != null:
			pool.append(booster)
	shop.clear()

	var team_wins := {1: 0, 2: 0}
	var team_coins := {1: 0, 2: 0}
	var total_boosters := 0
	# Число зелёных и фиолетовых бустеров, купленных всеми игроками
	# (бустер учитывается во всех своих цветах; «Кисть» добавляет зелёный,
	# «Валик» — фиолетовый всем остальным бустерам своего владельца).
	var green_boosters_in_game := 0
	var purple_boosters_in_game := 0
	for player in players:
		if player.eliminated:
			continue
		total_boosters += _count_owned_boosters(player)
		var owner_has_brush := _has_greening_booster(player)
		var owner_has_roller := _has_purpling_booster(player)
		for booster_id in player.boosters:
			if booster_id.is_empty():
				continue
			var owned: BoosterData = catalog.get(booster_id)
			if owned == null:
				continue
			green_boosters_in_game += owned.green_units_with_brush(owner_has_brush)
			purple_boosters_in_game += owned.purple_units_with_roller(owner_has_roller)
		if player.team == 1 or player.team == 2:
			team_wins[player.team] += player.wins
			team_coins[player.team] += player.coins

	# Сколько копий каждого бустера есть у всех игроков: нужно «Марке»
	# и бустерам вроде «Снежного кома».
	var booster_copies_in_game := {}
	for player in players:
		if player.eliminated:
			continue
		for booster_id in player.boosters:
			if booster_id.is_empty():
				continue
			booster_copies_in_game[booster_id] = int(booster_copies_in_game.get(booster_id, 0)) + 1

	var multipliers := {1: 1.0, 2: 1.0}
	var bonuses_by_player := {}
	var player_multipliers := {}
	var team_counts := {1: 0, 2: 0}
	for player in players:
		if player.eliminated:
			continue
		var team := player.team
		if team != 1 and team != 2:
			continue
		team_counts[team] += 1
		var opponent_team := 2 if team == 1 else 1
		var opponent_wins: int = team_wins[opponent_team]
		var owned_ids: Array[String] = []
		for booster_id in player.boosters:
			if not booster_id.is_empty():
				owned_ids.append(booster_id)
		var owner_boosters := owned_ids.size()
		var owner_booster_prices: Array[int] = []
		var owner_booster_colors: Array[int] = []
		var maximize_red := false
		var owner_has_brush := _has_greening_booster(player)
		var owner_has_roller := _has_purpling_booster(player)
		for booster_id in owned_ids:
			var booster: BoosterData = catalog.get(booster_id)
			if booster == null:
				continue
			owner_booster_prices.append(booster.price)
			_append_booster_colors(owner_booster_colors, booster, owner_has_brush, owner_has_roller)
			if booster.maximizes_red_bonus:
				maximize_red = true
		# Цвета бустеров всей команды, включая собственные бустеры владельца,
		# отдельно цвета бустеров только союзников и id всех бустеров команды.
		var team_booster_colors: Array[int] = []
		var ally_booster_colors: Array[int] = []
		var team_booster_ids: Array[String] = []
		for mate in players:
			if mate.team != team:
				continue
			var mate_has_brush := _has_greening_booster(mate)
			var mate_has_roller := _has_purpling_booster(mate)
			for booster_id in mate.boosters:
				if booster_id.is_empty():
					continue
				var mate_booster: BoosterData = catalog.get(booster_id)
				if mate_booster == null:
					continue
				team_booster_ids.append(booster_id)
				_append_booster_colors(team_booster_colors, mate_booster, mate_has_brush, mate_has_roller)
				if mate != player:
					_append_booster_colors(ally_booster_colors, mate_booster, mate_has_brush, mate_has_roller)
		var booster_bonuses: Array[float] = []
		booster_bonuses.resize(player.boosters.size())
		booster_bonuses.fill(0.0)
		var player_multiplier := 1.0
		# Сначала считаем все бустеры, кроме «Трости» и «Посоха»: их бонусы
		# зависят от бонусов других бустеров.
		for booster_index in player.boosters.size():
			var booster_id := player.boosters[booster_index]
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data == null:
				push_warning("Unknown booster id: %s" % booster_id)
				continue
			if data.bonus_per_zero_owner_booster > 0.0:
				continue
			if data.bonus_per_qualifying_purple_booster_in_game > 0.0:
				continue
			var bonus := 0.0
			if data.distributed_bonus_percent > 0.0:
				var copies := int(booster_copies_in_game.get(booster_id, 0))
				if copies > 0:
					bonus = snappedf(data.distributed_bonus_percent / float(copies), 0.01)
			elif data.bonus_per_same_booster_in_game != 0.0:
				var same_copies := int(booster_copies_in_game.get(booster_id, 0))
				bonus = roundf(data.bonus_per_same_booster_in_game * float(same_copies) * 10.0) / 10.0
			else:
				var maximize := maximize_red and data.is_red_booster()
				bonus = data.calculate_bonus_percent(opponent_wins, team, maximize, total_boosters, owner_boosters, round_number, owner_booster_colors, previous_losers.has(player), player.coins, owned_ids, team_wins[team], player.wins, team_coins[team] > team_coins[opponent_team], team_coins[team], team_coins[opponent_team], player.turn_number, player.get_booster_round(booster_index), scoring_match_minutes, team_booster_colors, ally_booster_colors, green_boosters_in_game, purple_boosters_in_game, team_booster_ids, player.explicit_skips, owner_booster_prices)
			booster_bonuses[booster_index] = bonus
			var factor := 1.0 + bonus / 100.0
			multipliers[team] *= factor
			player_multiplier *= factor
		# «Трость» даёт фиксированный процент за каждый другой бустер
		# владельца, который при подсчёте остался с нулевым бонусом.
		var zero_boosters := 0
		for booster_index in player.boosters.size():
			if player.boosters[booster_index].is_empty():
				continue
			var zero_data: BoosterData = catalog.get(player.boosters[booster_index])
			if zero_data == null:
				continue
			if zero_data.bonus_per_zero_owner_booster > 0.0:
				continue
			# «Посох» считается позже и не должен попадать в нулевые бустеры.
			if zero_data.bonus_per_qualifying_purple_booster_in_game > 0.0:
				continue
			if is_zero_approx(booster_bonuses[booster_index]):
				zero_boosters += 1
		for booster_index in player.boosters.size():
			var booster_id := player.boosters[booster_index]
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data == null or data.bonus_per_zero_owner_booster <= 0.0:
				continue
			var bonus := roundf(data.bonus_per_zero_owner_booster * zero_boosters * 10.0) / 10.0
			booster_bonuses[booster_index] = bonus
			var factor := 1.0 + bonus / 100.0
			multipliers[team] *= factor
			player_multiplier *= factor
		bonuses_by_player[player] = booster_bonuses
		player_multipliers[player] = player_multiplier

	# «Посох» даёт процент за каждый другой фиолетовый бустер в игре,
	# который при текущем подсчёте даёт не меньше своего порога.
	for player in players:
		if player.eliminated:
			continue
		var team := player.team
		if team != 1 and team != 2:
			continue
		var player_bonuses: Array = bonuses_by_player.get(player, [])
		for booster_index in player.boosters.size():
			var booster_id := player.boosters[booster_index]
			if booster_id.is_empty():
				continue
			var data: BoosterData = catalog.get(booster_id)
			if data == null or data.bonus_per_qualifying_purple_booster_in_game <= 0.0:
				continue
			var qualifying := _count_qualifying_purple_boosters(bonuses_by_player, data.qualifying_purple_booster_min_bonus)
			var bonus := roundf(data.bonus_per_qualifying_purple_booster_in_game * float(qualifying) * 10.0) / 10.0
			if booster_index < player_bonuses.size():
				player_bonuses[booster_index] = bonus
			var factor := 1.0 + bonus / 100.0
			multipliers[team] *= factor
			player_multipliers[player] = float(player_multipliers.get(player, 1.0)) * factor

	# Если команды неравны, команда в меньшинстве получает компенсацию:
	# её счёт умножается на средний итоговый множитель её игроков
	# (среднее арифметическое бонусов, округлённое до 0.1%).
	var correction_team := 0
	var correction_percent := 0.0
	var correction_multiplier := 1.0
	if team_counts[1] != team_counts[2]:
		correction_team = 1 if team_counts[1] < team_counts[2] else 2
		var total_multiplier := 0.0
		var count := 0
		for player in players:
			if player.team != correction_team:
				continue
			total_multiplier += float(player_multipliers.get(player, 1.0))
			count += 1
		if count > 0:
			var average_multiplier := total_multiplier / float(count)
			correction_percent = roundf((average_multiplier - 1.0) * 100.0 * 10.0) / 10.0
			correction_multiplier = 1.0 + correction_percent / 100.0
			multipliers[correction_team] *= correction_multiplier

	team_scores = {
		1: roundi(START_SCORE * multipliers[1]),
		2: roundi(START_SCORE * multipliers[2]),
	}
	is_draw = team_scores[1] == team_scores[2]
	winners.clear()
	losers.clear()
	var winning_team := 0
	if team_scores[1] > team_scores[2]:
		winning_team = 1
	elif team_scores[2] > team_scores[1]:
		winning_team = 2

	# Значения до наград нужны поп-апу итогов раунда для стрелок «было → стало».
	var player_changes := {}
	for player in players:
		if player.eliminated:
			continue
		player_changes[player] = {
			"wins_before": player.wins,
			"coins_before": player.coins,
		}

	for player in players:
		if player.eliminated:
			continue
		var player_won := is_draw or player.team == winning_team
		var result := PlayerData.RoundResult.WIN if player_won else PlayerData.RoundResult.LOSS
		player.set_round_result(round_number, result)
		if player_won:
			winners.append(player)
		else:
			losers.append(player)

	for player in winners:
		player.coins += 3
	for player in losers:
		player.coins += 5

	for player in players:
		if player.eliminated or not player_changes.has(player):
			continue
		var change: Dictionary = player_changes[player]
		change["wins_after"] = player.wins
		change["coins_after"] = player.coins

	previous_losers.clear()
	previous_losers.assign(losers)
	round_resolved = true

	if not _check_win_target() and round_number >= MAX_ROUNDS:
		game_winner = _choose_winner_by_wins(players)
		phase = Phase.GAME_OVER

	return {
		"team1_score": team_scores[1],
		"team2_score": team_scores[2],
		"draw": is_draw,
		"winners": winners,
		"losers": losers,
		"player_changes": player_changes,
		"booster_bonuses": bonuses_by_player,
		"correction_team": correction_team,
		"correction_percent": correction_percent,
		"correction_multiplier": correction_multiplier,
		"game_over": phase == Phase.GAME_OVER,
		"game_winner": game_winner,
	}


## Активные участники матча: исключённые за АФК в расчётах не участвуют.
func _get_active_players() -> Array[PlayerData]:
	var result: Array[PlayerData] = []
	for player in players:
		if not player.eliminated:
			result.append(player)
	return result


## Применяет исключения, накопленные по таймерам прошлого раунда.
func _apply_pending_eliminations() -> void:
	if _pending_afk_elimination.is_empty():
		return
	for player in _pending_afk_elimination:
		player.eliminated = true
		player.team = 0
		player.turn_number = 0
	_pending_afk_elimination.clear()


func _advance_turn() -> void:
	turn_index += 1
	if turn_index >= turn_order.size():
		turn_index = turn_order.size()
		phase = Phase.SCORING


## Делит игроков на две команды случайным образом, но максимально поровну:
## при чётном числе — равные составы, при нечётном — лишний игрок достаётся
## случайной команде (например, 5 игроков делятся как 3 против 2 или 2 против 3).
## Вызывается в начале каждого раунда либо только в первом — по настройке team_mode.
## Стартовые команды из лобби учитываются только в первом раунде: ручные
## назначения расставляются как есть, «Авто»-игроки случайно добивают составы
## до максимально равных. Если ручные назначения перекосили команды, действует
## обычное случайное распределение.
func _assign_teams() -> void:
	var active_players := _get_active_players()
	var manual_counts := {1: 0, 2: 0}
	var autos: Array[PlayerData] = []
	if round_number == 1:
		var max_team_size := (active_players.size() + 1) / 2
		for player in active_players:
			if player.starting_team == 1 or player.starting_team == 2:
				manual_counts[player.starting_team] += 1
			else:
				autos.append(player)
		# Страховка: даже если назначения пришли в обход лобби, перекос не
		# допускается — тогда все распределяются случайно.
		if manual_counts[1] > max_team_size or manual_counts[2] > max_team_size:
			manual_counts = {1: 0, 2: 0}
			autos.clear()
			autos.assign(active_players)
	else:
		autos.assign(active_players)
	if autos.size() == active_players.size():
		# Раунды 2+ или ни одного ручного назначения: полностью случайно.
		autos.shuffle()
		var team1_count: int = active_players.size() / 2
		if active_players.size() % 2 == 1 and randi() % 2 == 0:
			team1_count += 1
		for index in autos.size():
			autos[index].team = 1 if index < team1_count else 2
	else:
		# Целевой размер Team1 при равных составах; лишний при нечётном N
		# достаётся случайной команде, если ручные назначения это позволяют.
		var team1_count: int = active_players.size() / 2
		if active_players.size() % 2 == 1 \
				and manual_counts[1] <= active_players.size() / 2 \
				and manual_counts[2] <= active_players.size() / 2 \
				and randi() % 2 == 0:
			team1_count += 1
		team1_count = clampi(team1_count, manual_counts[1], active_players.size() - manual_counts[2])
		for player in active_players:
			if player.starting_team == 1 or player.starting_team == 2:
				player.team = player.starting_team
		autos.shuffle()
		var auto_team1: int = team1_count - int(manual_counts[1])
		for index in autos.size():
			autos[index].team = 1 if index < auto_team1 else 2
	_clear_eliminated_teams()


## Убирает выбывших игроков из команд и очереди, не трогая остальные составы.
func _clear_eliminated_teams() -> void:
	for player in players:
		if player.eliminated:
			player.team = 0
			player.turn_number = 0


func _build_turn_order() -> void:
	turn_order.clear()
	for player in players:
		if player.eliminated:
			player.turn_number = 0
			continue
		if player.turn_excluded:
			player.turn_number = 0
			continue
		turn_order.append(player)
	# В первом раунде монеты и победы у всех одинаковые, а прошлого раунда
	# ещё нет, поэтому очередь полностью случайная.
	if round_number == 1:
		turn_order.shuffle()
		for index in turn_order.size():
			turn_order[index].turn_number = index + 1
		return
	# Случайный ключ для игроков с равными монетами, победами и прошлым результатом.
	var random_keys := {}
	for player in turn_order:
		random_keys[player] = randf()
	turn_order.sort_custom(func(a: PlayerData, b: PlayerData) -> bool:
		return _compare_turn_order(a, b, random_keys)
	)
	for index in turn_order.size():
		turn_order[index].turn_number = index + 1


func _compare_turn_order(a: PlayerData, b: PlayerData, random_keys: Dictionary) -> bool:
	# Первые два ключа зависят от выбранного в лобби принципа очереди.
	if turn_order_mode == TurnOrderMode.WINS_THEN_COINS:
		if a.wins != b.wins:
			return a.wins < b.wins
		if a.coins != b.coins:
			return a.coins > b.coins
	else:
		if a.coins != b.coins:
			return a.coins > b.coins
		if a.wins != b.wins:
			return a.wins < b.wins
	# Дальше оба режима совпадают: проигравший в прошлом раунде — раньше.
	var a_lost := previous_losers.has(a)
	var b_lost := previous_losers.has(b)
	if a_lost != b_lost:
		return a_lost
	return random_keys[a] < random_keys[b]


func _form_shop() -> void:
	shop.clear()
	var candidates: Array[BoosterData] = []
	candidates.assign(pool)
	candidates.shuffle()

	var used_ids := {}
	var selected: Array[BoosterData] = []
	for booster in candidates:
		if booster == null or booster.id.is_empty():
			continue
		if used_ids.has(booster.id):
			continue
		used_ids[booster.id] = true
		selected.append(booster)
		if selected.size() >= shop_size:
			break

	for booster in selected:
		pool.erase(booster)

	# В магазине не больше shop_size бустеров; если в пуле не хватает
	# уникальных бустеров, магазин заполняется меньшим числом.
	shop.assign(selected)


## Проверяет победный порог у всех игроков (с учётом бонусных побед
## от «Короны»). Если кто-то достиг порога, выбирает победителя и сразу
## завершает игру. Возвращает true, если игра окончена.
func _check_win_target() -> bool:
	var reached: Array[PlayerData] = []
	for player in players:
		if player.eliminated:
			continue
		if player.wins >= WIN_TARGET:
			reached.append(player)
	if reached.is_empty():
		return false
	game_winner = _choose_winner_by_coins(reached)
	phase = Phase.GAME_OVER
	return true


func _choose_winner_by_wins(candidates: Array[PlayerData]) -> PlayerData:
	if candidates.is_empty():
		return null
	# Исключённые за АФК не могут победить, пока в игре есть активные
	# участники. Если активных не осталось, выбираем среди всех.
	var pool: Array[PlayerData] = []
	for player in candidates:
		if not player.eliminated:
			pool.append(player)
	if pool.is_empty():
		pool.assign(candidates)
	var max_wins := -1
	for player in pool:
		max_wins = max(max_wins, player.wins)
	var top: Array[PlayerData] = []
	for player in pool:
		if player.wins == max_wins:
			top.append(player)
	return _choose_winner_by_coins(top)


func _choose_winner_by_coins(candidates: Array[PlayerData]) -> PlayerData:
	if candidates.is_empty():
		return null
	var max_coins := -1
	for player in candidates:
		max_coins = max(max_coins, player.coins)
	var top: Array[PlayerData] = []
	for player in candidates:
		if player.coins == max_coins:
			top.append(player)
	return top[randi() % top.size()]
