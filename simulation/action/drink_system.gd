class_name DrinkSystem
extends RefCounted

const NPC_SEARCH_DISTANCE: int = 12
const NO_SHORE: Vector2i = WaterMap.INVALID_CELL

var world: WorldData
var _movement: PathMovementSystem
var _shore: PackedInt32Array
var _source: PackedInt32Array


func _init(movement: PathMovementSystem) -> void:
	_movement = movement
	world = movement.world
	_build_index()


func nearest_shore(position: Vector2) -> Vector2i:
	var cell: Vector2i = _movement.navigation.position_to_cell(position)
	if _shore.is_empty() or not world.is_inside(cell.x, cell.y):
		return NO_SHORE
	return _cell(_shore[world.get_index(cell.x, cell.y)])


func source_for_shore(shore: Vector2i) -> Vector2i:
	if _source.is_empty() or not world.is_inside(shore.x, shore.y):
		return NO_SHORE
	return _cell(_source[world.get_index(shore.x, shore.y)])


func source_error(source: Vector2i) -> String:
	match world.get_water_type(source):
		WorldData.WaterType.SALT:
			return "Солёная вода не утоляет жажду"
		WorldData.WaterType.FRESH:
			return ""
	return "В выбранной клетке нет пресной воды"


func valid_shore(source: Vector2i, shore: Vector2i) -> bool:
	var direction: Vector2i = source - shore
	return (source_error(source).is_empty() and absi(direction.x) + absi(direction.y) == 1
		and _movement.navigation.is_cell_walkable(shore))


func find_shore(origin: Vector2, source: Vector2i) -> Vector2i:
	var nearest: Vector2i = NO_SHORE
	var best_distance: float = INF
	for direction in WaterMap.DIRECTIONS:
		var candidate: Vector2i = source + direction
		if not _movement.navigation.is_cell_walkable(candidate):
			continue
		var target: Vector2 = GatherSystem.cell_center(candidate)
		var distance: float = origin.distance_squared_to(target)
		if distance < best_distance and not _movement.navigation.find_path(origin, target).is_empty():
			nearest = candidate
			best_distance = distance
	return nearest


func _build_index() -> void:
	if not world.water_types.has(WorldData.WaterType.FRESH):
		return
	var size: int = world.width * world.height
	_shore.resize(size)
	_shore.fill(-1)
	_source.resize(size)
	_source.fill(-1)
	var distance := PackedByteArray()
	distance.resize(size)
	var frontier := PackedInt32Array()
	for index in range(size):
		if world.water_types[index] != WorldData.WaterType.FRESH:
			continue
		var water: Vector2i = _cell(index)
		for direction in WaterMap.DIRECTIONS:
			var neighbor: Vector2i = water + direction
			if not _movement.navigation.is_cell_walkable(neighbor):
				continue
			var shore: int = world.get_index(neighbor.x, neighbor.y)
			if _shore[shore] != -1:
				continue
			_shore[shore] = shore
			_source[shore] = index
			frontier.append(shore)
	var cursor: int = 0
	while cursor < frontier.size():
		var index: int = frontier[cursor]
		cursor += 1
		if distance[index] >= NPC_SEARCH_DISTANCE:
			continue
		var cell: Vector2i = _cell(index)
		for direction in WaterMap.DIRECTIONS:
			var neighbor: Vector2i = cell + direction
			if not _movement.navigation.is_cell_walkable(neighbor):
				continue
			var neighbor_index: int = world.get_index(neighbor.x, neighbor.y)
			if _shore[neighbor_index] != -1:
				continue
			_shore[neighbor_index] = _shore[index]
			distance[neighbor_index] = distance[index] + 1
			frontier.append(neighbor_index)


@warning_ignore("integer_division")
func _cell(index: int) -> Vector2i:
	return NO_SHORE if index < 0 else Vector2i(index % world.width, index / world.width)
