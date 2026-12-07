class_name PlayerAvatars
extends RefCounted

## Каталог аватаров и наборы, доступные игрокам по порядку регистрации.
## Номера аватаров — 1-based, как в PlayerData.avatar_index.

const AVATAR_PATHS := [
	"res://assets/avatars/avatar_1_streamer.png",
	"res://assets/avatars/avatar_2_surfer.png",
	"res://assets/avatars/avatar_3_chef.png",
	"res://assets/avatars/avatar_4_dj.png",
	"res://assets/avatars/avatar_5_barista.png",
	"res://assets/avatars/avatar_6_perfumer.png",
	"res://assets/avatars/avatar_7_cinema.png",
	"res://assets/avatars/avatar_8_magician.png",
	"res://assets/avatars/avatar_astronaut.png",
	"res://assets/avatars/avatar_scientist.png",
	"res://assets/avatars/avatar_beekeeper.png",
	"res://assets/avatars/avatar_detective.png",
	"res://assets/avatars/avatar_racer.png",
	"res://assets/avatars/avatar_punk.png",
	"res://assets/avatars/avatar_diver.png",
	"res://assets/avatars/avatar_fakir.png",
]

## Наборы по номеру регистрации (1–8). У каждого игрока по два аватара.
const AVATAR_SETS := {
	1: [1, 9],
	2: [2, 10],
	3: [3, 16],
	4: [4, 14],
	5: [5, 12],
	6: [6, 11],
	7: [7, 15],
	8: [8, 13],
}


## Возвращает аватар по индексу в каталоге (0–15) или null, если индекс
## вне диапазона. Текстура загружается при первом обращении.
static func get_avatar(index: int) -> Texture2D:
	if index < 0 or index >= AVATAR_PATHS.size():
		return null
	return load(AVATAR_PATHS[index]) as Texture2D


## Возвращает аватар по номеру (1-based).
static func get_avatar_by_number(number: int) -> Texture2D:
	return get_avatar(number - 1)


## Номера аватаров, доступные игроку с указанным местом регистрации.
static func get_set(slot: int) -> Array[int]:
	var result: Array[int] = []
	if not AVATAR_SETS.has(slot):
		return result
	for number in AVATAR_SETS[slot]:
		result.append(int(number))
	return result


## Случайный номер аватара из набора игрока; 0, если набора нет.
static func random_avatar_number(slot: int) -> int:
	var numbers := get_set(slot)
	if numbers.is_empty():
		return 0
	return numbers[randi() % numbers.size()]


## Следующий номер аватара по кругу внутри набора. Если аватар один,
## возвращает текущий номер.
static func next_avatar_number(slot: int, current: int) -> int:
	var numbers := get_set(slot)
	if numbers.size() <= 1:
		return current
	var position := numbers.find(current)
	if position < 0:
		return numbers[0]
	return numbers[(position + 1) % numbers.size()]
