class_name TerrainSurfaceTest
extends RefCounted

var passed: int
var failed: int


func run() -> bool:
	var land: Dictionary[int, int] = {
		WorldData.Biome.WATER: WorldRenderer.Surface.GRASS,
		WorldData.Biome.TUNDRA: WorldRenderer.Surface.SNOW,
		WorldData.Biome.TAIGA: WorldRenderer.Surface.FOREST_FLOOR,
		WorldData.Biome.GRASSLAND: WorldRenderer.Surface.GRASS,
		WorldData.Biome.TEMPERATE_FOREST: WorldRenderer.Surface.FOREST_FLOOR,
		WorldData.Biome.STEPPE: WorldRenderer.Surface.DRY_GROUND,
		WorldData.Biome.DESERT: WorldRenderer.Surface.SAND,
		WorldData.Biome.SAVANNA: WorldRenderer.Surface.DRY_GROUND,
		WorldData.Biome.TROPICAL_FOREST: WorldRenderer.Surface.FOREST_FLOOR,
	}
	var overrides: Dictionary[int, int] = {
		WorldData.Terrain.DEEP_WATER: WorldRenderer.Surface.WATER_DEEP,
		WorldData.Terrain.SHALLOW_WATER: WorldRenderer.Surface.WATER_SHALLOW,
		WorldData.Terrain.COAST: WorldRenderer.Surface.SAND,
		WorldData.Terrain.MOUNTAINS: WorldRenderer.Surface.ROCK,
		WorldData.Terrain.HIGH_MOUNTAINS: WorldRenderer.Surface.SNOW,
	}
	for terrain: int in WorldData.Terrain.values():
		for biome: int in WorldData.Biome.values():
			_check(WorldRenderer._surface_for_cell(terrain, biome) == overrides.get(terrain, land[biome]),
				"Поверхность %s / %s" % [WorldData.Terrain.find_key(terrain), WorldData.Biome.find_key(biome)])
	_check_generated_biomes()
	_check_old_slots()
	_check_lighting_and_trees()
	return failed == 0


func _check_lighting_and_trees() -> void:
	const Nature = preload("res://presentation/world/nature_sprites.gd")
	_check(Nature.daylight(0) == Nature.daylight(24) and Nature.daylight(12) == Color.WHITE
		and Nature.daylight(0).v < Nature.daylight(12).v, "Ночь темнее дня, переход через полночь без скачка")
	_check(Nature.daylight(5).g < Nature.daylight(6).g and Nature.daylight(6).g < Nature.daylight(7).g
		and Nature.daylight(18).g > Nature.daylight(19).g and Nature.daylight(19).g > Nature.daylight(20).g,
		"Рассвет и закат проходят постепенно")
	var sprites := Nature.new()
	var tree := Vector2(516, 520)
	var bounds := sprites.sprite_rect(tree)
	sprites.mark_actor(Vector2(505, 510), 32)
	_check(sprites.canopy_opacity(tree, bounds) < 0.5, "Персонаж за деревом виден даже на стыке блоков")
	sprites.reveal_actors = false
	_check(sprites.canopy_opacity(tree, bounds) == 1.0, "Настройка отключает просвет деревьев")
	sprites.reveal_actors = true
	sprites.clear_actor_positions()
	sprites.mark_actor(Vector2(516, 521), 32)
	_check(sprites.canopy_opacity(tree, bounds) == 1.0, "Персонаж перед деревом не меняет его яркость")


func _check_generated_biomes() -> void:
	for side: int in [128, 256]:
		for seed_value: int in [0, 42, 12345, 981518787, 2147483647]:
			var world: WorldData = WorldGenerator.new().generate(side, side, seed_value)
			var consistent: bool = true
			for index in range(world.terrain.size()):
				var depth: int = world.terrain[index]
				var water: bool = depth == WorldData.Terrain.SHALLOW_WATER or depth == WorldData.Terrain.DEEP_WATER
				if water != (world.biome[index] == WorldData.Biome.WATER):
					consistent = false
					break
			_check(consistent, "Вода и водный биом совпадают на карте %d², seed %d" % [side, seed_value])


func _check_old_slots() -> void:
	var codec := SimulationSnapshot.new()
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var water := Vector2i(12, 12)
	var index: int = game.world.get_index(water.x, water.y)
	game.world.terrain[index] = WorldData.Terrain.SHALLOW_WATER
	game.world.biome[index] = WorldData.Biome.WATER
	WaterMap.classify(game.world)
	var snapshot: Dictionary = codec.capture(game)
	var directory: String = OS.get_environment("TEMP")
	if directory.is_empty():
		directory = "user://"
	for version: int in [1, 2, 3]:
		var legacy: Dictionary = snapshot.duplicate(true)
		legacy["schema_version"] = version
		if version == 1:
			legacy["game_version"] = SimulationSnapshot.LEGACY_GAME_VERSION
		if version < 3:
			legacy["world"].erase("water_types")
		legacy["resources"].erase("regrowth")
		var path: String = directory.path_join("gfx-legacy-%d-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec(), version])
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_check(false, "Временный файл схемы %d должен открываться для записи" % version)
			continue
		file.store_string(JSON.stringify(legacy, "", true, true))
		file.close()
		var slot := SaveSlot.new(path)
		var restored: SavedSimulation = slot.load_game()
		DirAccess.remove_absolute(path)
		_check(restored != null and restored.world.terrain == game.world.terrain
			and restored.world.biome == game.world.biome and restored.world.get_water_type(water) == WorldData.WaterType.FRESH
			and restored.resources.amounts == game.resources.amounts
			and WorldRenderer._surface_for_cell(restored.world.get_terrain(water.x, water.y), restored.world.get_biome(water.x, water.y))
				== WorldRenderer.Surface.WATER_SHALLOW,
			"Схема %d сохраняет рельеф, биомы и запасы и выбирает поверхность мелководья: %s" % [version, slot.error])


func _check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", message)
	else:
		failed += 1
		push_error("[FAIL] " + message)
