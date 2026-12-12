class_name TeamScoreFrame
extends Control

## Счёт команды в нижней зоне. В начале раунда равен 1 000 000.
## На время подсказки ?XY вместо счёта показывает бустер.

const START_SCORE := 1000000

@export var score: int = START_SCORE:
	set(value):
		score = value
		if is_node_ready():
			_label.text = _format_score(score)

@onready var _label: Label = $Score
@onready var _booster_info: Control = $BoosterInfo
@onready var _booster_icon: TextureRect = $BoosterInfo/Icon
@onready var _booster_name: Label = $BoosterInfo/Name
@onready var _booster_price_box: HBoxContainer = $BoosterInfo/MetaRow/PriceBox
@onready var _booster_price: Label = $BoosterInfo/MetaRow/PriceBox/Price
@onready var _booster_colors: HBoxContainer = $BoosterInfo/MetaRow/ColorsRow
@onready var _booster_description: Label = $BoosterInfo/Description


func _ready() -> void:
	_label.text = _format_score(score)


## Показывает иконку, название, цену, цвета и описание бустера вместо счёта.
func show_booster(booster: BoosterData) -> void:
	if booster == null:
		return
	_booster_icon.texture = booster.icon
	_booster_name.text = tr(booster.display_name)
	_booster_price.text = str(booster.price)
	_booster_price_box.visible = booster.price > 0
	BoosterColors.fill_chips(_booster_colors, booster.colors, 12.0, 3)
	_booster_description.text = tr(booster.description)
	_booster_info.visible = true
	_label.visible = false


## Возвращает счёт на место.
func hide_booster() -> void:
	_booster_info.visible = false
	_label.visible = true


func _format_score(value: int) -> String:
	var digits := str(value)
	var grouped := ""
	while digits.length() > 3:
		grouped = " " + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return digits + grouped
