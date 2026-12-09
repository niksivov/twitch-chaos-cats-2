class_name MentorHint
extends Control

## Контекстная подсказка наставника: короткая неоновая карточка поверх
## интерфейса и пульсирующая рамка вокруг реального элемента.

signal disabled

const AUTO_HIDE_SECONDS := 8.0
const CARD_SIZE := Vector2(500.0, 190.0)
const SCREEN_MARGIN := 16.0
const CARD_GAP := 14.0
const HIGHLIGHT_PADDING := 4.0

@onready var _highlight: Panel = $Highlight
@onready var _card: Control = $Card
@onready var _text: Label = $Card/Margin/Content/Text
@onready var _auto_hide: Timer = $AutoHide
@onready var _accept_button: Button = $Card/Margin/Content/Buttons/AcceptButton
@onready var _disable_button: Button = $Card/Margin/Content/Buttons/DisableButton

var _highlight_node: Control
var _pulse_tween: Tween


func _ready() -> void:
	visible = false
	_card.visible = false
	_highlight.visible = false
	_auto_hide.one_shot = true
	_auto_hide.wait_time = AUTO_HIDE_SECONDS
	_auto_hide.timeout.connect(hide_hint)
	_accept_button.pressed.connect(hide_hint)
	_disable_button.pressed.connect(_on_disable_pressed)
	set_process(false)


## Показывает подсказку и подсвечивает элемент интерфейса.
## highlight можно передать null — тогда карточка встанет внизу по центру.
func show_hint(text: String, highlight: Control) -> void:
	if not MentorState.enabled:
		return
	_text.text = text
	_highlight_node = highlight
	_card.size = CARD_SIZE
	visible = true
	_card.visible = true
	set_process(true)
	_start_pulse()
	_refresh_layout()
	_auto_hide.start(AUTO_HIDE_SECONDS)


func hide_hint() -> void:
	visible = false
	_card.visible = false
	_highlight.visible = false
	_highlight_node = null
	_auto_hide.stop()
	set_process(false)
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
		_pulse_tween = null


func _process(_delta: float) -> void:
	_refresh_layout()


## Держит рамку и карточку на актуальных местах: интерфейс может двигаться
## (раскрытие настроек лобби, появление поп-апов).
func _refresh_layout() -> void:
	var origin := get_global_rect().position
	var rect := Rect2()
	var has_highlight := false
	if _highlight_node != null and is_instance_valid(_highlight_node) \
			and _highlight_node.is_visible_in_tree():
		rect = _highlight_node.get_global_rect()
		rect.position -= origin
		has_highlight = rect.size.x > 0.0 and rect.size.y > 0.0
	_highlight.visible = has_highlight
	if has_highlight:
		_highlight.position = rect.position - Vector2(HIGHLIGHT_PADDING, HIGHLIGHT_PADDING)
		_highlight.size = rect.size + Vector2(HIGHLIGHT_PADDING, HIGHLIGHT_PADDING) * 2.0
	_card.size = CARD_SIZE
	_card.position = _card_position(rect, has_highlight)


func _card_position(rect: Rect2, has_highlight: bool) -> Vector2:
	var max_x := maxf(SCREEN_MARGIN, size.x - CARD_SIZE.x - SCREEN_MARGIN)
	var max_y := maxf(SCREEN_MARGIN, size.y - CARD_SIZE.y - SCREEN_MARGIN)
	var x: float
	var y: float
	if not has_highlight:
		x = (size.x - CARD_SIZE.x) * 0.5
		y = max_y
	else:
		x = clampf(rect.get_center().x - CARD_SIZE.x * 0.5, SCREEN_MARGIN, max_x)
		var below := rect.end.y + CARD_GAP
		var above := rect.position.y - CARD_SIZE.y - CARD_GAP
		if below + CARD_SIZE.y <= size.y - SCREEN_MARGIN:
			y = below
		elif above >= SCREEN_MARGIN:
			y = above
		else:
			y = below
	return Vector2(x, clampf(y, SCREEN_MARGIN, max_y))


func _start_pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_highlight.modulate.a = 1.0
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(_highlight, "modulate:a", 0.35, 0.65) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tween.tween_property(_highlight, "modulate:a", 1.0, 0.65) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_disable_pressed() -> void:
	MentorState.set_enabled(false)
	hide_hint()
	disabled.emit()
