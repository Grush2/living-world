
class_name CharacterRenderer
extends Node2D

const NatureSprites = preload("res://presentation/world/nature_sprites.gd")
var nature: NatureSprites
var visible_tree_count: int = 0

var registry: CharacterRegistry

const MARKER_RADIUS: float = 10.0
const MIN_SCREEN_RADIUS: float = 3.5
const MIN_SELECTION_RADIUS: float = 7.0

const MALE_COLOR: Color = Color("#82c7ff")
const FEMALE_COLOR: Color = Color("#efa8d8")
const OUTLINE_COLOR: Color = Color("#20252b")

# Цвет обозначения главного персонажа
const PLAYER_COLOR: Color = Color("#ffd54f")

var _selected_id: int = -1
var _player_character_id: int = -1


func set_nature(sprites: NatureSprites) -> void:
	nature = sprites
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_notify_transform(true)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and nature != null:
		queue_redraw()


# Подключение реестра
func setup(
	new_registry: CharacterRegistry
) -> void:

	registry = new_registry

	queue_redraw()


# Установка главного персонажа
func set_player_character(
	character_id: int
) -> void:

	_player_character_id = character_id

	queue_redraw()


# Выбор персонажа для просмотра
func set_selected_character(
	character_id: int
) -> void:

	_selected_id = character_id

	queue_redraw()


# Масштаб отображения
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


# Радиус выбора мышью
func get_selection_radius() -> float:

	return maxf(
		get_marker_radius(),
		MIN_SELECTION_RADIUS / get_screen_scale()
	)


# Отображение жителей
func _draw() -> void:

	if registry == null:

		return

	var radius: float = get_marker_radius()

	var outline_width: float = radius * 0.18

	var living_characters := (
		registry.get_living_characters()
	)

	if nature != null:
		_draw_depth_sorted(living_characters, radius, outline_width)
	else:
		_draw_characters(living_characters, radius, outline_width)

	var selected: CharacterData = registry.get_character(_selected_id)
	if selected != null and selected.is_alive:
		draw_arc(selected.position, radius * 1.9, 0.0, TAU, 32, Color.WHITE, outline_width, true)


func _draw_depth_sorted(characters: Array[CharacterData], radius: float, outline_width: float) -> void:
	var view: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var selection_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	var trees: Array[Vector2] = nature.visible_trees(view, get_screen_scale())
	visible_tree_count = trees.size()
	var shadows_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	nature.draw_shadows(self, trees)
	var sprites_start: int = Time.get_ticks_usec() if nature.profile_enabled else 0
	characters.sort_custom(func(a: CharacterData, b: CharacterData) -> bool:
		return a.id < b.id if a.position.y == b.position.y else a.position.y < b.position.y)
	var tree_index: int = 0
	for character: CharacterData in characters:
		while tree_index < trees.size() and trees[tree_index].y <= character.position.y:
			nature.draw_tree(self, trees[tree_index])
			tree_index += 1
		_draw_character(character, radius, outline_width)
	while tree_index < trees.size():
		nature.draw_tree(self, trees[tree_index])
		tree_index += 1
	if nature.profile_enabled:
		nature.profile["select_total_ms"] = (shadows_start - selection_start) / 1000.0
		nature.profile["shadow_submit_ms"] = (sprites_start - shadows_start) / 1000.0
		nature.profile["sprite_submit_ms"] = (Time.get_ticks_usec() - sprites_start) / 1000.0


func _draw_characters(living_characters: Array[CharacterData], radius: float, outline_width: float) -> void:
	# Сначала рисуем обычных жителей
	for character in living_characters:

		if character.id == _player_character_id:

			continue

		_draw_character(
			character,
			radius,
			outline_width
		)

	# Главного персонажа рисуем последним
	# чтобы он был виден поверх остальных
	var player_character: CharacterData = (
		registry.get_character(
			_player_character_id
		)
	)

	if player_character != null:

		if player_character.is_alive:

			_draw_character(
				player_character,
				radius,
				outline_width
			)



# Отображение отдельного персонажа
func _draw_character(
	character: CharacterData,
	radius: float,
	outline_width: float
) -> void:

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

	# Золотой контур главного персонажа
	if character.id == _player_character_id:

		draw_arc(
			character.position,
			radius * 1.45,
			0.0,
			TAU,
			32,
			PLAYER_COLOR,
			outline_width * 1.8,
			true
		)


# Поиск персонажа под курсором
func find_character_at(
	local_position: Vector2
) -> CharacterData:

	if registry == null:

		return null

	var best_character: CharacterData = null

	var best_distance: float = (
		get_selection_radius()
	)

	for character in registry.get_living_characters():

		var distance: float = (
			character.position.distance_to(
				local_position
			)
		)

		if distance <= best_distance:

			best_distance = distance

			best_character = character

	return best_character
