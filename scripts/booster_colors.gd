class_name BoosterColors
extends RefCounted

## Палитра цветов бустеров и маленькие квадратики для подсказок.
## Маска цветов хранится в BoosterData.colors (1, 2, 4, 8, 16).

const SWATCHES := {
	1: Color(0.929, 0.271, 0.290),
	2: Color(0.361, 0.851, 0.380),
	4: Color(0.310, 0.561, 1.0),
	8: Color(1.0, 0.839, 0.220),
	16: Color(0.710, 0.420, 1.0),
}

const ORDER := [1, 2, 4, 8, 16]


## Цвета бустера в порядке: красный, зелёный, синий, жёлтый, фиолетовый.
static func swatches(mask: int) -> Array[Color]:
	var result: Array[Color] = []
	for bit in ORDER:
		if (mask & int(bit)) != 0:
			var color: Color = SWATCHES[bit]
			result.append(color)
	return result


## Заполняет контейнер квадратиками цветов бустера и возвращает их число.
static func fill_chips(container: HBoxContainer, mask: int, chip_size: float, gap: int = 3) -> int:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	container.add_theme_constant_override("separation", gap)
	var colors := swatches(mask)
	for color in colors:
		var chip := Panel.new()
		chip.custom_minimum_size = Vector2(chip_size, chip_size)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(2)
		style.set_border_width_all(1)
		style.border_color = Color(1, 1, 1, 0.25)
		chip.add_theme_stylebox_override("panel", style)
		container.add_child(chip)
	container.visible = not colors.is_empty()
	return colors.size()
