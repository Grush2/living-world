extends SceneTree

const WOOD := ResourceData.ResourceType.WOOD
const FOOD := ResourceData.ResourceType.WILD_FOOD
const STONE := ResourceData.ResourceType.STONE
const Construction = preload("res://simulation/world/construction_system.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if (args.is_empty() or args.size() > 2 or (args.size() == 2 and args[1] != "ownership")
		or DisplayServer.get_name() == "headless"):
		quit(2)
		return
	var review_dir := args[0]
	var ownership := args.size() == 2
	var game := _create_game()
	var actor: CharacterData = game.character_registry.get_character(game.npc_behavior_system.settler.actor_id)
	var actor_id := actor.id
	var queue: ActionQueueSystem = game.command_processor.action_queue
	var gathered := false
	var building := false
	for tick in range(1600):
		_step(game.simulation)
		var activity := queue.get_activity_text(actor_id)
		if not gathered and activity.begins_with("Сбор веток"):
			_show(game, actor, actor.get_cell(MovementSystem.TILE_SIZE))
			gathered = ownership or await _capture(review_dir.path_join("01_gather.png"))
		var cell: Vector2i = game.npc_behavior_system.settler.site_cell
		var site: Construction.Site = queue.construction.sites.get(cell)
		if site != null and site.labor >= 15:
			_show(game, actor, cell)
			building = ownership or await _capture(review_dir.path_join("02_building.png"))
			break
	if not gathered or not building or actor.knows_stone_chopper:
		_fail("На естественной карте не наблюдалась ветка ручного строительства")
		return
	game.save_slot = SaveSlot.new(review_dir.get_base_dir().path_join("technical/review_save.json"))
	game._save_game()
	if not game.save_slot.error.is_empty():
		_fail(game.save_slot.error)
		return
	game._load_game()
	queue = game.command_processor.action_queue
	actor = game.character_registry.get_character(actor_id)
	var hut: Vector2i = game.npc_behavior_system.settler.site_cell
	var restored: Construction.Site = queue.construction.sites.get(hut)
	if restored == null or restored.labor != 15 or restored.builder_id != actor_id:
		_fail("Загрузка не восстановила исполнителя и вклад")
		return
	game.camera_controller._apply_view(3.0, Vector2.ZERO)
	var screen_point: Vector2 = game.world_renderer.get_global_transform_with_canvas() * GatherSystem.cell_center(hut)
	if root.get_visible_rect().has_point(screen_point):
		_fail("Контрольное строительство должно завершаться вне кадра")
		return
	for tick in range(140):
		_step(game.simulation)
		if restored.is_complete():
			break
	var build_tick: int = game.simulation.get_current_tick()
	if ownership:
		await _review_ownership(game, actor, hut, review_dir)
		return
	_show(game, actor, hut)
	if not restored.is_complete() or not await _capture(review_dir.path_join("03_completed.png")):
		_fail("Житель не завершил шалаш вне кадра")
		return
	game.free()
	await process_frame

	game = _create_game()
	actor = game.character_registry.get_character(game.npc_behavior_system.settler.actor_id)
	queue = game.command_processor.action_queue
	actor.knows_stone_chopper = true
	actor.inventory.add(FOOD, 3.0)
	actor.inventory.add(WOOD, 3.0)
	actor.inventory.add(STONE, 1.0)
	actor.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
	var crafting := false
	for tick in range(120):
		_step(game.simulation)
		if queue.get_activity_text(actor.id).begins_with("Изготавливает рубило"):
			_show(game, actor, actor.get_cell(MovementSystem.TILE_SIZE))
			crafting = await _capture(review_dir.path_join("04_crafting.png"))
			break
	if not crafting:
		_fail("В сценарии с известным рецептом житель не выбрал ремесло")
		return
	for tick in range(350):
		_step(game.simulation)
		var site: Construction.Site = queue.construction.sites.get(game.npc_behavior_system.settler.site_cell)
		if site != null and site.is_complete():
			break
	var tool: int = game.command_processor.items.equipped_id(actor.id)
	var tool_site: Construction.Site = queue.construction.sites.get(game.npc_behavior_system.settler.site_cell)
	if tool <= 0 or actor.inventory.get_amount(STONE) != 0.0 or tool_site == null or not tool_site.is_complete():
		_fail("Житель должен изготовить и использовать своё рубило и завершить шалаш")
		return
	var report := FileAccess.open(review_dir.path_join("05_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "manual_path_natural_start": true, "no_player_commands": true,
		"builder": actor_id, "natural_completion_tick": build_tick, "hut_after_load": true,
		"finished_outside_camera": true, "craft_case_seeded_inventory_and_recipe": true,
		"self_crafted_tool": tool, "tool_case_completion_tick": game.simulation.get_current_tick(),
	}, "\t"))
	report.close()
	print("AI-003 independent construction and craft: OK")
	quit(0)


func _review_ownership(game: Node, actor: CharacterData, hut: Vector2i, review_dir: String) -> void:
	var queue: ActionQueueSystem = game.command_processor.action_queue
	var site: Construction.Site = queue.construction.sites.get(hut)
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	_show(game, actor, hut)
	var controller: PlayerController = game.player_controller
	var hut_point := controller.get_global_transform_with_canvas() * GatherSystem.cell_center(hut)
	controller._open_cell_menu(hut_point, false)
	var remove_index := controller._cell_menu.get_item_index(PlayerController.MENU_REMOVE_HUT)
	if (site == null or not site.is_complete() or queue.construction.owner_name(hut) != actor.get_full_name()
		or remove_index < 0 or not controller._cell_menu.is_item_disabled(remove_index)):
		_fail("Владелец шалаша не восстановился или чужое удаление не заблокировано")
		return
	controller._cell_menu.hide()
	if not await _capture(review_dir.path_join("01_owner.png")):
		_fail("Не сохранился кадр с владельцем шалаша")
		return
	queue.cancel(actor.id)
	var distance_cells := 0.0
	for offset in [Vector2i(-3, 0), Vector2i(0, -3), Vector2i(0, 3), Vector2i(3, 0)]:
		var destination := GatherSystem.cell_center(hut + Vector2i(offset))
		if not game.movement_system.navigation.find_path(GatherSystem.cell_center(hut), destination).is_empty():
			actor.position = destination
			distance_cells = destination.distance_to(GatherSystem.cell_center(hut)) / MovementSystem.TILE_SIZE
			break
	if distance_cells <= 1.1:
		_fail("Отсутствует удалённая клетка для проверки подхода владельца")
		return
	actor.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.ENERGY, 39.0)
	for tick in range(50):
		_step(game.simulation)
		if queue.construction.rest_user(hut) == actor.id:
			break
	_show(game, actor, hut)
	if (queue.construction.rest_user(hut) != actor.id
		or game.movement_system.get_target(actor.id) != GatherSystem.cell_center(hut)
		or not await _capture(review_dir.path_join("02_going_home.png"))):
		_fail("Уставший NPC не выбрал свой шалаш")
		return
	for tick in range(90):
		_step(game.simulation)
		if queue.is_inside_hut(actor.id):
			break
	_show(game, actor, hut)
	if not queue.is_inside_hut(actor.id) or not await _capture(review_dir.path_join("03_resting.png")):
		_fail("Владелец не начал отдых внутри своего шалаша")
		return
	var report := FileAccess.open(review_dir.path_join("04_checks.json"), FileAccess.WRITE)
	if report == null:
		_fail("Не сохранился протокол")
		return
	report.store_string(JSON.stringify({
		"seed": 42, "owner": actor.get_full_name(), "owner_id": actor.id,
		"other_player_character_id": hero.id, "foreign_removal_disabled": true,
		"owner_rest_started": true, "ownership_restored_after_load": true,
		"rest_test_start_distance_cells": distance_cells,
	}, "\t"))
	report.close()
	print("AI-003 hut ownership and return: OK")
	quit(0)


func _create_game() -> Node:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	game.simulation.set_paused(true)
	game.player_hud.guide.set_enabled(false)
	game.player_hud._refresh()
	return game


func _show(game: Node, actor: CharacterData, cell: Vector2i) -> void:
	var focus := root.get_visible_rect().size / 2.0 - GatherSystem.cell_center(cell) * 3.0
	game.camera_controller._apply_view(3.0, focus)
	game.character_renderer.set_visual_fraction(1.0)
	game.character_inspector.select_character(actor)
	game.resource_inspector.set_process(false)
	game.resource_inspector._show_cell(cell.x, cell.y)


func _step(runner: SimulationRunner) -> void:
	runner.set_paused(false)
	runner.update(SimulationCore.TICK_INTERVAL)
	runner.set_paused(true)


func _capture(path: String) -> bool:
	for index in range(4):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
