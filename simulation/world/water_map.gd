class_name WaterMap
extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const START_DISTANCE: int = 8
const INVALID_CELL := Vector2i(-1, -1)


static func classify(world: WorldData) -> void:
	world.water_types.fill(WorldData.WaterType.NONE)
	# На маленьких тестовых картах порог пропорционален площади.
	var minimum := clampi(ceili(world.width * world.height * .005), 2, 256)
	var coast: Array[Vector2i] = []
	for y in world.height:
		for x in world.width:
			if not world.is_water(x, y):
				continue
			world.water_types[world.get_index(x, y)] = WorldData.WaterType.FRESH
			if x == 0 or y == 0 or x == world.width - 1 or y == world.height - 1:
				coast.append(Vector2i(x, y))
	var small := PackedInt32Array()
	for start in coast:
		if world.get_water_type(start) != WorldData.WaterType.FRESH:
			continue
		var basin: Array[Vector2i] = [start]
		world.water_types[world.get_index(start.x, start.y)] = WorldData.WaterType.SALT
		var cursor := 0
		while cursor < basin.size():
			var cell := basin[cursor]
			cursor += 1
			for direction in DIRECTIONS:
				var next := cell + direction
				if world.get_water_type(next) == WorldData.WaterType.FRESH:
					world.water_types[world.get_index(next.x, next.y)] = WorldData.WaterType.SALT
					basin.append(next)
		if basin.size() < minimum:
			for cell in basin:
				small.append(world.get_index(cell.x, cell.y))
	for index in small:
		world.water_types[index] = WorldData.WaterType.FRESH


# У группы уже есть связный набор стартовых клеток. Не занимаем ни одну из них.
static func ensure_starting_water(world: WorldData, resources: ResourceData, group: Array[CharacterData]) -> bool:
	if group.is_empty():
		return false
	var occupied: Dictionary[Vector2i, int] = {}
	var frontier: Array[Vector2i] = []
	for character in group:
		var cell: Vector2i = character.get_cell(MovementSystem.TILE_SIZE)
		occupied[cell] = 0
		frontier.append(cell)
	var distance: Dictionary[Vector2i, int] = occupied.duplicate()
	var pond: Vector2i = INVALID_CELL
	var finder := SpawnLocationFinder.new()
	var cursor: int = 0
	while cursor < frontier.size():
		var current: Vector2i = frontier[cursor]
		cursor += 1
		for direction in DIRECTIONS:
			var neighbor: Vector2i = current + direction
			if world.get_water_type(neighbor) == WorldData.WaterType.FRESH:
				return true
			if distance[current] >= START_DISTANCE or distance.has(neighbor) or not finder.is_walkable(world, neighbor):
				continue
			distance[neighbor] = distance[current] + 1
			frontier.append(neighbor)
			if pond == INVALID_CELL and _isolated_land(world, neighbor):
				pond = neighbor
	if pond == INVALID_CELL:
		return false
	var index: int = world.get_index(pond.x, pond.y)
	world.terrain[index] = WorldData.Terrain.SHALLOW_WATER
	world.biome[index] = WorldData.Biome.WATER
	world.water_types[index] = WorldData.WaterType.FRESH
	world.elevation[index] = 0.39
	for resource in range(ResourceData.RESOURCE_COUNT):
		resources.set_initial_amount(pond.x, pond.y, resource, 0.0)
	resources.set_fertility(pond.x, pond.y, 0.0)
	return true


static func _isolated_land(world: WorldData, cell: Vector2i) -> bool:
	if cell.x == 0 or cell.y == 0 or cell.x >= world.width - 1 or cell.y >= world.height - 1:
		return false
	for direction in DIRECTIONS:
		var neighbor: Vector2i = cell + direction
		if world.is_water(neighbor.x, neighbor.y):
			return false
	return true
