class_name PathMovementSystem
extends MovementSystem

var navigation: PathfindingSystem

var _route_registry: CharacterRegistry
var _segment_movement: MovementSystem

var _routes: Dictionary = {}


class ActiveRoute:
	var enter_hut := false
	var target: Vector2
	var points: PackedVector2Array
	var next_index: int = 0


func _init(
	new_world: WorldData,
	new_registry: CharacterRegistry
) -> void:
	super(new_world, new_registry)

	_route_registry = new_registry

	# Используем уже проверенную систему движения
	# для перемещения между точками маршрута.
	_segment_movement = MovementSystem.new(
		new_world,
		new_registry
	)

	navigation = PathfindingSystem.new(
		Vector2i(
			new_world.width,
			new_world.height
		),
		Callable(
			_segment_movement,
			"is_position_walkable"
		),
		new_world
	)

	_segment_movement.position_changed.connect(
		_on_segment_position_changed
	)

	_segment_movement.movement_blocked.connect(
		_on_segment_blocked
	)


# Назначаем новый маршрут.
func set_target(
	character_id: int,
	target: Vector2
) -> bool:
	return _plan(character_id, target, false)


func enter_hut(character_id: int, target: Vector2) -> bool:
	return _plan(character_id, target, true)


func _plan(character_id: int, target: Vector2, entry: bool, recalculate := false) -> bool:
	var character: CharacterData = _route_registry.get_character(
		character_id
	)

	if character == null or not character.is_alive:
		return false

	# Повтор команды сохраняет текущий отрезок, включая обход препятствий.
	var previous: ActiveRoute = _routes.get(character_id)
	if not recalculate and previous != null and previous.target == target and previous.enter_hut == entry:
		return true

	var start := character.position if recalculate else _reroute_origin(character)
	if start != character.position and not navigation.is_cell_walkable(navigation.position_to_cell(start)):
		start = character.position
	var points := navigation.find_path(start, target, entry)

	# Если путь не найден, сохраняем прежний маршрут.
	if points.is_empty():
		return false
	if start != character.position and points[0] != start:
		points.insert(0, start)

	if not _segment_movement.set_target(
		character_id,
		points[0]
	):
		return false

	var route := ActiveRoute.new()
	route.enter_hut = entry

	route.target = target
	route.points = points

	_routes[character_id] = route

	movement_started.emit(character_id)

	return true


func _reroute_origin(character: CharacterData) -> Vector2:
	var position := character.position
	var route: ActiveRoute = _routes.get(character.id)
	if route == null:
		return position
	var cell := navigation.position_to_cell(position)
	var center := navigation.cell_to_position(cell)
	if position.is_equal_approx(center):
		return position
	# Длинный прямой участок хранит только точку поворота. Завершаем один шаг.
	var waypoint := route.points[route.next_index]
	var direction := waypoint - center
	if (position - center).dot(direction) <= 0.0:
		return center
	var next_cell := cell + (navigation.position_to_cell(waypoint) - cell).sign()
	return navigation.cell_to_position(next_cell)


# Возвращаем конечную цель, а не промежуточную точку.
func get_target(character_id: int) -> Vector2:
	if not _routes.has(character_id):
		return Vector2.ZERO

	var route: ActiveRoute = _routes[character_id]

	return route.target


func is_moving(character_id: int) -> bool:
	return _routes.has(character_id)


func get_moving_count() -> int:
	return _routes.size()


# Полностью отменяем маршрут.
func stop_character(character_id: int) -> bool:
	if not _routes.erase(character_id):
		return false

	_segment_movement.stop_character(
		character_id
	)

	movement_finished.emit(character_id)

	return true


# Возвращаем оставшиеся точки маршрута
# для отображения на карте.
func get_remaining_path(
	character_id: int
) -> PackedVector2Array:
	var result := PackedVector2Array()

	if not _routes.has(character_id):
		return result

	var route: ActiveRoute = _routes[character_id]

	for index in range(
		route.next_index,
		route.points.size()
	):
		result.append(route.points[index])

	return result


func update(delta: float) -> void:
	if delta <= 0.0 or _routes.is_empty():
		return

	if navigation.check_routes:
		navigation.check_routes = false
		for id: int in _routes.keys():
			var route: ActiveRoute = _routes.get(id)
			var actor := _route_registry.get_character(id)
			if route != null and actor != null and _route_blocked(actor.position, route):
				if not _plan(id, route.target, route.enter_hut, true):
					_on_segment_blocked(id)
	_segment_movement.update(delta)

	for key in _routes.keys():
		var character_id: int = int(key)

		if not _routes.has(character_id):
			continue

		var character: CharacterData = _route_registry.get_character(
			character_id
		)

		if character == null or not character.is_alive:
			stop_character(character_id)
			continue

		# Текущий участок пути ещё выполняется.
		if _segment_movement.is_moving(character_id):
			continue

		var route: ActiveRoute = _routes[character_id]

		# Убеждаемся, что персонаж достиг
		# промежуточной точки.
		if character.position.distance_to(
			route.points[route.next_index]
		) > 0.1:
			_on_segment_blocked(character_id)
			continue

		route.next_index += 1

		# Все участки маршрута пройдены.
		if route.next_index >= route.points.size():
			_routes.erase(character_id)
			movement_finished.emit(character_id)
			continue

		# Начинаем следующий участок маршрута.
		if not _segment_movement.set_target(
			character_id,
			route.points[route.next_index]
		):
			_on_segment_blocked(character_id)


# Сжатый маршрут содержит только повороты. Проверяем клетки между ними
# при появлении препятствий и после загрузки старого сохранения.
func _route_blocked(position: Vector2, route: ActiveRoute) -> bool:
	var cell := navigation.position_to_cell(position)
	for index in range(route.next_index, route.points.size()):
		var end := navigation.position_to_cell(route.points[index])
		while cell != end:
			var step := (end - cell).sign()
			if step.x != 0 and step.y != 0:
				if not navigation.is_cell_walkable(cell + Vector2i(step.x, 0)) or not navigation.is_cell_walkable(cell + Vector2i(0, step.y)):
					return true
			cell += step
			if not navigation.is_cell_walkable(cell) and not (route.enter_hut and index == route.points.size() - 1 and cell == end):
				return true
	return false


func _on_segment_position_changed(
	character_id: int
) -> void:
	position_changed.emit(character_id)


func _on_segment_blocked(
	character_id: int
) -> void:
	if not _routes.erase(character_id):
		return

	_segment_movement.stop_character(character_id)

	movement_finished.emit(character_id)
	movement_blocked.emit(character_id)
