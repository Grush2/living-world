
class_name MovementSystem
extends RefCounted

signal movement_started(character_id: int)
signal movement_finished(character_id: int)
signal movement_blocked(character_id: int)
signal position_changed(character_id: int)

# Базовые параметры движения
const TILE_SIZE: int = 32
const BASE_SPEED: float = 64.0
const ARRIVAL_DISTANCE: float = 0.1

# Максимальный размер шага проверки местности
const MAX_MOVEMENT_STEP: float = 4.0

var world: WorldData
var registry: CharacterRegistry

# Цели только активно движущихся персонажей
var _targets: Dictionary = {}


# Подключение мира и реестра
func _init(
	new_world: WorldData,
	new_registry: CharacterRegistry
) -> void:

	world = new_world
	registry = new_registry


# Проверка проходимости позиции
func is_position_walkable(
	position: Vector2
) -> bool:

	if not position.is_finite():

		return false

	var cell := Vector2i(
		floori(position.x / TILE_SIZE),
		floori(position.y / TILE_SIZE)
	)

	if not world.is_inside(cell.x, cell.y):

		return false

	var terrain: int = world.get_terrain(
		cell.x,
		cell.y
	)

	match terrain:

		WorldData.Terrain.DEEP_WATER:
			return false

		WorldData.Terrain.SHALLOW_WATER:
			return false

		WorldData.Terrain.HIGH_MOUNTAINS:
			return false

	return true


# Назначение цели движения
func set_target(
	character_id: int,
	target_position: Vector2
) -> bool:

	var character: CharacterData = (
		registry.get_character(character_id)
	)

	if character == null:

		return false

	if not character.is_alive:

		return false

	if not is_position_walkable(target_position):

		return false

	_targets[character_id] = target_position

	character.activity = CharacterData.Activity.MOVING

	movement_started.emit(character_id)

	return true


# Проверка наличия цели
func is_moving(character_id: int) -> bool:

	return _targets.has(character_id)


# Получение текущей цели
func get_target(character_id: int) -> Vector2:

	return _targets.get(
		character_id,
		Vector2.ZERO
	)


# Количество движущихся персонажей
func get_moving_count() -> int:

	return _targets.size()


# Остановка движения
func stop_character(character_id: int) -> bool:

	if not _targets.has(character_id):

		return false

	_targets.erase(character_id)

	var character: CharacterData = (
		registry.get_character(character_id)
	)

	if character != null:

		if character.is_alive:

			character.activity = (
				CharacterData.Activity.IDLE
			)

	movement_finished.emit(character_id)

	return true


# Расчёт скорости персонажа
func get_movement_speed(
	character: CharacterData
) -> float:

	var agility: float = (
		character.attributes.get_value(
			CharacterAttributes.Attribute.AGILITY
		)
	)

	# Ловкость 10 соответствует базовой скорости
	var agility_modifier: float = clampf(
		1.0 + (agility - 10.0) * 0.02,
		0.5,
		2.0
	)

	var cell: Vector2i = character.get_cell(
		TILE_SIZE
	)

	var terrain: int = world.get_terrain(
		cell.x,
		cell.y
	)

	var terrain_modifier: float = 1.0

	match terrain:

		WorldData.Terrain.COAST:
			terrain_modifier = 0.85

		WorldData.Terrain.HILLS:
			terrain_modifier = 0.70

		WorldData.Terrain.MOUNTAINS:
			terrain_modifier = 0.40

	return (
		BASE_SPEED
		* agility_modifier
		* terrain_modifier
	)


# Обновление системы на тике симуляции
func update(delta: float) -> void:

	if delta <= 0.0:

		return

	if _targets.is_empty():

		return

	# Копия ключей позволяет безопасно
	# удалять завершённые команды
	var active_ids: Array = _targets.keys()

	for character_id in active_ids:

		_update_character(
			int(character_id),
			delta
		)


# Обновление отдельного персонажа
func _update_character(
	character_id: int,
	delta: float
) -> void:

	var character: CharacterData = (
		registry.get_character(character_id)
	)

	if character == null:

		_targets.erase(character_id)

		return

	if not character.is_alive:

		_targets.erase(character_id)

		return

	if not _targets.has(character_id):

		return

	var target: Vector2 = _targets[character_id]

	var distance: float = (
		character.position.distance_to(target)
	)

	if distance <= ARRIVAL_DISTANCE:

		character.position = target

		position_changed.emit(character_id)

		stop_character(character_id)

		return

	var speed: float = get_movement_speed(
		character
	)

	var remaining_distance: float = minf(
		speed * delta,
		distance
	)

	var direction: Vector2 = (
		character.position.direction_to(target)
	)

	var original_position: Vector2 = (
		character.position
	)

	# Проверяем движение небольшими шагами,
	# чтобы не перескакивать через препятствия
	while remaining_distance > 0.0001:

		var step: float = minf(
			remaining_distance,
			MAX_MOVEMENT_STEP
		)

		var next_position: Vector2 = (
			character.position
			+ direction * step
		)

		if not _is_step_walkable(
			character.position,
			next_position
		):

			if character.position != original_position:

				position_changed.emit(character_id)

			stop_character(character_id)

			movement_blocked.emit(character_id)

			return

		character.position = next_position

		remaining_distance -= step

	# Проверка достижения цели
	if character.position.distance_to(target) <= ARRIVAL_DISTANCE:

		character.position = target

		position_changed.emit(character_id)

		stop_character(character_id)

		return

	if character.position != original_position:

		position_changed.emit(character_id)


# Проверка отдельного шага
func _is_step_walkable(
	from_position: Vector2,
	to_position: Vector2
) -> bool:

	if not is_position_walkable(to_position):

		return false

	var from_cell := Vector2i(
		floori(from_position.x / TILE_SIZE),
		floori(from_position.y / TILE_SIZE)
	)

	var to_cell := Vector2i(
		floori(to_position.x / TILE_SIZE),
		floori(to_position.y / TILE_SIZE)
	)

	# Запрещаем проход по диагонали
	# между непроходимыми клетками
	if (
		from_cell.x != to_cell.x
		and from_cell.y != to_cell.y
	):

		var first_corner := Vector2(
			to_position.x,
			from_position.y
		)

		var second_corner := Vector2(
			from_position.x,
			to_position.y
		)

		if not is_position_walkable(first_corner):

			return false

		if not is_position_walkable(second_corner):

			return false

	return true
