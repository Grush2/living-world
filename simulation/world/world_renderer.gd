
class_name WorldRenderer
extends Node2D

const TILE_SIZE: int = 32

const FireView := preload("res://presentation/world/fire_view.gd")
var fire_depth_layer: CanvasItem
var _campfires: Dictionary[Vector2i, FireView] = {}
var world: WorldData
var _map_texture: ImageTexture
var grass_texture: Texture2D
var grass_enabled: bool = true
var full_terrain_enabled: bool = true
@export var transitions_enabled: bool = true
@export_range(3.2, 8.0) var transition_width: float = 5.2
@export_range(6.4, 12.8) var corner_rounding: float = 11.2
@export_range(4.0, 64.0) var noise_scale: float = 22.0
@export_range(0.0, 3.0) var boundary_amplitude: float = 2.4
@export_range(0.5, 4.0) var blend_sharpness: float = 1.4
@export_group("Water animation")
@export var water_animation_enabled: bool = true:
	set(value):
		water_animation_enabled = value
		_apply_water_animation_setting(material as ShaderMaterial)
@export_range(0.0, 0.6) var wave_speed: float = 0.16
@export_range(0.0, 2.0) var wave_amplitude: float = 0.75
@export_range(16.0, 160.0) var wave_scale: float = 61.0
@export_range(0.0, 0.06) var glint_strength: float = 0.018
@export_range(0.0, 1.0) var shallow_intensity: float = 0.55
@export_range(0.0, 1.0) var deep_intensity: float = 0.85
@export_range(0.0, 1.0) var shore_fade: float = 0.8
const TERRAIN_SHADER = preload("res://simulation/world/terrain_surface.gdshader")

enum Surface { COLOR, GRASS, FOREST_FLOOR, DRY_GROUND, SAND, ROCK, SNOW, WATER_SHALLOW, WATER_DEEP }

const SURFACE_TEXTURES: Dictionary[StringName, String] = {
	&"forest_floor": "forest_floor_01", &"dry_ground": "dry_ground_01", &"sand": "sand_01",
	&"rock": "rock_ground_01", &"snow": "snow_01",
	&"water_shallow": "water_shallow_01", &"water_deep": "water_deep_01",
}

const TERRAIN_SURFACES: Dictionary[int, int] = {
	WorldData.Terrain.DEEP_WATER: Surface.WATER_DEEP,
	WorldData.Terrain.SHALLOW_WATER: Surface.WATER_SHALLOW,
	WorldData.Terrain.COAST: Surface.SAND,
	WorldData.Terrain.MOUNTAINS: Surface.ROCK,
	WorldData.Terrain.HIGH_MOUNTAINS: Surface.SNOW,
}

const LAND_SURFACES: Dictionary[int, int] = {
	WorldData.Biome.TUNDRA: Surface.SNOW,
	WorldData.Biome.TAIGA: Surface.FOREST_FLOOR,
	WorldData.Biome.GRASSLAND: Surface.GRASS,
	WorldData.Biome.TEMPERATE_FOREST: Surface.FOREST_FLOOR,
	WorldData.Biome.STEPPE: Surface.DRY_GROUND,
	WorldData.Biome.DESERT: Surface.SAND,
	WorldData.Biome.SAVANNA: Surface.DRY_GROUND,
	WorldData.Biome.TROPICAL_FOREST: Surface.FOREST_FLOOR,
}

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
func update_fires(fires: Dictionary[Vector2i, int]) -> void:
	if fires.is_empty() and _campfires.is_empty():
		return
	if is_instance_valid(fire_depth_layer):
		fire_depth_layer.queue_redraw()
	for cell: Vector2i in _campfires.keys():
		if not fires.has(cell):
			_campfires[cell].hide()
			_campfires[cell].queue_free()
			_campfires.erase(cell)
	for cell: Vector2i in fires:
		if not _campfires.has(cell):
			var view := FireView.new()
			view.position = (Vector2(cell) + Vector2(0.5, 0.5)) * TILE_SIZE
			_campfires[cell] = view
			add_child(view)
		_campfires[cell].sorted = is_instance_valid(fire_depth_layer)
		_campfires[cell].set_ambient(modulate)
		_campfires[cell].update_fuel(fires[cell])


func set_world(new_world: WorldData) -> void:
	world = new_world
	if grass_enabled and grass_texture == null:
		grass_texture = load("res://assets/terrain/grass_01_512.png")

	_generate_texture()
	if grass_enabled and grass_texture != null:
		var surface := ShaderMaterial.new()
		surface.shader = TERRAIN_SHADER
		surface.set_shader_parameter("grass", grass_texture)
		if full_terrain_enabled:
			for parameter: StringName in SURFACE_TEXTURES:
				var path: String = "res://assets/terrain/%s_512.png" % SURFACE_TEXTURES[parameter]
				surface.set_shader_parameter(parameter, load(path))
		surface.set_shader_parameter("map_pixels", Vector2(world.width, world.height) * TILE_SIZE)
		surface.set_shader_parameter("transitions_enabled", full_terrain_enabled and transitions_enabled)
		surface.set_shader_parameter("transition_width", transition_width)
		surface.set_shader_parameter("corner_rounding", corner_rounding)
		surface.set_shader_parameter("noise_scale", noise_scale)
		surface.set_shader_parameter("boundary_amplitude", boundary_amplitude)
		surface.set_shader_parameter("blend_sharpness", blend_sharpness)
		_apply_water_animation_setting(surface)
		surface.set_shader_parameter("wave_speed", wave_speed)
		surface.set_shader_parameter("wave_amplitude", wave_amplitude)
		surface.set_shader_parameter("wave_scale", wave_scale)
		surface.set_shader_parameter("glint_strength", glint_strength)
		surface.set_shader_parameter("shallow_intensity", shallow_intensity)
		surface.set_shader_parameter("deep_intensity", deep_intensity)
		surface.set_shader_parameter("shore_fade", shore_fade)
		surface.set_shader_parameter("water_time_override", -1.0)
		material = surface
	else:
		material = null
	queue_redraw()


func _apply_water_animation_setting(surface: ShaderMaterial) -> void:
	if surface != null:
		surface.set_shader_parameter(&"water_animation_enabled", water_animation_enabled and full_terrain_enabled)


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
				var surface_id: int = _surface_for_cell(terrain_type, biome_type)
				if not full_terrain_enabled and surface_id != Surface.GRASS:
					surface_id = Surface.COLOR
				color.a = surface_id / 255.0
			image.set_pixel(x, y, color)

	_map_texture = ImageTexture.create_from_image(image)


static func _surface_for_cell(terrain: int, biome: int) -> int:
	if TERRAIN_SURFACES.has(terrain):
		return TERRAIN_SURFACES[terrain]
	if terrain in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS]:
		return LAND_SURFACES.get(biome, Surface.GRASS)
	return Surface.COLOR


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
