
class_name ResourceGenerator
extends RefCounted


# Единый выбор клетки для рендера и добычи сухостоя. Ветки на земле
# учитываются отдельно и не определяют наличие живого дерева.
static func has_tree(world: WorldData, cell: Vector2i) -> bool:
	return world.is_inside(cell.x, cell.y) and world.get_terrain(cell.x, cell.y) in [
		WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS
	] and world.get_biome(cell.x, cell.y) in [
		WorldData.Biome.TAIGA, WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TROPICAL_FOREST
	] and posmod(hash(Vector3i(cell.x, cell.y, world.world_seed)), 5) == 0


# На клетке нового мира один подбираемый объект. Размер запаса выражен
# в порциях и единицах инвентаря, плотность меняется по биому и шуму.
func _surface_stock(world: WorldData, resources: ResourceData, cell: Vector2i,
		biome: int, terrain: int, vegetation: float, geology: float) -> void:
	if terrain not in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS] or has_tree(world, cell):
		return
	var branches := 0.0
	var plants := 0.0
	match biome:
		WorldData.Biome.TAIGA:
			branches = 0.19
			plants = 0.07
		WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TROPICAL_FOREST:
			branches = 0.20
			plants = 0.13
		WorldData.Biome.SAVANNA, WorldData.Biome.GRASSLAND:
			branches = 0.09
			plants = 0.12
		WorldData.Biome.STEPPE, WorldData.Biome.DESERT:
			branches = 0.04
			plants = 0.03
	var patch := 0.5 + vegetation
	var stones := (0.17 if terrain == WorldData.Terrain.HILLS else 0.065) * (0.5 + geology)
	var roll := posmod(hash(Vector3i(cell.x, cell.y, world.world_seed ^ 69823)), 10000) * 0.0001
	var variant := posmod(hash(Vector3i(cell.x, cell.y, world.world_seed ^ 68311)), 4)
	if roll < branches * patch:
		resources.set_initial_amount(cell.x, cell.y, ResourceData.ResourceType.WOOD, 1 + variant % 3)
	elif roll < (branches + plants) * patch:
		resources.set_initial_amount(cell.x, cell.y, ResourceData.ResourceType.WILD_FOOD, 2 if variant == 0 else 1)
	elif roll < (branches + plants) * patch + stones:
		resources.set_initial_amount(cell.x, cell.y, ResourceData.ResourceType.STONE, 2 if variant == 0 else 1)


func generate(world: WorldData) -> ResourceData:

	var resources := ResourceData.new(
		world.width,
		world.height
	)

	# Независимые карты распределения ресурсов
	var vegetation_noise := _create_noise(
		world.world_seed ^ 31415, 0.06
	)

	var geology_noise := _create_noise(
		world.world_seed ^ 27182, 0.045
	)

	var fertility_noise := _create_noise(
		world.world_seed ^ 16180, 0.035
	)

	# Отдельные карты для месторождений
	var ore_noises: Array[FastNoiseLite] = []

	for i in range(5):
		ore_noises.append(
			_create_noise(
				world.world_seed ^ (54321 + i * 7919),
				0.07
			)
		)

	# Генерация каждой клетки
	for y in range(world.height):
		for x in range(world.width):

			var vegetation: float = _sample(
				vegetation_noise, x, y
			)

			var geology: float = _sample(
				geology_noise, x, y
			)

			var soil: float = _sample(
				fertility_noise, x, y
			)

			_generate_cell(
				world,
				resources,
				x,
				y,
				vegetation,
				geology,
				soil,
				ore_noises
			)

	return resources


# Генерация ресурсов отдельной клетки
func _generate_cell(
	world: WorldData,
	resources: ResourceData,
	x: int,
	y: int,
	vegetation: float,
	geology: float,
	soil: float,
	ore_noises: Array[FastNoiseLite]
) -> void:

	var terrain_type: int = world.get_terrain(x, y)
	var biome_type: int = world.get_biome(x, y)
	var moisture: float = world.get_moisture(x, y)
	var temperature: float = world.get_temperature(x, y)

	# Водные ресурсы
	if world.is_water(x, y):

		var fish: float = 800.0 * vegetation

		if terrain_type == WorldData.Terrain.SHALLOW_WATER:
			fish *= 1.4

		resources.set_initial_amount(
			x, y,
			ResourceData.ResourceType.FISH,
			roundf(fish)
		)

		return

	_surface_stock(world, resources, Vector2i(x, y), biome_type, terrain_type, vegetation, geology)

	# Глина
	if (
		terrain_type == WorldData.Terrain.PLAINS
		or terrain_type == WorldData.Terrain.COAST
	):

		if moisture > 0.45:
			resources.set_initial_amount(
				x, y,
				ResourceData.ResourceType.CLAY,
				roundf(900.0 * moisture * geology)
			)

	# Песок
	if (
		terrain_type == WorldData.Terrain.COAST
		or biome_type == WorldData.Biome.DESERT
	):

		resources.set_initial_amount(
			x, y,
			ResourceData.ResourceType.SAND,
			roundf(2000.0 * geology)
		)

	# Плодородие почвы
	var fertility: float = (
		soil * 0.4
		+ moisture * 0.35
		+ temperature * 0.25
	)

	match terrain_type:
		WorldData.Terrain.HILLS:
			fertility *= 0.7

		WorldData.Terrain.MOUNTAINS:
			fertility *= 0.2

		WorldData.Terrain.HIGH_MOUNTAINS:
			fertility = 0.0

		WorldData.Terrain.COAST:
			fertility *= 0.3

	if biome_type == WorldData.Biome.DESERT:
		fertility *= 0.15

	elif biome_type == WorldData.Biome.TUNDRA:
		fertility *= 0.2

	resources.set_fertility(x, y, fertility)

	# Подземные месторождения
	_generate_ores(
		resources,
		x,
		y,
		terrain_type,
		ore_noises
	)


# Генерация месторождений
func _generate_ores(
	resources: ResourceData,
	x: int,
	y: int,
	terrain_type: int,
	ore_noises: Array[FastNoiseLite]
) -> void:

	var mountain_factor: float = 0.35

	match terrain_type:
		WorldData.Terrain.HILLS:
			mountain_factor = 0.8

		WorldData.Terrain.MOUNTAINS:
			mountain_factor = 1.2

		WorldData.Terrain.HIGH_MOUNTAINS:
			mountain_factor = 1.4

	var resource_types: Array[int] = [
		ResourceData.ResourceType.IRON_ORE,
		ResourceData.ResourceType.COPPER_ORE,
		ResourceData.ResourceType.TIN_ORE,
		ResourceData.ResourceType.GOLD_ORE,
		ResourceData.ResourceType.COAL
	]

	var thresholds: Array[float] = [
		0.56, 0.58, 0.62, 0.68, 0.55
	]

	var maximums: Array[float] = [
		1800.0, 1200.0, 800.0, 250.0, 2500.0
	]

	for i in range(resource_types.size()):

		var value: float = _sample(
			ore_noises[i], x, y
		)

		if value <= thresholds[i]:
			continue

		var concentration: float = (
			(value - thresholds[i])
			/ (1.0 - thresholds[i])
		)

		var amount: float = (
			maximums[i]
			* concentration
			* mountain_factor
		)

		resources.set_initial_amount(
			x, y,
			resource_types[i],
			roundf(amount)
		)


# Создание генератора шума
func _create_noise(
	noise_seed: int,
	frequency: float
) -> FastNoiseLite:

	var noise := FastNoiseLite.new()

	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3

	return noise


# Получение значения от 0 до 1
func _sample(
	noise: FastNoiseLite,
	x: int,
	y: int
) -> float:

	return clampf(
		(noise.get_noise_2d(x, y) + 1.0) / 2.0,
		0.0,
		1.0
	)
