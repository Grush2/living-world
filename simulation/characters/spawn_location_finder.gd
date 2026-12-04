
class_name SpawnLocationFinder
extends RefCounted

const SEARCH_RADIUS: int = 4
const CANDIDATE_COUNT: int = 256

const INVALID_CELL: Vector2i = Vector2i(-1, -1)


# Проверка пригодности клетки
func is_walkable(
	world: WorldData,
	cell: Vector2i
) -> bool:

	if not world.is_inside(cell.x, cell.y):

		return false

	var terrain_type: int = world.get_terrain(
		cell.x,
		cell.y
	)

	return (
		terrain_type == WorldData.Terrain.COAST
		or terrain_type == WorldData.Terrain.PLAINS
		or terrain_type == WorldData.Terrain.HILLS
	)


# Поиск подходящей территории
func find_spawn_location(
	world: WorldData,
	resources: ResourceData,
	group_size: int
) -> Vector2i:

	if world.width <= 0 or world.height <= 0:
		return INVALID_CELL

	if group_size <= 0:
		return INVALID_CELL

	var rng := RandomNumberGenerator.new()

	rng.seed = world.world_seed ^ 97531

	var best_cell: Vector2i = INVALID_CELL
	var best_score: float = -1.0

	# Проверяем случайные территории
	for i in range(CANDIDATE_COUNT):

		var cell := Vector2i(
			rng.randi_range(0, world.width - 1),
			rng.randi_range(0, world.height - 1)
		)

		var score: float = _evaluate_location(
			world,
			resources,
			cell,
			group_size
		)

		if score > best_score:

			best_score = score
			best_cell = cell

	if best_cell != INVALID_CELL:

		return best_cell

	# Запасной поиск, если случайные попытки неудачны
	for y in range(world.height):

		for x in range(world.width):

			var cell := Vector2i(x, y)

			var score: float = _evaluate_location(
				world,
				resources,
				cell,
				group_size
			)

			if score >= 0.0:

				return cell

	return INVALID_CELL


# Оценка пригодности территории
func _evaluate_location(
	world: WorldData,
	resources: ResourceData,
	cell: Vector2i,
	group_size: int
) -> float:

	if not is_walkable(world, cell):

		return -1.0

	var available_cells := get_spawn_cells(
		world,
		cell,
		group_size
	)

	if available_cells.size() < group_size:

		return -1.0

	var wood: float = 0.0
	var food: float = 0.0
	var fish: float = 0.0

	var nearest_water: float = 999.0

	for dy in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):

		for dx in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):

			var x: int = cell.x + dx
			var y: int = cell.y + dy

			if not world.is_inside(x, y):

				continue

			wood += resources.get_amount(
				x,
				y,
				ResourceData.ResourceType.WOOD
			)

			food += resources.get_amount(
				x,
				y,
				ResourceData.ResourceType.WILD_FOOD
			)

			fish += resources.get_amount(
				x,
				y,
				ResourceData.ResourceType.FISH
			)

			if world.is_water(x, y):

				var distance: float = Vector2(
					dx,
					dy
				).length()

				nearest_water = minf(
					nearest_water,
					distance
				)

	var score: float = 0.0

	# Древесина
	score += minf(wood / 1500.0, 30.0)

	# Съедобные растения
	score += minf(food / 200.0, 30.0)

	# Рыба
	score += minf(fish / 500.0, 15.0)

	# Плодородность
	score += resources.get_fertility(
		cell.x,
		cell.y
	) * 20.0

	# Близость воды
	if nearest_water < 999.0:

		score += 40.0 / (1.0 + nearest_water)

	# Предпочтение равнин
	if world.get_terrain(
		cell.x,
		cell.y
	) == WorldData.Terrain.PLAINS:

		score += 10.0

	return score


# Поиск связанных проходимых клеток для группы
func get_spawn_cells(
	world: WorldData,
	center: Vector2i,
	count: int
) -> Array[Vector2i]:

	var result: Array[Vector2i] = []

	if count <= 0:
		return result

	if not is_walkable(world, center):
		return result

	var frontier: Array[Vector2i] = [center]
	var visited: Dictionary = {}

	visited[center] = true

	var directions: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1)
	]

	var cursor: int = 0

	while cursor < frontier.size():

		var current: Vector2i = frontier[cursor]
		cursor += 1

		result.append(current)

		if result.size() >= count:

			break

		for direction in directions:

			var next_cell: Vector2i = current + direction

			if visited.has(next_cell):

				continue

			if absi(next_cell.x - center.x) > SEARCH_RADIUS:

				continue

			if absi(next_cell.y - center.y) > SEARCH_RADIUS:

				continue

			if not is_walkable(world, next_cell):

				continue

			visited[next_cell] = true

			frontier.append(next_cell)

	return result
