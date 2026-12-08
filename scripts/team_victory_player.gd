class_name TeamVictoryPlayer
extends VBoxContainer

## Карточка участника победившей команды: ник над аватаром.

const DEFAULT_AVATAR: Texture2D = preload("res://assets/avatars/default_avatar.png")

@onready var _nickname: Label = $Nickname
@onready var _avatar: TextureRect = $AvatarFrame/Avatar
@onready var _avatar_frame: Panel = $AvatarFrame


## Заполняет карточку. Вызывается после add_child().
func setup(player: PlayerData, team_color: Color) -> void:
	_nickname.text = player.nickname
	_nickname.add_theme_color_override("font_color", player.nick_color)
	_avatar.texture = player.avatar if player.avatar != null else DEFAULT_AVATAR
	var style := _avatar_frame.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if style != null:
		style.border_color = team_color
		_avatar_frame.add_theme_stylebox_override("panel", style)
