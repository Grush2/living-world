
class_name CharacterRenderer
extends Node2D

var registry: CharacterRegistry

const MARKER_RADIUS: float = 10.0
const MIN_SCREEN_RADIUS: float = 3.5

# Минимальный радиус выбора в экранных пикселях
const MIN_SELECTION_RADIUS: float = 7.0

const MALE_COLOR: Color = Color("#82c7ff")
const FEMALE_COLOR: Color = Color("#efa8d8")
const OUTLINE_COLOR: Color = Color("#20252b")

var _selected_id: int = -1


# Подключение реестра персонажей
func setup(
	new_registry: CharacterRegistry
) -> void:

	registry = new_registry

	queue_redraw()


# Выбор персонажа
func set_selected_character(character_id: int) -> void:

	_selected_id = character_id

	queue_redraw()


# Получение масштаба отображения
func get_screen_scale() -> float:

	return maxf(
		get_global_transform_with_canvas().x.length(),
		0.001
	)


# Размер видимого маркера
func get_marker_radius() -> float:

	return maxf(
		MARKER_RADIUS,
		MIN_SCREEN_RADIUS / get_screen_scale()
	)


# Радиус выбора персонажа мышью
func get_selection_radius() -> float:

	return maxf(
		get_marker_radius(),
		MIN_SELECTION_RADIUS / get_screen_scale()
	)


# Отображение персонажей
func _draw() -> void:

	if registry == null:

		return

	var radius: float = get_marker_radius()

	var outline_width: float = radius * 0.18

	for character in registry.get_living_characters():

		var marker_color: Color = MALE_COLOR

		if character.sex == CharacterData.Sex.FEMALE:

			marker_color = FEMALE_COLOR

		# Внешний контур
		draw_circle(
			character.position,
			radius + outline_width,
			OUTLINE_COLOR
		)

		# Основной маркер
		draw_circle(
			character.position,
			radius,
			marker_color
		)

		# Выделение выбранного персонажа
		if character.id == _selected_id:

			draw_arc(
				character.position,
				radius * 1.5,
				0.0,
				TAU,
				32,
				Color.WHITE,
				outline_width,
				true
			)


# Поиск ближайшего персонажа под курсором
func find_character_at(
	local_position: Vector2
) -> CharacterData:

	if registry == null:

		return null

	var best_character: CharacterData = null

	var best_distance: float = get_selection_radius()

	for character in registry.get_living_characters():

		var distance: float = character.position.distance_to(
			local_position
		)

		if distance <= best_distance:

			best_distance = distance

			best_character = character

	return best_character
