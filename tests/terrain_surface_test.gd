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
	_check_surface_stock()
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


func _check_surface_stock() -> void:
	const Nature = preload("res://presentation/world/nature_sprites.gd")
	const Catalog = preload("res://presentation/world/tree_catalog.gd")
	var world := WorldGenerator.new().generate(64, 64, 42)
	var data := ResourceGenerator.new().generate(world)
	var sprites := Nature.new()
	sprites.catalog = Catalog.new(true, true, true)
	sprites.setup(world, data)
	var seen := {}
	var matched := true
	var timber := {}
	for foot: Vector2 in sprites.styles:
		var species := Catalog.species_for(sprites.styles[foot])
		var cell := Vector2i((foot / WorldRenderer.TILE_SIZE).floor())
		if species < Catalog.Plant.TEMPERATE_SHRUB:
			timber[cell] = foot
		var kind := Nature._resource_kind(species)
		if kind < 0:
			continue
		var index := data.get_resource_index(cell.x, cell.y, kind)
		matched = matched and data.capacities[index] > 0 and not seen.has(index)
		seen[index] = foot
	var trees_match := not timber.is_empty()
	var exclusive := true
	for y in world.height:
		for x in world.width:
			var cell := Vector2i(x, y)
			trees_match = trees_match and timber.has(cell) == ResourceGenerator.has_tree(world, cell)
			var sources := int(timber.has(cell))
			for kind in GatherSystem.ACTION_NAMES:
				var index := data.get_resource_index(x, y, kind)
				matched = matched and (data.capacities[index] > 0.0) == seen.has(index)
				sources += int(seen.has(index))
			exclusive = exclusive and sources <= 1
	_check(matched and not seen.is_empty(), "Ветки, камни и еда имеют отдельные спрайты на всех клетках сбора")
	_check(exclusive and trees_match, "Сухостой привязан к деревьям, новые источники не накладываются")
	var index: int = seen.keys()[0]
	var point: Vector2 = seen[index]
	var pos := Vector2i((point / WorldRenderer.TILE_SIZE).floor())
	var view := Rect2(point - Vector2.ONE * 40, Vector2.ONE * 80)
	var count := data.amounts[index]
	var kind := index % ResourceData.RESOURCE_COUNT
	var visible := point in sprites.visible_trees(view)
	data.extract(pos.x, pos.y, kind, count)
	var depleted := point not in sprites.visible_trees(view)
	sprites.lod_enabled = true
	_check(visible and depleted and point not in sprites.visible_trees(view), "Нулевой запас исчезает с LOD и без LOD")

	data.amounts[index] = 0.99
	var immature := point not in sprites.visible_trees(view)
	sprites.lod_enabled = false
	_check(immature and point not in sprites.visible_trees(view), "Неполный ресурс скрыт с LOD и без LOD")
	data.amounts[index] = 1.0
	_check(point in sprites.visible_trees(view), "Ресурс возвращается при восстановлении целой единицы")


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
