class_name LobbyModeCard
extends PanelContainer

## Карточка выбора режима команд в лобби: радио-метка, заголовок и пояснение.
## Выбрана всегда только одна из двух карточек.

signal chosen(mode: int)

const ACCENT_COLOR := Color(0.5, 1.0, 0.0, 1.0)
const ACCENT_SOFT := Color(0.5, 1.0, 0.0, 0.35)
const BORDER_IDLE := Color(0.568627, 0.27451, 1.0, 0.35)
const BORDER_HOVER := Color(0.686275, 0.415686, 1.0, 0.85)
const RADIO_IDLE := Color(0.686275, 0.415686, 1.0, 0.7)
const BG_IDLE := Color(0.0470588, 0.027451, 0.0980392, 0.92)
const BG_ACTIVE := Color(0.0705882, 0.0392157, 0.129412, 0.98)

## Значение режима, которое карточка отправляет в lobby.gd.
@export var mode_value: int = 0
@export var mode_title: String = "Индивидуальный"
@export var mode_description: String = "Команды меняются каждый раунд"

var selected: bool = false:
	set(value):
		selected = value
		if is_node_ready():
			_apply_state()

var _hovered := false
var _normal_style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _selected_style: StyleBoxFlat
var _ring_style: StyleBoxFlat

@onready var _title_label: Label = $Row/Texts/Title
@onready var _description_label: Label = $Row/Texts/Description
@onready var _ring: Panel = $Row/Radio/Ring
@onready var _dot: Panel = $Row/Radio/Dot


func _ready() -> void:
	_title_label.text = tr(mode_title)
	_description_label.text = tr(mode_description)
	_build_styles()
	_apply_state()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			chosen.emit(mode_value)
			accept_event()


func _build_styles() -> void:
	_normal_style = _make_card_style(BG_IDLE, BORDER_IDLE, 1)
	_hover_style = _make_card_style(BG_ACTIVE, BORDER_HOVER, 1)
	_selected_style = _make_card_style(BG_ACTIVE, ACCENT_COLOR, 2)
	_selected_style.shadow_color = ACCENT_SOFT
	_selected_style.shadow_size = 8
	_ring_style = StyleBoxFlat.new()
	_ring_style.bg_color = Color.TRANSPARENT
	_ring_style.set_border_width_all(2)
	_ring_style.set_corner_radius_all(7)
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = ACCENT_COLOR
	dot_style.set_corner_radius_all(3)
	_dot.add_theme_stylebox_override("panel", dot_style)


func _make_card_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.content_margin_left = 12.0
	style.content_margin_top = 8.0
	style.content_margin_right = 12.0
	style.content_margin_bottom = 8.0
	style.bg_color = bg
	style.set_border_width_all(width)
	style.border_color = border
	style.set_corner_radius_all(10)
	return style


func _apply_state() -> void:
	var style := _selected_style if selected else (_hover_style if _hovered else _normal_style)
	add_theme_stylebox_override("panel", style)
	_ring_style.border_color = ACCENT_COLOR if selected else RADIO_IDLE
	_ring.add_theme_stylebox_override("panel", _ring_style)
	_dot.visible = selected


func _on_mouse_entered() -> void:
	_hovered = true
	if is_node_ready():
		_apply_state()


func _on_mouse_exited() -> void:
	_hovered = false
	if is_node_ready():
		_apply_state()
