extends SceneTree

const CAPTURE_SIZE := Vector2i(700, 500)
const OFFSET := Vector2i(16, 16)
const MAP_ROWS: Array[String] = [
	"GGFFXXSSRS",
	"GGFFXDSSSR",
	"GGGXDFGWWS",
	"GGGGRGGWWD",
	"SSGNGGWDDG",
	"SSGGGGWWWW",
	"GGGGGGGGGG",
]

var _failures: int
var _checks: int
var _viewport: SubViewport
var _renderer: WorldRenderer
var _directory: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		_directory = args[0]
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_renderer = WorldRenderer.new()
	_renderer.water_animation_enabled = false
	_viewport.add_child(_renderer)

	var fixture: WorldData = _fixture()
	var terrain: PackedByteArray = fixture.terrain.duplicate()
	var biomes: PackedByteArray = fixture.biome.duplicate()
	var water: PackedByteArray = fixture.water_types.duplicate()
	var before: Image = await _capture(fixture, false, 2.0, OFFSET)
	var after: Image = await _capture(fixture, true, 2.0, OFFSET)
	_check(before != null and after != null and before.get_data() != after.get_data(), "Шейдер изменил границы на тестовой карте")
	var boundaries: Dictionary[String, Vector2i] = {
		"две поверхности": Vector2i(128, 32),
		"три поверхности": Vector2i(192, 128),
		"четыре поверхности": Vector2i(256, 192),
		"диагональные берега": Vector2i(320, 128),
		"одиночная клетка": Vector2i(192, 288),
		"узкий берег": Vector2i(448, 288),
		"граница глубин": Vector2i(544, 256),
	}
	for label: String in boundaries:
		var area := Rect2i(OFFSET + boundaries[label] - Vector2i(8, 8), Vector2i(16, 16))
		_check(before.get_region(area).get_data() != after.get_region(area).get_data(), "Видимый переход: " + label)
	var neighbors_only: WorldData = _fixture()
	for y in range(neighbors_only.height):
		for x in range(neighbors_only.width):
			if x not in [3, 4] or y not in [2, 3]:
				neighbors_only.terrain[neighbors_only.get_index(x, y)] = WorldData.Terrain.HIGH_MOUNTAINS
	var changed_distant: Image = await _capture(neighbors_only, true, 2.0, OFFSET)
	var joint := Rect2i(OFFSET + boundaries["четыре поверхности"] - Vector2i(8, 8), Vector2i(16, 16))
	_check(after.get_region(joint).get_data() == changed_distant.get_region(joint).get_data(),
		"Четырёхсторонний стык не выбирает посторонние поверхности")
	var stable_centers: bool = true
	for y in range(fixture.height):
		for x in range(fixture.width):
			var center: Vector2i = OFFSET + Vector2i(x * 64 + 32, y * 64 + 32)
			stable_centers = stable_centers and before.get_pixelv(center) == after.get_pixelv(center)
	_check(stable_centers, "Центры всех клеток сохраняют исходную поверхность")
	var snow_corner: Vector2i = OFFSET + Vector2i(195, 259)
	_check(before.get_pixelv(snow_corner).r > after.get_pixelv(snow_corner).r + 0.25,
		"Угол одиночной снежной клетки меняет преобладающую поверхность")
	var shift := Vector2i(9, 8)
	var moved: Image = await _capture(fixture, true, 2.0, OFFSET + shift)
	var pixels := Rect2i(OFFSET, Vector2i(fixture.width, fixture.height) * 64)
	_check(after.get_region(pixels).get_data() == moved.get_region(Rect2i(pixels.position + shift, pixels.size)).get_data(),
		"Смещение камеры не меняет мировые пиксели переходов")
	_check(after.get_pixel(13, 30).a == 0.0 and after.get_pixel(657, 80).a == 0.0,
		"На обеих внешних границах нет выборки за пределами карты")
	var repeated: Image = await _capture(fixture, true, 2.0, OFFSET)
	_check(after.get_data() == repeated.get_data(), "Повторная сборка рендера воспроизводит переходы")
	_check(fixture.terrain == terrain and fixture.biome == biomes and fixture.water_types == water,
		"Рендерер не меняет рельеф, биомы и категории воды")
	_write_pair("junctions-x2", before, after)

	var world: WorldData = WorldGenerator.new().generate(128, 128, 981518787)
	var overview: float = float(CAPTURE_SIZE.y) / (world.height * WorldRenderer.TILE_SIZE)
	for zoom: float in [2.0, 0.6, overview]:
		var anchor: Vector2 = Vector2(63.0, 63.0) * WorldRenderer.TILE_SIZE
		var position: Vector2 = Vector2(CAPTURE_SIZE) * 0.5 - anchor * zoom
		before = await _capture(world, false, zoom, position)
		after = await _capture(world, true, zoom, position)
		_check(before.get_data() != after.get_data(), "Переходы отрисованы на масштабе %.3f" % zoom)
		var name: String = "world-x2" if zoom == 2.0 else ("world-medium" if zoom == 0.6 else "world-overview")
		_write_pair(name, before, after)

	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var codec := SimulationSnapshot.new()
	var snapshot: Dictionary = codec.capture(game)
	for version: int in [1, 2, 3]:
		var legacy: Dictionary = snapshot.duplicate(true)
		legacy["schema_version"] = version
		if version == 1:
			legacy["game_version"] = SimulationSnapshot.LEGACY_GAME_VERSION
		if version < 3:
			legacy["world"].erase("water_types")
		legacy["resources"].erase("regrowth")
		var loaded: SavedSimulation = codec.restore(legacy)
		_check(loaded != null, "Старый снимок схемы %d загружается" % version)
		if loaded != null:
			before = await _capture(game.world, true, 1.0, OFFSET)
			after = await _capture(loaded.world, true, 1.0, OFFSET)
			_check(before.get_data() == after.get_data(), "Текстуры и переходы после загрузки схемы %d совпадают" % version)
	print("Terrain transition GUI: ", _checks - _failures, "/", _checks, ", failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _fixture() -> WorldData:
	var world := WorldData.new(MAP_ROWS[0].length(), MAP_ROWS.size(), 981518787)
	var terrains: Dictionary[String, int] = {
		"R": WorldData.Terrain.MOUNTAINS, "N": WorldData.Terrain.HIGH_MOUNTAINS,
		"W": WorldData.Terrain.SHALLOW_WATER, "D": WorldData.Terrain.DEEP_WATER,
		"S": WorldData.Terrain.COAST,
	}
	var land: Dictionary[String, int] = {
		"F": WorldData.Biome.TAIGA, "N": WorldData.Biome.TUNDRA,
		"S": WorldData.Biome.DESERT, "X": WorldData.Biome.STEPPE,
	}
	for y in range(world.height):
		for x in range(world.width):
			var code: String = MAP_ROWS[y][x]
			var i: int = world.get_index(x, y)
			world.terrain[i] = terrains.get(code, WorldData.Terrain.PLAINS)
			world.biome[i] = WorldData.Biome.WATER if world.is_water(x, y) else land.get(code, WorldData.Biome.GRASSLAND)
			world.elevation[i] = 0.5
	WaterMap.classify(world)
	return world


func _capture(world: WorldData, transitions: bool, zoom: float, position: Vector2) -> Image:
	_renderer.transitions_enabled = transitions
	_renderer.set_world(world)
	_renderer.scale = Vector2.ONE * zoom
	_renderer.position = position
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _write_pair(label: String, before: Image, after: Image) -> void:
	if _directory.is_empty():
		return
	var pair := Image.create_empty(CAPTURE_SIZE.x * 2, CAPTURE_SIZE.y, false, Image.FORMAT_RGBA8)
	var rect := Rect2i(Vector2i.ZERO, CAPTURE_SIZE)
	pair.blit_rect(before, rect, Vector2i.ZERO)
	pair.blit_rect(after, rect, Vector2i(CAPTURE_SIZE.x, 0))
	_check(pair.save_png(_directory.path_join(label + ".png")) == OK, "Сохранено сравнение " + label)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
