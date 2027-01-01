
class_name SpawnLocationFinder
extends RefCounted

const SEARCH_RADIUS: int = 4
const CANDIDATE_COUNT: int = 256
const Construction = preload("res://simulation/world/construction_system.gd")

const INVALID_CELL: Vector2i = Vector2i(-1, -1)


# Проверка пригодности клетки
func is_walkable(
	world: WorldData,
	cell: Vector2i
) -> bool:

	if not world.is_inside(cell.x, cell.y) or ResourceGenerator.has_tree(world, cell):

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

	# Половину выборки сосредотачиваем у центра. На островах и в горах
	# остаётся выбор по всей карте, включая прежний запасной обход.
	var center := Vector2i(world.width >> 1, world.height >> 1)
	for i in range(CANDIDATE_COUNT):

		var cell := Vector2i(
			rng.randi_range(0, world.width - 1),
			rng.randi_range(0, world.height - 1)
		)
		if i == 0:
			cell = center
		elif i < (CANDIDATE_COUNT >> 1):
			cell = Vector2i(Vector2(center).lerp(Vector2(cell), 0.35).round())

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

	var connected := get_spawn_cells(world, cell, (SEARCH_RADIUS * 2 + 1) ** 2)
	var available_cells := connected.slice(0, group_size)

	if available_cells.size() < group_size:

		return -1.0

	var fish: float = 0.0
	var nearest_water: float = 999.0

	for dy in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):

		for dx in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):

			var x: int = cell.x + dx
			var y: int = cell.y + dy

			if not world.is_inside(x, y):

				continue

			fish += resources.get_amount(
				x,
				y,
				ResourceData.ResourceType.FISH
			)

			if world.get_water_type(Vector2i(x, y)) == WorldData.WaterType.FRESH:

				var distance: float = Vector2(
					dx,
					dy
				).length()

				nearest_water = minf(
					nearest_water,
					distance
				)

	# Проверяем ресурсы на связных клетках группы, чтобы не выбирать
	# бесплодный берег только из-за леса за проливом.
	var branches := 0.0
	var plants := 0.0
	var stone := 0.0
	var trees := 0
	for spot in connected:
		branches += resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.WOOD)
		plants += resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.WILD_FOOD)
		stone += resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.STONE)
		if ResourceGenerator.has_tree(world, spot):
			trees += 1
	var offset := (Vector2(cell) + Vector2(0.5, 0.5)) / Vector2(world.width, world.height)
	var score := 180.0 * (1.0 - offset.distance_to(Vector2(0.5, 0.5)))
	# Первые три соседа, герой и ещё одна связка веток на розжиг.
	var target := (mini(group_size, 4) + 1) * Construction.BUNDLES_REQUIRED
	if branches >= target and plants >= 1.0 and stone >= 1.0 and trees > 0:
		score += 100.0
	score += minf(branches, target) + minf(plants, group_size) + minf(stone, 2.0)
	var nearby_branches := 0.0
	var nearby_plants := 0.0
	var nearby_stone := 0.0
	for spot in available_cells:
		var sticks := resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.WOOD)
		nearby_branches += sticks
		nearby_plants += resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.WILD_FOOD)
		nearby_stone += resources.get_amount(spot.x, spot.y, ResourceData.ResourceType.STONE)
		if sticks >= 1.0:
			score += 2.0
	# Особенно ценны места, где группа может начать без похода за материалами.
	if nearby_branches >= target and nearby_plants >= 1.0 and nearby_stone >= 1.0:
		score += 50.0

	# Рыба
	score += minf(fish / 500.0, 15.0)

	# Плодородность
	score += resources.get_fertility(
		cell.x,
		cell.y
	) * 20.0

	# Солёная вода не обеспечивает питьё. При отсутствии озера
	# WaterMap.ensure_starting_water по-прежнему проверит доступность воды.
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
