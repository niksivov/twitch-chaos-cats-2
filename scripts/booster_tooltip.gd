class_name BoosterTooltip
extends Control

## Всплывающая подсказка бустера: название, цена, цвета и описание.
## Появляется над наведённой ячейкой и прижимается к краям экрана.

const FONT: FontFile = preload("res://assets/fonts/RussoOne-Regular.ttf")
const CARD_MIN_WIDTH := 340.0
const CARD_MAX_WIDTH := 440.0
const MARGIN_X := 16.0
const MARGIN_Y := 14.0
const SEPARATION := 6.0
const NAME_ROW_SEPARATION := 8.0
const NAME_FONT_SIZE := 16
const PRICE_FONT_SIZE := 14
const DESC_FONT_SIZE := 12
const COIN_SIZE := 14.0
const COIN_GAP := 4.0
const CHIP_SIZE := 10.0
const CHIP_GAP := 3
const EDGE := 8.0
const GAP := 8.0

@onready var _card: PanelContainer = $Card
@onready var _name_label: Label = $Card/Margin/Content/NameRow/NameLabel
@onready var _price_box: HBoxContainer = $Card/Margin/Content/NameRow/PriceBox
@onready var _price_label: Label = $Card/Margin/Content/NameRow/PriceBox/Price
@onready var _colors_row: HBoxContainer = $Card/Margin/Content/NameRow/ColorsRow
@onready var _description_label: Label = $Card/Margin/Content/DescriptionLabel


func _ready() -> void:
	hide()


## Показывает подсказку над ячейкой anchor_rect.
func show_booster(booster_name: String, description: String, price: int, colors: int, anchor_rect: Rect2) -> void:
	_name_label.text = booster_name
	_price_label.text = str(price)
	_price_box.visible = price > 0
	_description_label.text = description
	var chip_count := BoosterColors.fill_chips(_colors_row, colors, CHIP_SIZE, CHIP_GAP)
	var price_width := 0.0
	if price > 0:
		price_width = COIN_SIZE + COIN_GAP + FONT.get_string_size(
			str(price),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			PRICE_FONT_SIZE
		).x
	var colors_width := 0.0
	if chip_count > 0:
		colors_width = chip_count * CHIP_SIZE + (chip_count - 1) * CHIP_GAP
	var name_width := FONT.get_string_size(
		booster_name,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		NAME_FONT_SIZE
	).x
	var row_width := name_width
	if price_width > 0.0:
		row_width += NAME_ROW_SEPARATION + price_width
	if colors_width > 0.0:
		row_width += NAME_ROW_SEPARATION + colors_width
	var card_width := clampf(row_width + MARGIN_X * 2.0, CARD_MIN_WIDTH, CARD_MAX_WIDTH)
	var text_width := card_width - MARGIN_X * 2.0
	var text_size := FONT.get_multiline_string_size(
		description,
		HORIZONTAL_ALIGNMENT_LEFT,
		text_width,
		DESC_FONT_SIZE
	)
	var name_row_height := maxf(FONT.get_height(NAME_FONT_SIZE), FONT.get_height(PRICE_FONT_SIZE))
	name_row_height = maxf(name_row_height, COIN_SIZE)
	name_row_height = maxf(name_row_height, CHIP_SIZE)
	var card_height := MARGIN_Y * 2.0 + name_row_height + SEPARATION + text_size.y + 2.0
	_card.size = Vector2(card_width, card_height)
	# Контейнер мог увеличить размер до минимального — берём фактический.
	_card.position = _clamp_position(anchor_rect, _card.size)
	modulate.a = 1.0
	show()


func hide_tooltip() -> void:
	hide()


func _clamp_position(anchor_rect: Rect2, card_size: Vector2) -> Vector2:
	var viewport_size := get_viewport_rect().size
	var position := Vector2(
		anchor_rect.get_center().x - card_size.x * 0.5,
		anchor_rect.position.y - card_size.y - GAP
	)
	if position.y < EDGE:
		position.y = anchor_rect.end.y + GAP
	position.x = clampf(position.x, EDGE, maxf(EDGE, viewport_size.x - card_size.x - EDGE))
	position.y = clampf(position.y, EDGE, maxf(EDGE, viewport_size.y - card_size.y - EDGE))
	return position
