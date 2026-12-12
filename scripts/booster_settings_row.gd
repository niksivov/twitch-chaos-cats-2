extends PanelContainer

## Строка списка бустеров в настройках лобби: иконка, название с описанием,
## цена и галочка «бустер участвует в пуле».

signal booster_toggled(booster_id: String, enabled: bool)

const THUMBS_DIR := "res://assets/boosters/thumbs/"

@onready var _icon: TextureRect = $Margin/Row/IconFrame/Icon
@onready var _name_label: Label = $Margin/Row/Text/Name
@onready var _description_label: Label = $Margin/Row/Text/Description
@onready var _price_label: Label = $Margin/Row/Price/Value
@onready var _checkbox: CheckBox = $Margin/Row/Check

var booster_id := ""

var _updating := false


func _ready() -> void:
	_checkbox.toggled.connect(_on_check_toggled)


## Заполняет строку данными бустера. Вызывается после add_child().
func setup(booster: BoosterData, enabled: bool) -> void:
	booster_id = booster.id
	_name_label.text = tr(booster.display_name)
	_description_label.text = tr(booster.description)
	_price_label.text = str(booster.price)
	var thumb_path := THUMBS_DIR + booster.id + ".png"
	if ResourceLoader.exists(thumb_path):
		_icon.texture = load(thumb_path) as Texture2D
	else:
		_icon.texture = booster.icon
	set_checked(enabled)


## Меняет галочку без испускания сигнала (при синхронизации с сервером).
func set_checked(enabled: bool) -> void:
	_updating = true
	_checkbox.set_pressed_no_signal(enabled)
	_updating = false


func is_checked() -> bool:
	return _checkbox.button_pressed


func _on_check_toggled(enabled: bool) -> void:
	if _updating:
		return
	booster_toggled.emit(booster_id, enabled)
