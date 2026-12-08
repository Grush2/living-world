extends "res://tests/run_plant_world_gui.gd"

const FIRST_GROUND := Catalog.Ground.BRANCHES
const GROUND_END := Catalog.Ground.BOULDER
const WOOD := ResourceData.ResourceType.WOOD
const STONE := ResourceData.ResourceType.STONE


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var folder: String = args[0]
	root.size = Vector2i(1280, 800)
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.world_seed = SEED
	root.add_child(main)
	if main.character_renderer == null:
		quit(1)
		return
	main.simulation.set_paused(true)
	var nature: Nature = main.character_renderer.nature
	var world: WorldData = main.world
	var full := Rect2(Vector2.ZERO, Vector2(world.width, world.height) * 32.0)
	var resources_before: PackedFloat32Array = main.resources.amounts.duplicate()
	var terrain_before: PackedByteArray = world.terrain.duplicate()
	var counts := PackedInt32Array([0, 0, 0, 0, 0])
	var centers: Dictionary[int, Vector2] = {}
	var seen: Dictionary[Vector2i, bool] = {}
	var eligible: bool = true
	for foot: Vector2 in nature.styles:
		var species: int = Catalog.species_for(nature.styles[foot])
		var cell := Vector2i((foot / 32.0).floor())
		if species < FIRST_GROUND:
			seen[cell] = true
			continue
		counts[species - FIRST_GROUND] += 1
		centers[species] = foot
		eligible = eligible and not seen.has(cell)
		seen[cell] = true
		eligible = eligible and world.get_terrain(cell.x, cell.y) in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS]
		var kind: int = Nature._resource_kind(species)
		if kind >= 0:
			eligible = eligible and main.resources.get_capacity(cell.x, cell.y, kind) > 0.0
		else:
			eligible = eligible and world.get_biome(cell.x, cell.y) in [WorldData.Biome.GRASSLAND,
				WorldData.Biome.TAIGA, WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TROPICAL_FOREST]
	print("Ground object counts: ", counts)
	_check(eligible and not counts.has(0), "Пять спрайтов на допустимой суше с подходящими запасами")
	_check(counts[4] < counts[2] + counts[3], "Валуны реже обычных камней")
	var independent := Nature.new()
	independent.catalog = Catalog.new(true, true)
	independent.setup(world, main.resources)
	_check(independent.styles == nature.styles, "Индекс внешнего вида детерминирован")
	_check(main.resources.amounts == resources_before and world.terrain == terrain_before, "Индекс не меняет симуляцию")
	_check(nature.catalog.atlas.get_image().has_mipmaps(), "Новый общий атлас имеет mipmaps")
	if counts.has(0):
		quit(1)
		return
	var distant: Array[Vector2] = nature.visible_trees(full, 0.15)
	_check(centers[FIRST_GROUND] not in distant and centers[Catalog.Ground.STONES] not in distant,
		"На общем обзоре мелкие ветки и камни исключены")
	var focus: Vector2 = centers[Catalog.Ground.BOULDER]
	await _capture(main, folder.path_join("ground-close.png"), focus, 2.0)
	await _capture(main, folder.path_join("ground-mid.png"), focus, 0.85)
	await _capture(main, folder.path_join("ground-overview.png"), focus, 0.15)
	await _capture(main, folder.path_join("ground-stones.png"), centers[Catalog.Ground.LARGE_STONES], 2.0)

	var branch: Vector2 = centers[FIRST_GROUND]
	var stone: Vector2 = centers[Catalog.Ground.STONES]
	var branch_cell := Vector2i((branch / 32.0).floor())
	var stone_cell := Vector2i((stone / 32.0).floor())
	var wood_stock: float = main.resources.get_amount(branch_cell.x, branch_cell.y, WOOD)
	var stone_stock: float = main.resources.get_amount(stone_cell.x, stone_cell.y, STONE)
	_check(branch in nature.visible_trees(full) and stone in nature.visible_trees(full), "Доступные запасы имеют спрайты")
	main.resources.extract(branch_cell.x, branch_cell.y, WOOD, wood_stock)
	main.resources.extract(stone_cell.x, stone_cell.y, STONE, stone_stock)
	var depleted: Array[Vector2] = nature.visible_trees(full)
	_check(branch not in depleted and stone not in depleted and focus in depleted,
		"Истощение скрывает ресурсные спрайты. Валун остаётся")
	var slot: String = folder.path_join("ground-%d.json" % Time.get_ticks_usec())
	main.save_slot = SaveSlot.new(slot)
	main._save_game()
	main._load_game()
	var loaded: Nature = main.character_renderer.nature
	_check(main.save_slot.error.is_empty() and loaded.styles == nature.styles
		and branch not in loaded.visible_trees(full) and stone not in loaded.visible_trees(full),
		"Загрузка сохраняет позиции, виды и скрытые запасы")
	for tick in range(1, 21):
		main.resources.step_regrowth(tick)
	var refreshed: Array[Vector2] = loaded.visible_trees(full)
	_check(branch in refreshed and loaded.styles[branch] == nature.styles[branch], "Возобновляемые ветки возвращаются")
	_check(stone not in refreshed and main.resources.get_amount(stone_cell.x, stone_cell.y, STONE) == 0.0,
		"Невозобновляемый камень остаётся исчерпан")
	_check(main.command_processor.action_queue.gathering.validate(branch_cell, WOOD).is_empty()
		and branch not in loaded.visible_trees(full, 0.15), "Сбор не зависит от LOD")
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(slot)
	await _contact_sheet(folder)
	print("Ground world GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)


func _contact_sheet(folder: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 448)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var terrain := WorldRenderer.new()
	var world := WorldData.new(15, 7, SEED)
	world.terrain.fill(WorldData.Terrain.PLAINS)
	world.elevation.fill(0.5)
	for y in range(world.height):
		@warning_ignore("integer_division")
		var biome: int = [WorldData.Biome.DESERT, WorldData.Biome.GRASSLAND, WorldData.Biome.TEMPERATE_FOREST][mini(y / 2, 2)]
		for x in range(world.width):
			world.biome[y * world.width + x] = biome
	viewport.add_child(terrain)
	terrain.set_world(world)
	terrain.scale = Vector2.ONE * 2.0
	var renderer := CharacterRenderer.new()
	terrain.add_child(renderer)
	var registry := CharacterRegistry.new()
	renderer.setup(registry)
	var nature := Nature.new()
	nature.catalog = Catalog.new(true, true)
	nature.lod_enabled = true
	for row in range(3):
		for index in range(5):
			nature.add_cell(Vector2i(1 + index * 3, 1 + row * 2), FIRST_GROUND + index)
	renderer.set_nature(nature)
	await process_frame
	await RenderingServer.frame_post_draw
	var frame: Image = viewport.get_texture().get_image()
	_check(frame.save_png(folder.path_join("ground-shadows.png")) == OK, "Контактные тени на песке, траве и лесной подстилке")
	_check(nature.shadow_count > nature.total, "Россыпи используют несколько малых контактных теней")
	var rock: Vector2 = nature.styles.keys()[4]
	var character: CharacterData = registry.create_character()
	character.position = rock - Vector2(0, 22)
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var behind: Image = viewport.get_texture().get_image()
	var behind_sample: Color = behind.get_pixelv(Vector2i(character.position * 2.0))
	character.position = rock + Vector2(0, 10)
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var ahead: Image = viewport.get_texture().get_image()
	_check(behind_sample != CharacterRenderer.MALE_COLOR
		and ahead.get_pixelv(Vector2i(character.position * 2.0)) == CharacterRenderer.MALE_COLOR,
		"Валун перекрывает персонажа позади и остаётся за ним спереди")
