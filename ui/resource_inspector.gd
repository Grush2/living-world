
class_name ResourceInspector
extends CanvasLayer

var world: WorldData
var resources: ResourceData
var renderer: WorldRenderer

var _panel: PanelContainer
var _label: Label
var construction: ActionQueueSystem.ConstructionSystem

var _last_cell := Vector2i(-1, -1)
var _refresh_elapsed: float = 0.0

const TERRAIN_NAMES: Array[String] = [
	"Глубокая вода",
	"Мелководье",
	"Побережье",
	"Равнина",
	"Холмы",
	"Горы",
	"Высокогорье"
]

const BIOME_NAMES: Array[String] = [
	"Водный биом",
	"Тундра",
	"Тайга",
	"Луга",
	"Лиственный лес",
	"Степь",
	"Пустыня",
	"Саванна",
	"Тропический лес"
]


# Создание интерфейса
func _ready() -> void:

	_panel = PanelContainer.new()
	_panel.position = Vector2(12, TimeControls.HEADER_BOTTOM)
	_panel.custom_minimum_size = Vector2(260, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	add_child(_panel)

	var margin := MarginContainer.new()

	margin.add_theme_constant_override(
		"margin_left", 12
	)
	margin.add_theme_constant_override(
		"margin_right", 12
	)
	margin.add_theme_constant_override(
		"margin_top", 10
	)
	margin.add_theme_constant_override(
		"margin_bottom", 10
	)

	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel.add_child(margin)

	_label = Label.new()
	_label.add_theme_constant_override("line_spacing", 0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_label.add_theme_font_size_override(
		"font_size", 14
	)

	_label.text = "Наведи курсор на карту"

	margin.add_child(_label)


# Подключение данных
func setup(
	new_world: WorldData,
	new_resources: ResourceData,
	new_renderer: WorldRenderer
) -> void:

	world = new_world
	resources = new_resources
	renderer = new_renderer


func invalidate_cell() -> void:
	_last_cell = Vector2i(-1, -1)


# Определение клетки под курсором
func _process(delta: float) -> void:

	if world == null:
		return

	if resources == null or renderer == null:
		return

	var mouse_position: Vector2 = (
		renderer.get_local_mouse_position()
	)

	var cell := Vector2i(
		floori(mouse_position.x / WorldRenderer.TILE_SIZE),
		floori(mouse_position.y / WorldRenderer.TILE_SIZE)
	)

	if not world.is_inside(cell.x, cell.y):

		_label.text = "Наведи курсор на карту"
		_last_cell = Vector2i(-1, -1)

		return

	_refresh_elapsed += delta
	if cell == _last_cell and _refresh_elapsed < 0.25:
		return

	_refresh_elapsed = 0.0
	_last_cell = cell

	_show_cell(cell.x, cell.y)


# Отображение информации о клетке
func _show_cell(x: int, y: int) -> void:

	var terrain_type: int = world.get_terrain(x, y)
	var biome_type: int = world.get_biome(x, y)

	var lines: PackedStringArray = PackedStringArray()

	lines.append("ИНФОРМАЦИЯ О КЛЕТКЕ")
	lines.append("")
	lines.append("Координаты: %d, %d" % [x, y])
	lines.append("Местность: " + TERRAIN_NAMES[terrain_type])
	lines.append("Биом: " + BIOME_NAMES[biome_type])
	var water_name: String = world.get_water_name(Vector2i(x, y))
	if not water_name.is_empty():
		lines.append("Тип воды: " + water_name)

	lines.append(
		"Высота: %d%%" % roundi(world.get_elevation(x, y) * 100.0)
	)

	lines.append(
		"Температура: %d%%"
		% roundi(world.get_temperature(x, y) * 100.0)
	)

	lines.append(
		"Влажность: %d%%"
		% roundi(world.get_moisture(x, y) * 100.0)
	)

	lines.append(
		"Плодородие: %d%%"
		% roundi(resources.get_fertility(x, y) * 100.0)
	)

	lines.append("")
	if construction != null:
		var cell := Vector2i(x, y)
		var site := construction.describe(cell)
		if not site.is_empty():
			lines.append(site)
			var owner := construction.owner_name(cell)
			if not owner.is_empty():
				lines.append("Владелец: " + owner)
			lines.append("")
	lines.append("ПРИРОДНЫЕ РЕСУРСЫ")

	var found_resources: bool = false

	for i in range(ResourceData.RESOURCE_COUNT):

		var capacity: float = resources.get_capacity(x, y, i)
		if capacity <= 0.0:
			continue

		found_resources = true
		var amount: float = resources.get_amount(x, y, i)
		lines.append(stock_text(i, amount, capacity))
		if resources.is_renewable(i):
			lines.append("  " + regrowth_text(i))
		else:
			lines.append("  Невозобновляемый")

	if world.is_water(x, y):
		lines.append("Запас воды условно неисчерпаем")
	elif not found_resources:
		lines.append("Нет ресурсов")

	var description: String = "\n".join(lines)
	if _label.text != description:
		_label.text = description
		_panel.reset_size()


static func stock_text(kind: int, amount: float, capacity: float) -> String:
	var percent := floori(amount * 100.0 / capacity) if capacity > 0 else 0
	return "%s: %d / %d · %d%%" % [ResourceData.RESOURCE_NAMES[kind], floori(amount), floori(capacity), percent]


static func regrowth_text(kind: int) -> String:
	return "Полное восстановление за %d с" % ceili(1.0 / ResourceData.REGROWTH_RATES[kind])
