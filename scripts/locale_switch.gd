extends HBoxContainer

## Переключатель языка RU/EN на главном экране.
## Язык хранится на устройстве в LocaleState и применяется сразу, без
## перезапуска: подписи сцен и поп-апов переводятся автоматически.

const INACTIVE_TEXT_COLOR := Color(1, 1, 1, 0.55)
const ACTIVE_TEXT_COLOR := Color(1, 1, 1, 1)
const BORDER_COLOR := Color(0.568627, 0.27451, 1, 0.35)
const HOVER_BORDER_COLOR := Color(0.686275, 0.415686, 1, 0.75)
const ACTIVE_BORDER_COLOR := Color(0.686275, 0.415686, 1, 1)
const GLOW_COLOR := Color(0.568627, 0.27451, 1, 0.45)

@onready var _ru_button: Button = $RuButton
@onready var _en_button: Button = $EnButton

var _normal_style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _active_style: StyleBoxFlat


func _ready() -> void:
	_normal_style = _make_style(BORDER_COLOR, 1)
	_hover_style = _make_style(HOVER_BORDER_COLOR, 1)
	_active_style = _make_style(ACTIVE_BORDER_COLOR, 2)
	_active_style.shadow_color = GLOW_COLOR
	_active_style.shadow_size = 8
	_ru_button.pressed.connect(_on_language_pressed.bind("ru"))
	_en_button.pressed.connect(_on_language_pressed.bind("en"))
	LocaleState.locale_changed.connect(_refresh)
	_refresh(LocaleState.locale)


func _on_language_pressed(code: String) -> void:
	LocaleState.apply_locale(code)


func _refresh(current: String) -> void:
	_style_button(_ru_button, current == "ru")
	_style_button(_en_button, current == "en")


func _style_button(button: Button, active: bool) -> void:
	button.add_theme_color_override("font_color", ACTIVE_TEXT_COLOR if active else INACTIVE_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", ACTIVE_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", ACTIVE_TEXT_COLOR)
	button.add_theme_color_override("font_focus_color", ACTIVE_TEXT_COLOR)
	button.add_theme_stylebox_override("normal", _active_style if active else _normal_style)
	button.add_theme_stylebox_override("hover", _active_style if active else _hover_style)
	button.add_theme_stylebox_override("pressed", _active_style if active else _hover_style)
	button.add_theme_stylebox_override("focus", _active_style if active else _normal_style)


func _make_style(border_color: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0470588, 0.027451, 0.0980392, 0.72)
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(9)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style
