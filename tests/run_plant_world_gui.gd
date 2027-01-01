extends SceneTree

const Main = preload("res://scenes/main.gd")
const Nature = CharacterRenderer.NatureSprites
const Catalog = Nature.TreeCatalog
const FOOD := ResourceData.ResourceType.WILD_FOOD
const SEED := 981518787
var _passed: int
var _failed: int


func _initialize() -> void:
	_run.call_deferred()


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
	var resources: ResourceData = main.resources
	var counts := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var centers: Dictionary[int, Vector2] = {}
	var food_foot := Vector2.INF
	var shrub_foot := Vector2.INF
	var eligible: bool = true
	var food_mapping: bool = true
	for foot: Vector2 in nature.styles:
		var species: int = Catalog.species_for(nature.styles[foot])
		if species < Catalog.Plant.TEMPERATE_SHRUB or species > Catalog.Plant.HERBS:
			continue
		var cell := Vector2i((foot / 32.0).floor())
		var biome: int = world.get_biome(cell.x, cell.y)
		var terrain: int = world.get_terrain(cell.x, cell.y)
		counts[species - Catalog.Plant.TEMPERATE_SHRUB] += 1
		centers[species] = foot
		eligible = eligible and Nature.SHRUBS.has(biome) and terrain in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS]
		if species == Catalog.Plant.HERBS:
			eligible = eligible and resources.get_capacity(cell.x, cell.y, FOOD) == 0.0 and Nature._resource_kind(species) == -1
		elif species >= Catalog.Plant.RED_BERRIES:
			eligible = eligible and resources.get_capacity(cell.x, cell.y, FOOD) > 0.0
			if species == Catalog.Plant.BLUE_BERRIES:
				food_mapping = food_mapping and biome in [WorldData.Biome.TAIGA, WorldData.Biome.TEMPERATE_FOREST]
			elif species == Catalog.Plant.RED_BERRIES:
				food_mapping = food_mapping and biome in [WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TROPICAL_FOREST, WorldData.Biome.GRASSLAND,
					WorldData.Biome.STEPPE, WorldData.Biome.SAVANNA, WorldData.Biome.DESERT]
			if resources.get_amount(cell.x, cell.y, FOOD) >= 1.0:
				food_foot = foot
		else:
			eligible = eligible and species == Nature.SHRUBS[biome]
			if species == Catalog.Plant.TEMPERATE_SHRUB:
				shrub_foot = foot
	print("Plants by species: ", counts)
	_check(eligible and food_mapping and not counts.has(0), "Все растения в основной сцене, на подходящих биомах и суше")
	_check(nature.catalog.atlas.get_image().has_mipmaps(), "Общий атлас использует mipmaps")
	var independent := Nature.new()
	independent.catalog = Catalog.new(true, true)
	independent.setup(world, resources)
	_check(nature.styles == independent.styles, "Детерминированы координаты, размеры и отражение")
	var baseline := Nature.new()
	baseline.catalog = Catalog.new()
	baseline.setup(world, resources)
	var same_trees: bool = true
	for foot: Vector2 in baseline.styles:
		same_trees = same_trees and nature.styles.get(foot, -1) == baseline.styles[foot]
	_check(same_trees, "Сохранились координаты и стили прежних деревьев")
	var visible: Array[Vector2] = nature.visible_trees(full)
	var sorted: bool = true
	for i in range(1, visible.size()):
		sorted = sorted and (visible[i - 1].y < visible[i].y or
			(visible[i - 1].y == visible[i].y and visible[i - 1].x <= visible[i].x))
	_check(sorted and nature.visible_trees(Rect2(0, 0, 256, 256)).size() < visible.size(),
		"Деревья и растения сортируются общим слоем и отсекаются вне кадра")
	if food_foot == Vector2.INF or shrub_foot == Vector2.INF:
		quit(1)
		return

	var path: String = folder.path_join("save-%d.json" % Time.get_ticks_usec())
	main.save_slot = SaveSlot.new(path)
	var food_cell := Vector2i((food_foot / 32.0).floor())
	var amount: float = resources.get_amount(food_cell.x, food_cell.y, FOOD)
	var food_style: int = nature.styles[food_foot]
	_check(food_foot not in nature.visible_trees(full, 0.15)
		and main.player_controller._preview_error(FOOD, food_cell).is_empty()
		and not main.player_controller._hover_hint_text(food_cell).contains("Есть спелые ягоды"),
		"На общем обзоре сбор доступен без лишней подписи")
	resources.extract(food_cell.x, food_cell.y, FOOD, amount)
	_check(food_foot not in nature.visible_trees(full, 0.15)
		and not main.player_controller._preview_error(FOOD, food_cell).is_empty(),
		"Истощение скрытого спрайта блокирует сбор")
	_check(food_foot not in nature.visible_trees(full), "После исчерпания еды спрайт скрывается")
	_check(shrub_foot in nature.visible_trees(full), "Декоративный куст остаётся виден")
	main._save_game()
	main._load_game()
	_check(main.save_slot.error.is_empty(), "Основная сцена сохранила и загрузила тестовый слот")
	var loaded: Nature = main.character_renderer.nature
	_check(loaded.styles == nature.styles and food_foot not in loaded.visible_trees(full),
		"Позиции и внешний вид сохранены, истощённое растение скрыто после загрузки")
	_check(loaded.lod_enabled and food_foot not in loaded.visible_trees(full, 0.15),
		"После загрузки режим общего обзора и скрытая клетка корректны")
	main.resources.regenerate(food_cell.x, food_cell.y, FOOD, amount)
	_check(food_foot not in loaded.visible_trees(full, 0.15)
		and main.player_controller._preview_error(FOOD, food_cell).is_empty(),
		"Ресурс восстановился при скрытом спрайте, сбор снова доступен")
	_check(food_foot in loaded.visible_trees(full) and loaded.styles[food_foot] == food_style,
		"Восстановление возвращает тот же спрайт на прежнее место")

	for species: int in range(Catalog.Plant.TEMPERATE_SHRUB, Catalog.Plant.HERBS + 1):
		if centers.has(species):
			await _capture(main, folder.path_join("plants-%d.png" % species), centers[species], 2.0)
	var scenic_focus: Vector2 = centers.get(Catalog.Plant.TROPICAL_SHRUB, shrub_foot)
	# Автообновление сведений о клетке меняет HUD при смене масштаба.
	main.resource_inspector.hide()
	main.character_inspector.hide()
	main.player_hud.hide()
	await _capture(main, folder.path_join("plants-mid.png"), scenic_focus, 1.0)
	await _capture(main, folder.path_join("plants-overview.png"), scenic_focus, 0.6)
	await _review_lod(main, folder, full, scenic_focus, food_cell)
	var depth := Nature.new()
	depth.catalog = Catalog.new(true)
	var center_cell := Vector2i(world.width / 2, world.height / 2)
	depth.add_cell(center_cell, Catalog.Plant.TEMPERATE_SHRUB)
	depth.add_cell(center_cell + Vector2i(2, 0), 0)
	var test_shrub: Vector2 = depth.styles.keys()[0]
	main.character_renderer.set_nature(depth)
	# Этот прежний тест изолирует сортировку меток. Спрайт проверяется отдельно.
	main.world_renderer.modulate = Color.WHITE
	main.character_renderer.illustrated = false
	main.character_renderer.show_early_preview = false
	main.character_renderer.set_human_visual(null)
	var character: CharacterData = main.character_registry.create_character()
	main.character_renderer.setup(main.character_registry)
	character.position = test_shrub - Vector2(0, 20)
	var behind: Image = await _capture(main, "", test_shrub, 2.0)
	var pixel_scale: Vector2 = Vector2(behind.get_size()) / root.get_visible_rect().size
	var behind_at := Vector2i((main.world_renderer.position + character.position * 2.0) * pixel_scale)
	character.position = test_shrub + Vector2(0, 12)
	var ahead: Image = await _capture(main, "", test_shrub, 2.0)
	var ahead_at := Vector2i((main.world_renderer.position + character.position * 2.0) * pixel_scale)
	_check(behind.get_pixelv(behind_at) != CharacterRenderer.MALE_COLOR
		and ahead.get_pixelv(ahead_at) == CharacterRenderer.MALE_COLOR, "Спрайт куста сортируется относительно персонажа")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	print("Plant world GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)


func _capture(main: Main, path: String, focus: Vector2, zoom: float) -> Image:
	main.camera_controller._apply_view(zoom, root.get_visible_rect().get_center() - focus * zoom)
	main.character_renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if not path.is_empty():
		_check(image.save_png(path) == OK, "Снимок в основной сцене " + path.get_file())
	return image


func _review_lod(main: Main, folder: String, full: Rect2, focus: Vector2, cell: Vector2i) -> void:
	var nature: Nature = main.character_renderer.nature
	var stocks: PackedFloat32Array = main.resources.amounts.duplicate()
	var tick: int = main.simulation.get_current_tick()
	var all: Array[Vector2] = nature.visible_trees(full, 2.0)
	var medium: Array[Vector2] = nature.visible_trees(full, 0.32)
	var mid_level: int = nature.detail_level
	var mid_opacity: float = nature._detail_opacity[Nature.Detail.SHRUB]
	var far: Array[Vector2] = nature.visible_trees(full, 0.15)
	_check(nature.detail_level == 2 and far.size() < medium.size() and medium.size() < all.size()
		and nature.processed_count == far.size(), "Дальний план не обходит скрытые группы")
	_check(mid_level == 1 and mid_opacity > 0.0 and mid_opacity < 1.0,
		"Средний план плавно гасит кустарники")
	_check(far == nature.visible_trees(full, 0.15), "Дальний план детерминирован")
	main.world_renderer.water_animation_enabled = false
	for zoom: float in [0.15, 0.4, 2.0]:
		main.nature_lod_enabled = false
		var before: Image = await _capture(main, folder.path_join("before-%.2f.png" % zoom), focus, zoom)
		main.nature_lod_enabled = true
		var after: Image = await _capture(main, folder.path_join("after-%.2f.png" % zoom), focus, zoom)
		if zoom == 2.0:
			_check(before.get_data() == after.get_data(), "Ближний LOD сохраняет исходный кадр")
	_check(main.resources.amounts == stocks and main.simulation.get_current_tick() == tick,
		"Переключение LOD не меняет тики и запасы")
	_check(main.command_processor.action_queue.gathering.validate(cell, FOOD).is_empty(),
		"Проверка сбора ресурса не зависит от LOD")


func _check(passed: bool, label: String) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
		push_error(label)
