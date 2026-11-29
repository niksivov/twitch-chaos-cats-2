extends Control

## Центрирует UI-кадр проекта (1280×720) в расширенном окне.
## Фон при этом занимает весь экран: в project.godot стоит
## window/stretch/aspect = "expand", а TextureRect фона растянут
## с сохранением пропорций (keep aspect covered).

const FALLBACK_SIZE := Vector2(1280.0, 720.0)


func _ready() -> void:
	get_viewport().size_changed.connect(_update_frame)
	_update_frame()


func _update_frame() -> void:
	var design_size := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
	)
	if design_size.x <= 0.0 or design_size.y <= 0.0:
		design_size = FALLBACK_SIZE
	var viewport_size := get_viewport_rect().size
	var margin := Vector2(
		maxf(0.0, (viewport_size.x - design_size.x) * 0.5),
		maxf(0.0, (viewport_size.y - design_size.y) * 0.5)
	)
	offset_left = margin.x
	offset_top = margin.y
	offset_right = -margin.x
	offset_bottom = -margin.y
