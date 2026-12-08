
class_name WorldRenderer
extends Node2D

const TILE_SIZE: int = 32

var world: WorldData
var _map_texture: ImageTexture
var grass_texture: Texture2D
var grass_enabled: bool = true
const TERRAIN_SHADER = preload("res://simulation/world/terrain_surface.gdshader")

# Цвета типов местности
const TERRAIN_COLORS: Dictionary = {
	WorldData.Terrain.DEEP_WATER: Color("#244b78"),
	WorldData.Terrain.SHALLOW_WATER: Color("#4387b5"),
	WorldData.Terrain.COAST: Color("#d9c58d"),
	WorldData.Terrain.PLAINS: Color("#8dab58"),
	WorldData.Terrain.HILLS: Color("#648449"),
	WorldData.Terrain.MOUNTAINS: Color("#85817b"),
	WorldData.Terrain.HIGH_MOUNTAINS: Color("#e6e9ed")
}

# Цвета биомов
const BIOME_COLORS: Dictionary = {
	WorldData.Biome.WATER: Color("#497caa"),
	WorldData.Biome.TUNDRA: Color("#aab8ad"),
	WorldData.Biome.TAIGA: Color("#315e50"),
	WorldData.Biome.GRASSLAND: Color("#9cb66a"),
	WorldData.Biome.TEMPERATE_FOREST: Color("#397348"),
	WorldData.Biome.STEPPE: Color("#b4b36b"),
	WorldData.Biome.DESERT: Color("#dfc180"),
	WorldData.Biome.SAVANNA: Color("#a3a34c"),
	WorldData.Biome.TROPICAL_FOREST: Color("#20613a")
}


# Подключение данных мира
func set_world(new_world: WorldData) -> void:
	world = new_world
	if grass_enabled and grass_texture == null:
		grass_texture = load("res://assets/terrain/grass_01_512.png")

	_generate_texture()
	if grass_enabled and grass_texture != null:
		var surface := ShaderMaterial.new()
		surface.shader = TERRAIN_SHADER
		surface.set_shader_parameter("grass", grass_texture)
		surface.set_shader_parameter("map_pixels", Vector2(world.width, world.height) * TILE_SIZE)
		material = surface
	else:
		material = null
	queue_redraw()


# Создание текстуры карты
func _generate_texture() -> void:

	var image := Image.create(
		world.width,
		world.height,
		false,
		Image.FORMAT_RGBA8 if grass_enabled and grass_texture != null else Image.FORMAT_RGB8
	)

	for y in range(world.height):
		for x in range(world.width):

			var terrain_type: int = world.get_terrain(x, y)
			var biome_type: int = world.get_biome(x, y)
			var elevation: float = world.get_elevation(x, y)

			var color: Color = _get_cell_color(
				terrain_type,
				biome_type,
				elevation
			)

			if grass_enabled and grass_texture != null:
				color.a = float(biome_type == WorldData.Biome.GRASSLAND and terrain_type in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS])
			image.set_pixel(x, y, color)

	_map_texture = ImageTexture.create_from_image(image)


# Определение цвета клетки
func _get_cell_color(
	terrain_type: int,
	biome_type: int,
	elevation: float
) -> Color:

	var color: Color = TERRAIN_COLORS.get(
		terrain_type,
		Color.MAGENTA
	)

	# Равнины окрашиваются по биому
	if terrain_type == WorldData.Terrain.PLAINS:
		color = BIOME_COLORS.get(
			biome_type,
			Color.MAGENTA
		)

	# Холмы учитывают биом и высоту
	elif terrain_type == WorldData.Terrain.HILLS:
		var biome_color: Color = BIOME_COLORS.get(
			biome_type,
			Color.MAGENTA
		)

		color = biome_color.darkened(0.15)

	# Небольшое изменение яркости по высоте
	var brightness: float = lerpf(
		0.85,
		1.15,
		elevation
	)

	color = Color(
		clampf(color.r * brightness, 0.0, 1.0),
		clampf(color.g * brightness, 0.0, 1.0),
		clampf(color.b * brightness, 0.0, 1.0)
	)

	return color


# Отображение карты
func _draw() -> void:

	if world == null or _map_texture == null:
		return

	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var map_size := Vector2(
		world.width * TILE_SIZE,
		world.height * TILE_SIZE
	)

	draw_texture_rect(
		_map_texture,
		Rect2(Vector2.ZERO, map_size),
		false
	)
