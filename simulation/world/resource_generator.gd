
class_name ResourceGenerator
extends RefCounted


# Генерация природных ресурсов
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

	# Древесина
	var wood_factor: float = 0.0

	match biome_type:
		WorldData.Biome.TAIGA:
			wood_factor = 0.85

		WorldData.Biome.TEMPERATE_FOREST:
			wood_factor = 1.0

		WorldData.Biome.TROPICAL_FOREST:
			wood_factor = 1.4

		WorldData.Biome.SAVANNA:
			wood_factor = 0.25

		WorldData.Biome.GRASSLAND:
			wood_factor = 0.12

		WorldData.Biome.STEPPE:
			wood_factor = 0.05

	if terrain_type == WorldData.Terrain.MOUNTAINS:
		wood_factor *= 0.25

	elif terrain_type == WorldData.Terrain.HIGH_MOUNTAINS:
		wood_factor = 0.0

	elif terrain_type == WorldData.Terrain.COAST:
		wood_factor *= 0.15

	resources.set_initial_amount(
		x, y,
		ResourceData.ResourceType.WOOD,
		roundf(1500.0 * vegetation * wood_factor)
	)

	# Камень
	var stone_factor: float = 0.15

	match terrain_type:
		WorldData.Terrain.HILLS:
			stone_factor = 0.65

		WorldData.Terrain.MOUNTAINS:
			stone_factor = 1.0

		WorldData.Terrain.HIGH_MOUNTAINS:
			stone_factor = 1.4

	resources.set_initial_amount(
		x, y,
		ResourceData.ResourceType.STONE,
		roundf(3000.0 * geology * stone_factor)
	)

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

	# Дикорастущие съедобные растения
	var food_factor: float = 0.0

	match biome_type:
		WorldData.Biome.GRASSLAND:
			food_factor = 0.9

		WorldData.Biome.TEMPERATE_FOREST:
			food_factor = 1.0

		WorldData.Biome.TROPICAL_FOREST:
			food_factor = 1.3

		WorldData.Biome.SAVANNA:
			food_factor = 0.6

		WorldData.Biome.TAIGA:
			food_factor = 0.4

		WorldData.Biome.STEPPE:
			food_factor = 0.3

		WorldData.Biome.TUNDRA:
			food_factor = 0.1

		WorldData.Biome.DESERT:
			food_factor = 0.03

	if terrain_type == WorldData.Terrain.MOUNTAINS:
		food_factor *= 0.25

	elif terrain_type == WorldData.Terrain.HIGH_MOUNTAINS:
		food_factor = 0.0

	resources.set_initial_amount(
		x, y,
		ResourceData.ResourceType.WILD_FOOD,
		roundf(250.0 * vegetation * food_factor)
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
