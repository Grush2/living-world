extends Node2D

const PreviewViewport = preload("res://presentation/characters/early_character_preview.gd")
const ConstructionView = preload("res://presentation/world/construction_view.gd")
const WorldClock = preload("res://simulation/world_clock.gd")
const DEFAULT_PREVIEW_GLB := "G:/GameDev/Assets/Characters/ART-PIPE-004.5/godot/Bfitted.glb"
const SHORT_HAIR_GLB := "G:/GameDev/Assets/Characters/MPFB-003.5/godot/Bcrop.glb"

func _setup_early_character_preview() -> void:
	if not OS.is_debug_build() or DisplayServer.get_name() == "headless":
		return
	var path := OS.get_environment("LIVING_WORLD_PREVIEW_GLB")
	if path.is_empty():
		path = DEFAULT_PREVIEW_GLB
	var preview := PreviewViewport.new()
	character_renderer.add_child(preview)
	var result := preview.load_model(path)
	if result != OK:
		preview.queue_free()
		push_warning("Не удалось открыть пробную 3D-модель: " + error_string(result))
		return
	character_renderer.early_preview = preview
	character_renderer.show_early_preview = true
	preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if path != DEFAULT_PREVIEW_GLB:
		return
	result = preview.load_locomotion(path.get_base_dir().path_join("Library.glb"))
	if result != OK:
		push_warning("Не удалось подключить ожидание и ходьбу: " + error_string(result))
		return
	preview.update_locomotion(false, false, Vector2.ZERO, 0.0)
	preview.appearance_id = "Bfitted"
	character_renderer.early_appearances.append(preview)
	var library := preview._player.get_animation_library(&"")
	for variant: String in ["Afitted", "Cfitted", "Bloose"]:
		var source := _load_early_variant(path.get_base_dir().path_join(variant + ".glb"), library)
		if source != null:
			source.appearance_id = variant
			character_renderer.early_appearances.append(source)
	var crop := _load_early_variant(path, library)
	if crop != null:
		var donor := PreviewViewport.new()
		if donor.load_model(SHORT_HAIR_GLB) == OK and crop.use_short_hair(donor._model):
			crop.appearance_id = "Bfitted_crop"
			character_renderer.early_appearances.append(crop)
		else:
			push_warning("Короткая причёска недоступна для этой модели")
			crop.queue_free()
		donor.free()


func _load_early_variant(path: String, library: AnimationLibrary) -> PreviewViewport:
	var preview := PreviewViewport.new()
	character_renderer.add_child(preview)
	if preview.load_model(path) != OK or preview.set_locomotion(library) != OK:
		preview.queue_free()
		push_warning("Недоступен вариант предпросмотра " + path.get_file())
		return null
	preview.update_locomotion(false, false, Vector2.ZERO, 0.0)
	return preview


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode not in [KEY_F6, KEY_F7]:
		return
	if is_instance_valid(character_renderer) and event.physical_keycode == KEY_F6:
		character_renderer.illustrated = not character_renderer.illustrated
		character_renderer.show_early_preview = not character_renderer.illustrated and is_instance_valid(character_renderer.early_preview)
		character_renderer.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if not is_instance_valid(character_renderer) or not is_instance_valid(character_renderer.early_preview):
		return
	character_renderer.illustrated = false
	character_renderer.show_early_preview = not character_renderer.show_early_preview
	character_renderer.queue_redraw()
	get_viewport().set_input_as_handled()

const WORLD_WIDTH: int = 128
const WORLD_HEIGHT: int = 128
@export var world_seed: int = -1
@export var nature_lod_enabled: bool = true:
	set(value):
		nature_lod_enabled = value
		if is_instance_valid(character_renderer) and character_renderer.nature != null:
			character_renderer.nature.lod_enabled = value
			character_renderer.queue_redraw()
const STARTING_POPULATION: int = 8

var simulation: SimulationRunner

var world: WorldData
var world_generator: WorldGenerator = WorldGenerator.new()

var resources: ResourceData
var resource_generator: ResourceGenerator = ResourceGenerator.new()

var character_registry: CharacterRegistry = CharacterRegistry.new()
var character_generator: CharacterGenerator

var player_manager: PlayerManager
var local_player: PlayerData

var movement_system: MovementSystem
var command_processor: CommandProcessor
var player_controller: PlayerController

var world_renderer: WorldRenderer
var character_renderer: CharacterRenderer
var _human_visual := CharacterRenderer.HumanVisual.new()

var resource_inspector: ResourceInspector
var character_inspector: CharacterInspector
var player_hud: PlayerHUD
const HeroInterface = preload("res://ui/hero_interface.gd")
var hero_interface: HeroInterface
const SurvivalPanel = preload("res://ui/survival_panel.gd")
var survival_panel: SurvivalPanel
var survival_audio := preload("res://presentation/world/survival_sounds.gd").new()

var camera_controller: WorldCameraController

var needs_system: NeedsSystem
var needs_inspector: NeedsInspector

var npc_behavior_system: NpcBehaviorSystem
var time_controls: TimeControls
var save_controls: SaveControls
var save_slot := SaveSlot.new()
const DeveloperTools = preload("res://ui/developer_tools.gd")
var developer_tools: DeveloperTools
var _debug_save_active: bool = false
const ContextInputTrace = preload("res://entities/context_input_trace.gd")
var _context_trace: ContextInputTrace


func _ready() -> void:
	print("Living World: запуск симуляции")
	if "--ctrl005-trace" in OS.get_cmdline_user_args() or FileAccess.file_exists(ContextInputTrace.MARKER):
		_context_trace = ContextInputTrace.new()
		_context_trace.start(get_window(), scene_file_path)
		get_window().window_input.connect(_trace_window_input)
		get_window().focus_entered.connect(func() -> void: _context_trace.record("WINDOW_FOCUS", {"focused": true}))
		get_window().focus_exited.connect(func() -> void: _context_trace.record("WINDOW_FOCUS", {"focused": false}))

	var startup := get_tree().root.get_node_or_null("WorldLoading") as SaveControls.LoadingScreen
	if OS.is_debug_build():
		var on_suite := startup.before_suite if startup != null else Callable()
		if not await TestSuiteRunner.run(on_suite):
			push_error("Автоматические тесты не пройдены")
			get_tree().quit(1)
			return

	if startup != null:
		await startup.stage(1, "Рельеф, вода и ресурсы")
	_generate_world()

	if startup != null:
		await startup.stage(2, "Размещение жителей")
	if not _generate_population():
		get_tree().quit(1)
		return

	if not _create_player():
		get_tree().quit(1)
		return

	_create_control_systems()
	needs_system = NeedsSystem.new(character_registry, movement_system, world.world_seed)
	npc_behavior_system = NpcBehaviorSystem.new(
		world, resources, character_registry, player_manager, movement_system,
		command_processor.action_queue, world.world_seed, OS.is_debug_build()
	)
	npc_behavior_system.select_settlers()
	if startup != null:
		await startup.stage(3, "Подготовка карты")
	simulation = SimulationRunner.new(command_processor, needs_system, npc_behavior_system)
	_attach_game_view()
	add_child(survival_audio)
	save_controls = SaveControls.new()
	add_child(save_controls)
	survival_audio.enabled = save_controls.action_sounds
	save_controls.action_sounds_changed.connect(func(value: bool) -> void: survival_audio.enabled = value)
	save_controls.tree_visibility_changed.connect(_set_tree_visibility)
	_set_tree_visibility(save_controls.reveal_actors)
	save_controls.save_requested.connect(_save_game, CONNECT_DEFERRED)
	save_controls.load_requested.connect(_load_game, CONNECT_DEFERRED)
	_create_developer_tools()
	if get_tree().has_meta(&"load_living_world_save"):
		get_tree().remove_meta(&"load_living_world_save")
		if startup != null:
			await _restore_with_progress(startup, 4)
		else:
			_load_game.call_deferred()
	if startup != null:
		await startup.finish()
		get_tree().paused = false

	print("")
	print("Управление персонажем:")
	print("ЛКМ — инспектор")
	print("ПКМ — движение по суше или питьё у пресной воды")
	print("Shift + ПКМ — добавить основное действие в очередь")
	print("E — меню клетки, Shift + E — меню добавления в очередь")
	print("Esc — закрыть меню клетки")
	print("S — остановиться и очистить очередь")
	print("F1 — информация о главном персонаже")
	print("F4 — инспектор потребностей")

	print("")
	print("Управление камерой:")
	print("Колесо мыши — масштабирование")
	print("Средняя кнопка мыши — перемещение камеры")
	print("Стрелки клавиатуры — перемещение камеры")
	print("F2 — центрирование на персонаже")
	print("F3 — слежение и игровая мышь: ЛКМ — действие, ПКМ — меню клетки")
	print("Home — глобальный обзор")


# Генерация мира.
func _generate_world() -> void:
	var selected_seed: int = world_seed

	if selected_seed == -1:
		var rng := RandomNumberGenerator.new()
		rng.randomize()

		selected_seed = rng.randi_range(0, 2147483647)

	world = world_generator.generate(
		WORLD_WIDTH,
		WORLD_HEIGHT,
		selected_seed
	)

	resources = resource_generator.generate(world)


	print("")
	print("Мир успешно создан")
	print("Seed: ", selected_seed)
	print("Размер: ", WORLD_WIDTH, " x ", WORLD_HEIGHT)

	print(
		"Количество клеток: ",
		WORLD_WIDTH * WORLD_HEIGHT
	)

	print("Природные ресурсы сгенерированы")

	_print_resource_statistics()


# Генерация стартового населения.
func _generate_population() -> bool:
	character_generator = CharacterGenerator.new(
		world.world_seed ^ 86420
	)

	var starting_group := character_generator.generate_starting_group(
		character_registry,
		world,
		resources,
		STARTING_POPULATION
	)

	if starting_group.size() != STARTING_POPULATION:
		push_error("Не удалось создать стартовую группу")
		return false
	if not WaterMap.ensure_starting_water(world, resources, starting_group):
		push_error("Не удалось обеспечить доступную пресную воду у стартовой группы")
		return false

	print("")
	print("Стартовое население создано")
	print("Персонажей: ", starting_group.size())

	return true


# Создание игрока.
func _create_player() -> bool:
	player_manager = PlayerManager.new(character_registry)

	local_player = player_manager.create_player(
		"Локальный игрок"
	)

	var living_characters := character_registry.get_living_characters()

	if living_characters.is_empty():
		push_error("Нет доступных персонажей")
		return false

	var rng := RandomNumberGenerator.new()

	rng.seed = world.world_seed ^ 741852

	var selected_index: int = rng.randi_range(
		0,
		living_characters.size() - 1
	)

	var selected_character: CharacterData = (
		living_characters[selected_index]
	)

	if not player_manager.assign_character(
		local_player.id,
		selected_character.id
	):
		push_error("Не удалось назначить главного персонажа")
		return false

	print("")
	print("Локальный игрок создан")
	print("ID главного персонажа: ", selected_character.id)

	return true


# Создание системы управления.
func _create_control_systems() -> void:
	movement_system = PathMovementSystem.new(
		world,
		character_registry
	)

	command_processor = CommandProcessor.new(
		player_manager,
		movement_system,
		resources
	)

	print("Система движения подключена")
	print("Обработчик команд подключён")
	print("Система очереди действий подключена")
	print("Навигационная сетка создана")
	print("Система поиска пути подключена")


func _trace_window_input(event: InputEvent) -> void:
	if event is InputEventKey:
		_context_trace.key("ROOT_WINDOW", event, get_viewport())


func _create_player_controller() -> void:
	player_controller = PlayerController.new()
	player_controller.context_trace = _context_trace

	world_renderer.add_child(player_controller)

	player_controller.z_index = 2
	player_controller.item_system = command_processor.items

	player_controller.setup(
		player_manager,
		simulation,
		command_processor.action_queue,
		movement_system,
		character_renderer,
		local_player.id
	)

# Создание интерфейса игрока.
func _create_player_interface() -> void:
	character_inspector = CharacterInspector.new()

	add_child(character_inspector)

	character_inspector.setup(
		character_renderer,
		player_manager,
		local_player.id
	)

	player_hud = PlayerHUD.new()

	add_child(player_hud)

	character_inspector.action_queue = command_processor.action_queue
	character_inspector.setup_items(command_processor, simulation)
	character_inspector.show_player_character()


# Подключение камеры.
func _create_camera() -> void:
	camera_controller = WorldCameraController.new()

	add_child(camera_controller)

	var map_size := Vector2(
		world.width * WorldRenderer.TILE_SIZE,
		world.height * WorldRenderer.TILE_SIZE
	)

	camera_controller.setup(
		world_renderer,
		character_renderer,
		player_controller,
		player_manager,
		local_player.id,
		map_size
	)
	if character_renderer.show_early_preview:
		camera_controller.focus_player()


# Подключение инспектора потребностей.
func _create_needs_inspector() -> void:
	needs_inspector = NeedsInspector.new()

	add_child(needs_inspector)

	needs_inspector.setup(
		needs_system,
		character_registry,
		player_manager,
		local_player.id,
		resource_inspector,
		character_inspector
	)

	print("")
	print("Система потребностей подключена")

	print(
		"Зарегистрировано состояний потребностей: ",
		needs_system.get_state_count()
	)


func _attach_game_view(tutorial_flags: int = 0) -> void:
	survival_audio._silence()
	survival_audio.player = local_player
	command_processor.action_queue.survival_finished.connect(survival_audio.play_action)
	_create_world_view()
	resource_inspector.construction = command_processor.action_queue.construction
	var construction_view := ConstructionView.new()
	world_renderer.add_child(construction_view)
	construction_view.setup(command_processor.action_queue.construction)
	character_renderer = CharacterRenderer.new()

	world_renderer.add_child(character_renderer)

	character_renderer.z_index = 1

	character_renderer.setup(character_registry)
	character_renderer.action_queue = command_processor.action_queue
	character_renderer.set_construction_view(construction_view)
	character_renderer.sample_simulation_positions()
	character_renderer.set_human_visual(_human_visual)
	character_renderer.ground_selection = true
	_setup_early_character_preview()
	var nature := CharacterRenderer.NatureSprites.new()
	nature.lod_enabled = nature_lod_enabled
	nature.catalog = CharacterRenderer.NatureSprites.TreeCatalog.new(true, true, true)
	nature.setup(world, resources)
	nature.harvested = command_processor.survival.harvested
	character_renderer.set_nature(nature)
	if is_instance_valid(save_controls):
		_set_tree_visibility(save_controls.reveal_actors)
	world_renderer.modulate = CharacterRenderer.NatureSprites.daylight(WorldClock.hour(simulation.get_current_tick()))

	world_renderer.update_fires(command_processor.survival.fires)
	character_renderer.set_player_character(local_player.controlled_character_id)
	var notices := preload("res://presentation/world/skill_notices.gd").new()
	character_renderer.add_child(notices)
	notices.setup(character_renderer, character_registry, local_player, survival_audio)
	_create_player_interface()
	_create_needs_inspector()
	character_inspector.set_behavior_system(npc_behavior_system)
	print("Автономное поведение NPC активировано")
	simulation.tick_completed.connect(_on_tick_completed)
	player_hud.setup(player_manager, local_player.id, command_processor.action_queue, simulation)
	time_controls = TimeControls.new()
	add_child(time_controls)
	time_controls.setup(simulation)
	_create_player_controller()
	_create_camera()
	player_hud.bind_guide(player_controller, tutorial_flags)
	hero_interface = HeroInterface.new()
	add_child(hero_interface)
	hero_interface.setup(player_hud, player_controller, character_inspector, resource_inspector, needs_inspector)
	survival_panel = SurvivalPanel.new()
	survival_panel.setup(hero_interface, command_processor, simulation)
	player_controller.survival_panel = hero_interface.sidebar
	if developer_tools != null:
		developer_tools.bind_view(world_renderer, resources)


func _create_developer_tools() -> void:
	if not OS.is_debug_build():
		return
	developer_tools = DeveloperTools.new()
	developer_tools.name = "DeveloperTools"
	add_child(developer_tools)
	developer_tools.bind_view(world_renderer, resources)
	developer_tools.stocks_changed.connect(_on_debug_stocks_changed)
	developer_tools.set_character_size(_human_visual.size_index)
	developer_tools.character_size_changed.connect(_on_debug_character_size_changed)
	developer_tools.test_chopper_requested.connect(_give_test_chopper)


func _give_test_chopper() -> void:
	if not OS.is_debug_build():
		return
	var hero := player_manager.get_controlled_character(local_player.id)
	if hero == null or not hero.is_alive:
		return
	_activate_debug_save()
	var id := command_processor.items.create_stone_chopper(hero, 50)
	save_controls.show_result("Тестовое рубило №%d · отдельный слот" % id if id > 0 else "Выдать рубило не удалось", id > 0)


func _on_debug_character_size_changed(index: int) -> void:
	if not OS.is_debug_build() or index < 0 or index >= CharacterRenderer.HumanVisual.HEIGHTS.size():
		return
	_human_visual.size_index = index
	character_renderer.queue_redraw()


func _on_debug_stocks_changed() -> void:
	if not OS.is_debug_build():
		return
	_activate_debug_save()
	character_renderer.queue_redraw()
	resource_inspector.invalidate_cell()


func _activate_debug_save() -> void:
	if not _debug_save_active:
		save_slot = SaveSlot.new("user://living_world_debug_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
		_debug_save_active = true
		save_controls.show_result("Активен отдельный отладочный слот", true)


func _create_world_view() -> void:
	world_renderer = WorldRenderer.new()
	world_renderer.name = "WorldRenderer"

	add_child(world_renderer)

	world_renderer.set_world(world)

	var viewport_size: Vector2 = get_viewport_rect().size

	var map_size := Vector2(
		world.width * WorldRenderer.TILE_SIZE,
		world.height * WorldRenderer.TILE_SIZE
	)

	var fit_scale: float = minf(
		viewport_size.x / map_size.x,
		viewport_size.y / map_size.y
	)

	world_renderer.scale = Vector2.ONE * fit_scale

	world_renderer.position = (
		viewport_size - map_size * fit_scale
	) / 2.0

	resource_inspector = ResourceInspector.new()

	add_child(resource_inspector)

	resource_inspector.setup(
		world,
		resources,
		world_renderer
	)


func _save_game() -> void:
	var game := SavedSimulation.new()
	game.world = world
	game.resources = resources
	game.registry = character_registry
	game.character_generator = character_generator
	game.players = player_manager
	game.local_player = local_player
	game.movement = movement_system
	game.commands = command_processor
	game.needs = needs_system
	game.behavior = npc_behavior_system
	game.runner = simulation
	game.tutorial_flags = player_hud.guide.flags
	var saved: bool = save_slot.save(game)
	var message: String = "Отладочный мир сохранён" if _debug_save_active else "Мир сохранён"
	save_controls.show_result(message if saved else save_slot.error, saved)


func _load_game() -> void:
	if is_instance_valid(save_controls.loading):
		_restore_with_progress(save_controls.loading, 1)
	else:
		_apply_game(save_slot.load_game())


func _restore_with_progress(screen: SaveControls.LoadingScreen, completed: int) -> void:
	await screen.stage(completed, "Чтение сохранения")
	var game: SavedSimulation = save_slot.load_game()
	if game != null:
		await screen.stage(completed + 1, "Восстановление карты")
	_apply_game(game)


func _apply_game(game: SavedSimulation) -> void:
	if game == null:
		save_controls.show_result(save_slot.error, false)
		return

	var was_playing := player_controller.follow_controls
	var was_collapsed := hero_interface.collapsed
	var illustrated := character_renderer.illustrated
	for node: Node in [hero_interface, needs_inspector, character_inspector, resource_inspector,
		player_hud, camera_controller, time_controls, world_renderer]:
		node.free()
	world = game.world
	resources = game.resources
	character_registry = game.registry
	character_generator = game.character_generator
	player_manager = game.players
	local_player = game.local_player
	movement_system = game.movement
	command_processor = game.commands
	needs_system = game.needs
	npc_behavior_system = game.behavior
	npc_behavior_system.select_settlers()
	npc_behavior_system.trace_actions = OS.is_debug_build()
	simulation = game.runner
	_attach_game_view(game.tutorial_flags)
	if illustrated:
		character_renderer.illustrated = true
		character_renderer.show_early_preview = false
	hero_interface.set_collapsed(was_collapsed)
	if was_playing:
		camera_controller.toggle_follow()
	save_controls.show_result("Отладочное сохранение загружено" if _debug_save_active else "Сохранение загружено", true)


# Статистика природных ресурсов.
func _print_resource_statistics() -> void:
	var totals := PackedFloat64Array()

	totals.resize(ResourceData.RESOURCE_COUNT)

	for y in range(world.height):
		for x in range(world.width):
			for i in range(ResourceData.RESOURCE_COUNT):
				totals[i] += resources.get_amount(x, y, i)

	print("")
	print("=== ПРИРОДНЫЕ РЕСУРСЫ ===")

	for i in range(ResourceData.RESOURCE_COUNT):
		print(
			ResourceData.RESOURCE_NAMES[i],
			": ",
			roundi(totals[i])
		)


# Обновление симуляции.
func _set_tree_visibility(enabled: bool) -> void:
	character_renderer.nature.reveal_actors = enabled
	character_renderer.queue_redraw()


func _process(delta: float) -> void:
	if simulation != null:
		simulation.update(delta)
		if is_instance_valid(character_renderer):
			character_renderer.set_visual_fraction(simulation.get_visual_tick_fraction())
			var speed := 0.0 if simulation.is_paused() else simulation.get_speed()
			character_renderer.update_early_actors(movement_system, speed, delta)
			survival_audio.listen(delta, world, command_processor.action_queue, simulation,
				player_manager.get_controlled_character(local_player.id), character_renderer._visible_actors)


func _on_tick_completed(tick: int) -> void:
	world_renderer.modulate = CharacterRenderer.NatureSprites.daylight(WorldClock.hour(tick))
	world_renderer.update_fires(command_processor.survival.fires)
	character_renderer.sample_simulation_positions()
	if tick % 10 == 0:
		character_renderer.queue_redraw()
	if tick % 100 == 0:
		print(
			"Тик: ",
			tick,
			" | Время симуляции: ",
			tick * SimulationCore.TICK_INTERVAL,
			" сек."
		)
