class_name LobbyPlayerCard
extends VBoxContainer

## Карточка зарегистрированного игрока в лобби: выбор стартовой команды,
## ник и аватар. Ник пишется цветом, который игрок получит в матче.

## Игрок выбрал стартовую команду: 0 — авто, 1 или 2 — команда.
signal team_changed(team: int)

const UI_FONT: FontFile = preload("res://assets/fonts/RussoOne-Regular.ttf")
## Цвет выбранного варианта: оранжевый у Team1, бирюзовый у Team2.
const TEAM_COLORS := {
	1: Color(1.0, 0.62, 0.11),
	2: Color(0.18, 0.90, 0.84),
}
const AUTO_COLOR := Color(0.847059, 0.815686, 1.0)
const NEUTRAL_BORDER := Color(0.568627, 0.27451, 1, 0.35)
const NEUTRAL_BORDER_HOVER := Color(0.686275, 0.415686, 1, 0.8)

@onready var _team_option: OptionButton = $TeamOption
@onready var _nickname_label: Label = $Nickname
@onready var _avatar: TextureRect = $Avatar

var _team: int = 0
var _team1_full := false
var _team2_full := false
var _normal_style: StyleBoxFlat
var _hover_style: StyleBoxFlat


func _ready() -> void:
	_localize_team_option()
	# У каждой карточки свои копии стилей: цвет рамки зависит от выбора.
	_normal_style = (_team_option.get_theme_stylebox("normal") as StyleBoxFlat).duplicate()
	_hover_style = (_team_option.get_theme_stylebox("hover") as StyleBoxFlat).duplicate()
	_team_option.add_theme_stylebox_override("normal", _normal_style)
	_team_option.add_theme_stylebox_override("hover", _hover_style)
	_team_option.add_theme_stylebox_override("pressed", _hover_style)
	_style_popup()
	_team_option.item_selected.connect(_on_item_selected)
	_apply_team_style()


## Переводит варианты выпадающего списка: Godot не переводит их сам.
func _localize_team_option() -> void:
	_team_option.set_item_text(0, tr("Авто"))
	_team_option.set_item_text(1, tr("Команда 1"))
	_team_option.set_item_text(2, tr("Команда 2"))


## Заполняет карточку. Вызывается после add_child().
func setup(
	nickname: String,
	nick_color: Color,
	avatar: Texture2D,
	starting_team: int = 0
) -> void:
	_nickname_label.text = nickname
	_nickname_label.add_theme_color_override("font_color", nick_color)
	_avatar.texture = avatar
	set_team(starting_team)


## Выставляет выбранную команду без сигнала.
func set_team(team: int) -> void:
	_team = clampi(team, 0, 2)
	_team_option.select(_team)
	_apply_team_style()


func get_team() -> int:
	return _team


## Отключает в списке команду, куда больше нельзя добавить игрока: в ней уже
## ceil(N/2) человек. Собственный текущий выбор всегда остаётся доступным.
func set_team_limits(team1_full: bool, team2_full: bool) -> void:
	_team1_full = team1_full
	_team2_full = team2_full
	_team_option.set_item_disabled(1, team1_full and _team != 1)
	_team_option.set_item_disabled(2, team2_full and _team != 2)


func _on_item_selected(index: int) -> void:
	var team := clampi(index, 0, 2)
	if (team == 1 and _team1_full and _team != 1) \
			or (team == 2 and _team2_full and _team != 2):
		_team_option.select(_team)
		return
	if team == _team:
		return
	_team = team
	_apply_team_style()
	team_changed.emit(_team)


func _apply_team_style() -> void:
	var color := AUTO_COLOR
	if TEAM_COLORS.has(_team):
		color = TEAM_COLORS[_team]
	for theme_color in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
		"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color",
	]:
		_team_option.add_theme_color_override(theme_color, color)
	if _normal_style != null:
		_normal_style.border_color = NEUTRAL_BORDER if _team == 0 else color
	if _hover_style != null:
		_hover_style.border_color = NEUTRAL_BORDER_HOVER if _team == 0 else color


## Оформляет выпадающий список в тон остальным полям лобби.
func _style_popup() -> void:
	var popup := _team_option.get_popup()
	popup.add_theme_font_override("font", UI_FONT)
	popup.add_theme_font_size_override("font_size", 12)
	popup.add_theme_color_override("font_color", Color.WHITE)
	popup.add_theme_color_override("font_hover_color", Color.WHITE)
	popup.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	popup.add_theme_constant_override("item_start_padding", 10)
	popup.add_theme_constant_override("item_end_padding", 10)
	popup.add_theme_constant_override("v_separation", 4)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.0470588, 0.027451, 0.0980392, 0.98)
	panel.border_color = Color(0.568627, 0.27451, 1, 0.55)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	popup.add_theme_stylebox_override("panel", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.2, 0.1, 0.34, 0.95)
	hover.border_color = Color(0.686275, 0.415686, 1, 0.8)
	hover.set_border_width_all(2)
	hover.set_corner_radius_all(6)
	popup.add_theme_stylebox_override("hover", hover)
