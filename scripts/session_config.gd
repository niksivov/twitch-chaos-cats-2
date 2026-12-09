class_name SessionConfig
extends RefCounted

## Настройки текущей сессии: канал, лимит игроков, длительность хода,
## размер магазина, стартовое количество монет, принцип очереди
## и список участников.

static var channel: String = ""
static var max_players: int = 8
static var turn_seconds: int = 60
static var shop_size: int = 8
static var starting_coins: int = 6
## 0 — монеты, потом победы; 1 — победы, потом монеты.
static var turn_order_mode: int = MatchState.TurnOrderMode.COINS_THEN_WINS
## 0 — случайная покупка бустера; 1 — пропуск хода; 2 — исключение из игры.
static var afk_mode: int = MatchState.AfkMode.RANDOM_PURCHASE
## 0 — ручной первый раунд; 1 — автоматический (пустой магазин и автопокупки).
static var first_round_mode: int = MatchState.FirstRoundMode.MANUAL
## 0 — команды меняются каждый раунд; 1 — не меняются до конца игры.
static var team_mode: int = MatchState.TeamMode.CHANGE_EACH_ROUND
## ID бустеров, снятых с пула в настройках лобби. Пустой список — все включены.
static var disabled_booster_ids: Array[String] = []
static var players: Array[PlayerData] = []
