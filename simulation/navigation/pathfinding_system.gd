class_name PathfindingSystem
extends RefCounted

const TILE_SIZE: int = MovementSystem.TILE_SIZE

var _grid: AStarGrid2D = AStarGrid2D.new()
var _objects: Dictionary[Vector2i, bool] = {}
var check_routes := false


func _init(
	world_size: Vector2i,
	is_walkable: Callable,
	world: WorldData = null
) -> void:
	_grid.region = Rect2i(
		Vector2i.ZERO,
		world_size
	)

	_grid.cell_size = Vector2(
		TILE_SIZE,
		TILE_SIZE
	)

	# Разрешаем движение по диагонали,
	# но запрещаем срезать углы препятствий.
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES

	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE

	_grid.update()

	# Заполняем навигационную сетку.
	# Это выполняется один раз при создании мира.
	for y in range(world_size.y):
		for x in range(world_size.x):
			var cell := Vector2i(x, y)

			if not is_walkable.call(cell_to_position(cell)):
				_grid.set_point_solid(cell, true)
			elif world != null and ResourceGenerator.has_tree(world, cell):
				_objects[cell] = true
				_grid.set_point_solid(cell, true)


func set_obstacle(cell: Vector2i, solid: bool) -> void:
	if not _grid.region.has_point(cell) or solid == _objects.has(cell):
		return
	if solid:
		_objects[cell] = true
		check_routes = true
	else:
		_objects.erase(cell)
	_grid.set_point_solid(cell, solid)


# Переводим мировую позицию в координаты клетки.
func position_to_cell(position: Vector2) -> Vector2i:
	return Vector2i(
		floori(position.x / TILE_SIZE),
		floori(position.y / TILE_SIZE)
	)


# Получаем центр клетки.
func cell_to_position(cell: Vector2i) -> Vector2:
	return Vector2(
		(float(cell.x) + 0.5) * TILE_SIZE,
		(float(cell.y) + 0.5) * TILE_SIZE
	)


# Проверяем, доступна ли клетка.
func is_cell_walkable(cell: Vector2i) -> bool:
	if not _grid.region.has_point(cell):
		return false

	return not _grid.is_point_solid(cell)


# Поиск полного маршрута до конечной позиции.
func find_path(
	start_position: Vector2,
	target_position: Vector2,
	enter_hut := false
) -> PackedVector2Array:
	var result := PackedVector2Array()

	if not start_position.is_finite():
		return result

	if not target_position.is_finite():
		return result

	var start_cell: Vector2i = position_to_cell(
		start_position
	)

	var target_cell: Vector2i = position_to_cell(
		target_position
	)

	if not is_cell_walkable(start_cell) and not _objects.has(start_cell):
		return result

	if not is_cell_walkable(target_cell) and not (enter_hut and _objects.has(target_cell)):
		return result

	# Если обе позиции находятся в одной клетке,
	# поиск пути не требуется.
	if start_cell == target_cell:
		result.append(target_position)
		return result

	# Только конечная клетка разрешённого входа и исходная клетка выхода.
	# Восстанавливаем сетку до любых сигналов или возврата из функции.
	var exiting := _objects.has(start_cell)
	var entering := _objects.has(target_cell)
	if exiting:
		_grid.set_point_solid(start_cell, false)
	if entering:
		_grid.set_point_solid(target_cell, false)
	var cells: Array[Vector2i] = _grid.get_id_path(
		start_cell,
		target_cell,
		false
	)
	if exiting:
		_grid.set_point_solid(start_cell, true)
	if entering:
		_grid.set_point_solid(target_cell, true)

	if cells.is_empty():
		return result

	# При необходимости сначала идём в центр
	# текущей клетки.
	var start_center: Vector2 = cell_to_position(
		start_cell
	)

	if start_position != start_center:
		result.append(start_center)

	# Сохраняем только точки смены направления.
	# Это уменьшает размер маршрута.
	for index in range(1, cells.size() - 1):
		var previous_direction: Vector2i = (
			cells[index] - cells[index - 1]
		)

		var next_direction: Vector2i = (
			cells[index + 1] - cells[index]
		)

		if previous_direction != next_direction:
			result.append(
				cell_to_position(cells[index])
			)

	var target_center: Vector2 = cell_to_position(
		target_cell
	)

	result.append(target_center)

	# Движение должно завершиться именно
	# в указанной игроком позиции.
	if target_center != target_position:
		result.append(target_position)

	return result
