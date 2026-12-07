class_name LobbyPlayerCard
extends VBoxContainer

## Карточка зарегистрированного игрока в лобби: ник над аватаром.
## Ник пишется цветом, который игрок получит в матче.

@onready var _nickname_label: Label = $Nickname
@onready var _avatar: TextureRect = $Avatar


## Заполняет карточку. Вызывается после add_child().
func setup(nickname: String, nick_color: Color, avatar: Texture2D) -> void:
	_nickname_label.text = nickname
	_nickname_label.add_theme_color_override("font_color", nick_color)
	_avatar.texture = avatar
