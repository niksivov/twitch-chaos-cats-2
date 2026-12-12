class_name ScorePopup
extends Control

## Поп-ап подсчёта очков команды после покупок бустеров.

const START_SCORE := 1000000
const CORRECTION_PENDING_COLOR := Color(1, 1, 1, 1)
const CORRECTION_APPLIED_COLOR := Color(0.5, 1, 0, 1)
const SCORE_PULSE_SCALE := 1.045
const SCORE_GLOW_ALPHA := 0.42

const TEAM_COLORS := {
	1: {
		"neon_a": Color(1, 0.18, 0.02, 1),
		"neon_b": Color(1, 0.32, 0.03, 1),
		"orb": Color(0.5, 0.2, 0.03, 1),
		"sweep": Color(0.55, 0.22, 0.04, 1),
		"flash": Color(1, 0.78, 0.5, 1),
		"correction_bg": Color(0.15, 0.065, 0.022, 1),
		"correction_border": Color(1, 0.68, 0.3, 0.55),
	},
	2: {
		"neon_a": Color(0, 0.8, 0.72, 1),
		"neon_b": Color(0.15, 0.95, 1, 1),
		"orb": Color(0, 0.32, 0.3, 1),
		"sweep": Color(0.02, 0.4, 0.38, 1),
		"flash": Color(0.72, 1, 0.98, 1),
		"correction_bg": Color(0.02, 0.115, 0.105, 1),
		"correction_border": Color(0.35, 0.96, 0.89, 0.55),
	},
}

@export var team_number: int = 1:
	set(value):
		team_number = value
		if is_node_ready():
			_apply_team_color()

@export var score_value: int = START_SCORE:
	set(value):
		score_value = value
		if is_node_ready():
			_score_label.text = _format_score(score_value)

@onready var _dim: ColorRect = $Dim
@onready var _card: Control = $Card
@onready var _neon_card: ColorRect = $Card/NeonCard
@onready var _score_glow: TextureRect = $Card/ScoreGlow
@onready var _score_label: Label = $Card/Content/ScoreContent/ScoreLabel
@onready var _progress_track: ColorRect = $Card/Content/ScoreContent/ProgressRail/Track
@onready var _progress_glow: ColorRect = $Card/Content/ScoreContent/ProgressRail/Glow
@onready var _progress_fill: ColorRect = $Card/Content/ScoreContent/ProgressRail/Fill
@onready var _columns: Array = [
	$Card/Content/ScoreContent/Columns/Player1,
	$Card/Content/ScoreContent/Columns/Player2,
	$Card/Content/ScoreContent/Columns/Player3,
	$Card/Content/ScoreContent/Columns/Player4,
]
@onready var _correction_slot: Panel = $Card/Content/ScoreContent/Columns/CorrectionSlot
@onready var _correction_content: VBoxContainer = $Card/Content/ScoreContent/Columns/CorrectionSlot/Content
@onready var _correction_multiplier_label: Label = $Card/Content/ScoreContent/Columns/CorrectionSlot/Content/Multiplier
@onready var _correction_percent_label: Label = $Card/Content/ScoreContent/Columns/CorrectionSlot/Content/Percent

var _score_tween: Tween
var _pulse_tween: Tween
var _flash_tween: Tween
var _entry_tween: Tween
var _hide_tween: Tween
var _progress_tween: Tween
var _progress_total := 0
var _progress_done := 0


func _ready() -> void:
	var material := _neon_card.material
	if material:
		_neon_card.material = material.duplicate()
	_setup_score_glow()
	_apply_team_color()
	_apply_column_tints()
	_score_label.text = _format_score(score_value)
	_card.pivot_offset = _card.size * 0.5
	_reset_progress()


## Показать поп-ап для указанной команды. Очки начинаются с 1 000 000.
func show_team(team: int) -> void:
	if _hide_tween and _hide_tween.is_valid():
		_hide_tween.kill()
	var animate_in := not visible
	team_number = team
	score_value = START_SCORE
	_apply_column_tints()
	for column in _columns:
		column.reset_bonus_colors()
		column.clear_focus()
	hide_correction()
	_reset_progress()
	_reset_score_effects()
	_dim.color = Color(0, 0, 0, 0.65)
	_card.modulate = Color.WHITE
	_card.scale = Vector2.ONE
	visible = true
	if animate_in:
		_play_entry()


## Показывает коррекцию за меньшинство в слоте недостающего игрока.
func set_correction(enabled: bool, percent: float, multiplier: float) -> void:
	_correction_slot.visible = enabled
	if not enabled:
		return
	_correction_slot.modulate = Color.WHITE
	_correction_content.scale = Vector2.ONE
	_correction_multiplier_label.text = "×" + _format_multiplier(multiplier)
	var sign := "+" if percent >= 0.0 else ""
	_correction_percent_label.text = "%s%.1f%%" % [sign, percent]
	_set_correction_color(false)


## Скрывает слот коррекции.
func hide_correction() -> void:
	_correction_slot.visible = false
	_correction_slot.modulate = Color.WHITE
	_correction_content.scale = Vector2.ONE
	_set_correction_color(false)


## Красит число коррекции в зелёный после применения.
func mark_correction_applied() -> void:
	_set_correction_color(true)
	_clear_focus()
	_correction_slot.modulate = Color(1.4, 1.4, 1.4, 1)
	var flash := create_tween()
	flash.tween_property(_correction_slot, "modulate", Color.WHITE, 0.35)
	_correction_content.pivot_offset = _correction_content.size * 0.5
	_correction_content.scale = Vector2(1.06, 1.06)
	var pulse := create_tween()
	pulse.tween_property(_correction_content, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Заполняет колонки игроками команды: ник, аватар, бустеры и их бонусы.
func set_team_players(team_players: Array[PlayerData], catalog: Dictionary, bonuses_by_player: Dictionary) -> void:
	_progress_total = 0
	for index in _columns.size():
		var column = _columns[index]
		if index >= team_players.size():
			column.clear()
			column.visible = false
			continue
		var player: PlayerData = team_players[index]
		var icons: Array[Texture2D] = []
		var descriptions: Array[String] = []
		for booster_id in player.boosters:
			var data: BoosterData = catalog.get(booster_id)
			icons.append(data.icon if data != null else null)
			descriptions.append(tr(data.description) if data != null else "")
			if not booster_id.is_empty():
				_progress_total += 1
		var bonuses: Array[float] = []
		var stored: Array = bonuses_by_player.get(player, [])
		for value in stored:
			bonuses.append(float(value))
		column.visible = true
		column.player_nickname = player.nickname
		column.player_nick_color = player.nick_color
		column.avatar_texture = player.avatar
		column.booster_icons = icons
		column.booster_bonuses = bonuses
		column.booster_descriptions = descriptions
	_reset_progress()


## Красит бонус конкретного бустера в зелёный после применения эффекта,
## подсвечивает его колонку и двигает полосу прогресса.
func mark_bonus_applied(column_index: int, booster_index: int) -> void:
	if column_index < 0 or column_index >= _columns.size():
		return
	_columns[column_index].mark_bonus_applied(booster_index)
	for index in _columns.size():
		_columns[index].set_focused(index == column_index)
	_advance_progress()


func hide_popup() -> void:
	if _score_tween and _score_tween.is_valid():
		_score_tween.kill()
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	if _hide_tween and _hide_tween.is_valid():
		_hide_tween.kill()
	if not visible:
		return
	_hide_tween = create_tween().set_parallel(true)
	_hide_tween.tween_property(_dim, "color:a", 0.0, 0.15)
	_hide_tween.tween_property(_card, "modulate:a", 0.0, 0.15)
	_hide_tween.chain().tween_callback(_finish_hide)


## Анимированно довести очки до target. Скорость и длительность задаются снаружи.
func animate_score(target: int, duration: float) -> Tween:
	if _score_tween and _score_tween.is_valid():
		_score_tween.kill()
	_score_tween = create_tween()
	_score_tween.tween_method(_update_score_text, float(score_value), float(target), duration)
	_score_tween.tween_callback(func() -> void: score_value = target)
	_pulse_score()
	return _score_tween


func _finish_hide() -> void:
	visible = false
	_card.modulate = Color.WHITE
	_card.scale = Vector2.ONE
	_dim.color = Color(0, 0, 0, 0.65)


func _play_entry() -> void:
	_card.pivot_offset = _card.size * 0.5
	_dim.color = Color(0, 0, 0, 0)
	_card.modulate = Color(1, 1, 1, 0)
	_card.scale = Vector2(0.96, 0.96)
	if _entry_tween and _entry_tween.is_valid():
		_entry_tween.kill()
	_entry_tween = create_tween().set_parallel(true)
	_entry_tween.tween_property(_dim, "color:a", 0.65, 0.2)
	_entry_tween.tween_property(_card, "modulate:a", 1.0, 0.2)
	_entry_tween.tween_property(_card, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _pulse_score() -> void:
	var palette: Dictionary = TEAM_COLORS.get(team_number, TEAM_COLORS[1])
	var flash: Color = palette["flash"]
	var glow_color: Color = palette["neon_b"]
	_score_label.pivot_offset = _score_label.size * 0.5
	_score_label.scale = Vector2.ONE
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(_score_label, "scale", Vector2(SCORE_PULSE_SCALE, SCORE_PULSE_SCALE), 0.09) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pulse_tween.tween_property(_score_label, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_score_label.add_theme_color_override("font_color", flash)
	_score_glow.modulate = Color(glow_color.r, glow_color.g, glow_color.b, SCORE_GLOW_ALPHA * 1.9)
	_flash_tween = create_tween().set_parallel(true)
	_flash_tween.tween_method(_apply_score_color, flash, Color.WHITE, 0.35)
	_flash_tween.tween_property(_score_glow, "modulate:a", SCORE_GLOW_ALPHA, 0.45)


func _apply_score_color(color: Color) -> void:
	_score_label.add_theme_color_override("font_color", color)


func _reset_score_effects() -> void:
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_score_label.add_theme_color_override("font_color", Color.WHITE)
	_score_label.scale = Vector2.ONE
	_score_glow.modulate = _team_glow_color()


func _reset_progress() -> void:
	_progress_done = 0
	if _progress_tween and _progress_tween.is_valid():
		_progress_tween.kill()
	_progress_fill.anchor_right = 0.0
	_progress_glow.anchor_right = 0.0


func _advance_progress() -> void:
	_progress_done += 1
	var ratio := 0.0
	if _progress_total > 0:
		ratio = clampf(float(_progress_done) / float(_progress_total), 0.0, 1.0)
	if _progress_tween and _progress_tween.is_valid():
		_progress_tween.kill()
	_progress_tween = create_tween().set_parallel(true)
	_progress_tween.tween_property(_progress_fill, "anchor_right", ratio, 0.2)
	_progress_tween.tween_property(_progress_glow, "anchor_right", ratio, 0.2)


func _clear_focus() -> void:
	for column in _columns:
		column.clear_focus()


func _setup_score_glow() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0.65))
	gradient.set_color(1, Color(1, 1, 1, 0.0))
	gradient.add_point(0.5, Color(1, 1, 1, 0.22))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 512
	texture.height = 256
	_score_glow.texture = texture


func _team_glow_color() -> Color:
	var palette: Dictionary = TEAM_COLORS.get(team_number, TEAM_COLORS[1])
	var color: Color = palette["neon_b"]
	return Color(color.r, color.g, color.b, SCORE_GLOW_ALPHA)


func _update_score_text(value: float) -> void:
	_score_label.text = _format_score(int(round(value)))


func _set_correction_color(applied: bool) -> void:
	if not applied:
		_apply_correction_color(CORRECTION_PENDING_COLOR)
		return
	var tween := create_tween()
	tween.tween_method(_apply_correction_color, CORRECTION_PENDING_COLOR, CORRECTION_APPLIED_COLOR, 0.25)


func _apply_correction_color(color: Color) -> void:
	_correction_multiplier_label.add_theme_color_override("font_color", color)
	_correction_percent_label.add_theme_color_override("font_color", color)


func _format_multiplier(value: float) -> String:
	var text := "%.3f" % value
	while text.ends_with("0") and text.length() > 4:
		text = text.left(text.length() - 1)
	return text


func _apply_team_color() -> void:
	var palette: Dictionary = TEAM_COLORS.get(team_number, TEAM_COLORS[1])
	var material := _neon_card.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("neon_a", palette["neon_a"])
		material.set_shader_parameter("neon_b", palette["neon_b"])
		material.set_shader_parameter("orb_color", palette["orb"])
		material.set_shader_parameter("sweep_color", palette["sweep"])
	var progress: Color = palette["neon_b"]
	_progress_track.color = Color(progress.r, progress.g, progress.b, 0.18)
	_progress_glow.color = Color(progress.r, progress.g, progress.b, 0.22)
	_progress_fill.color = progress
	_score_glow.modulate = _team_glow_color()
	var correction_style := _correction_slot.get_theme_stylebox("panel")
	if correction_style is StyleBoxFlat:
		var style := (correction_style as StyleBoxFlat).duplicate() as StyleBoxFlat
		style.bg_color = palette["correction_bg"]
		style.border_color = palette["correction_border"]
		style.set_border_width_all(1)
		style.set_corner_radius_all(12)
		_correction_slot.add_theme_stylebox_override("panel", style)


func _apply_column_tints() -> void:
	for index in _columns.size():
		_columns[index].apply_team_tint(team_number, index)


func _format_score(value: int) -> String:
	var digits := str(value)
	var grouped := ""
	while digits.length() > 3:
		grouped = " " + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return digits + grouped
