
class_name WorldGenerator
extends RefCounted


# Генерация нового мира
func generate(
	width: int,
	height: int,
	world_seed: int
) -> WorldData:

	var world := WorldData.new(
		width,
		height,
		world_seed
	)

	# Независимые генераторы природного шума
	var elevation_noise := _create_noise(
		world_seed, 0.025, 4
	)

	var temperature_noise := _create_noise(
		world_seed ^ 13579, 0.015, 3
	)

	var moisture_noise := _create_noise(
		world_seed ^ 24680, 0.020, 4
	)

	# Генерация клеток мира
	for y in range(height):
		for x in range(width):

			var index: int = world.get_index(x, y)

			# Высота
			var elevation: float = _normalize(
				elevation_noise.get_noise_2d(x, y)
			)

			# Температура с учётом широты
			var latitude: float = (
				float(y) / float(maxi(height - 1, 1))
			)

			var latitude_heat: float = (
				1.0 - absf(latitude * 2.0 - 1.0)
			)

			var temperature: float = (
				latitude_heat * 0.7
				+ _normalize(
					temperature_noise.get_noise_2d(x, y)
				) * 0.3
			)

			# Снижение температуры на высоте
			temperature -= maxf(
				elevation - 0.5, 0.0
			) * 0.8

			temperature = clampf(
				temperature, 0.0, 1.0
			)

			# Влажность
			var moisture: float = _normalize(
				moisture_noise.get_noise_2d(x, y)
			)

			# Определение местности
			var terrain_type: int = _get_terrain(
				elevation
			)

			# Определение биома
			var biome_type: int = _get_biome(
				terrain_type,
				temperature,
				moisture
			)

			# Сохранение данных
			world.elevation[index] = elevation
			world.temperature[index] = temperature
			world.moisture[index] = moisture
			world.terrain[index] = terrain_type
			world.biome[index] = biome_type

	WaterMap.classify(world)
	return world


# Создание генератора шума
func _create_noise(
	noise_seed: int,
	frequency: float,
	octaves: int
) -> FastNoiseLite:

	var noise := FastNoiseLite.new()

	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency

	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	noise.fractal_lacunarity = 2.0

	return noise


# Преобразование значений в диапазон 0...1
func _normalize(value: float) -> float:
	return clampf(
		(value + 1.0) / 2.0,
		0.0,
		1.0
	)


# Определение типа местности
func _get_terrain(elevation: float) -> int:

	if elevation < 0.30:
		return WorldData.Terrain.DEEP_WATER

	elif elevation < 0.40:
		return WorldData.Terrain.SHALLOW_WATER

	elif elevation < 0.43:
		return WorldData.Terrain.COAST

	elif elevation < 0.60:
		return WorldData.Terrain.PLAINS

	elif elevation < 0.70:
		return WorldData.Terrain.HILLS

	elif elevation < 0.82:
		return WorldData.Terrain.MOUNTAINS

	return WorldData.Terrain.HIGH_MOUNTAINS


# Определение биома
func _get_biome(
	terrain_type: int,
	temperature: float,
	moisture: float
) -> int:

	if (
		terrain_type == WorldData.Terrain.DEEP_WATER
		or terrain_type == WorldData.Terrain.SHALLOW_WATER
	):
		return WorldData.Biome.WATER

	if temperature < 0.22:
		return WorldData.Biome.TUNDRA

	if temperature < 0.40:
		if moisture > 0.42:
			return WorldData.Biome.TAIGA

		return WorldData.Biome.TUNDRA

	if moisture < 0.25:
		return WorldData.Biome.DESERT

	if moisture < 0.40:
		if temperature > 0.65:
			return WorldData.Biome.SAVANNA

		return WorldData.Biome.STEPPE

	if temperature > 0.70:
		if moisture > 0.60:
			return WorldData.Biome.TROPICAL_FOREST

		return WorldData.Biome.SAVANNA

	if moisture > 0.55:
		return WorldData.Biome.TEMPERATE_FOREST

	return WorldData.Biome.GRASSLAND
