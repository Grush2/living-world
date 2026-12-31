extends RefCounted

const WOOD := ResourceData.ResourceType.WOOD
const FOOD := ResourceData.ResourceType.WILD_FOOD
const STONE := ResourceData.ResourceType.STONE
const Construction = preload("res://simulation/world/construction_system.gd")
const Build = preload("res://simulation/commands/build_command.gd")

var passed: int = 0
var failed: int = 0


func run() -> bool:
	_test_build(false)
	_test_build(true)
	_test_shortage()
	_test_thirst_priority()
	_test_hut_ownership()
	_test_locations()
	_test_distant_resources()
	_test_partial_stock()
	_test_three_builders()
	_test_shared_shortage()
	return failed == 0


func _group_fixture() -> SavedSimulation:
	var game := _fixture(false)
	for x in [5, 6]:
		game.character_generator.generate_character(game.registry, Vector2i(x, 4))
	for actor: CharacterData in game.registry.get_all_characters():
		actor.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
		actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
		actor.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
		actor.inventory.add(FOOD, 5.0)
	return game


func _test_three_builders() -> void:
	var game := _group_fixture()
	var codec := SimulationSnapshot.new()
	var legacy := codec.capture(game)
	legacy.schema_version = 20
	legacy.runtime.npc.erase("additional_settlers")
	var original := game.behavior.settler.actor_id
	game = codec.restore(JSON.parse_string(SaveGameTest.new()._json(legacy)))
	_check(game != null and game.behavior.settler.actor_id == original, "Схема 20 сохраняет первого строителя")
	if game == null:
		return
	game.behavior.select_settlers()
	game.behavior.select_settlers()
	var ids: Array[int] = [original]
	ids.append_array(game.behavior.additional_settlers.keys())
	_check(ids.size() == 3 and not ids.has(game.players.get_controlled_character(game.local_player.id).id),
		"Повторный выбор ограничен тремя NPC и исключает героя")
	for id in ids:
		game.registry.get_character(id).inventory.add(InventoryData.PREPARED_BRANCHES, 3.0)
	for tick in range(10):
		game.runner.update(SimulationCore.TICK_INTERVAL)
		if game.commands.action_queue.construction.sites.size() == 3:
			break
	_check(game.commands.action_queue.construction.sites.size() == 3, "Три строителя выбирают разные площадки")
	var corrupted := codec.capture(game)
	if not corrupted.runtime.npc.additional_settlers.is_empty():
		corrupted.runtime.npc.additional_settlers[0].actor = str(original)
		_check(codec.restore(JSON.parse_string(SaveGameTest.new()._json(corrupted))) == null,
			"Повтор одного строителя в сохранении отклонён")
	game = SaveGameTest.new()._roundtrip(game)
	_check(game != null, "Одновременная работа строителей восстанавливается")
	if game == null:
		return
	for tick in range(150):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	var system := game.commands.action_queue.construction
	for id in ids:
		var worker := game.behavior.settler_for(id)
		var site: Construction.Site = system.sites.get(worker.site_cell)
		_check(site != null and site.is_complete() and site.builder_id == id, "Свой готовый шалаш у %d" % id)
		var actor := game.registry.get_character(id)
		game.commands.action_queue.cancel(id)
		game.behavior._finish_job(actor)
		actor.position = GatherSystem.cell_center(Vector2i(12, 12))
		actor.needs.set_value(CharacterNeeds.Need.ENERGY, 20.0)
	for tick in range(10):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	var restored := SaveGameTest.new()._roundtrip(game)
	for id in ids:
		_check(restored != null and restored.commands.action_queue.construction.rest_user(
			game.behavior.settler_for(id).site_cell) == id, "После загрузки идёт отдыхать в свой дом %d" % id)


func _test_shared_shortage() -> void:
	var game := _group_fixture()
	game.behavior.select_settlers()
	game.resources.set_initial_amount(4, 4, WOOD, 1.0)
	for tick in range(110):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	var total := 0.0
	for actor: CharacterData in game.registry.get_all_characters():
		total += actor.inventory.get_amount(WOOD) + actor.inventory.get_amount(InventoryData.PREPARED_BRANCHES)
	var available := 1.0 + game.resources.regrowth_totals[WOOD]
	var remaining := game.resources.get_amount(4, 4, WOOD)
	_check(total >= 1.0 and is_equal_approx(total + remaining, available)
		and game.commands.action_queue.construction.sites.is_empty(),
		"Единственная доступная ветка при конкуренции не дублируется и не даёт построить шалаш")


func _test_partial_stock() -> void:
	var game := _fixture(false)
	var worker := game.behavior.settler
	var actor := game.registry.get_character(worker.actor_id)
	var origin := actor.get_cell()
	var target := origin + Vector2i.RIGHT
	game.resources.set_initial_amount(origin.x, origin.y, WOOD, 0.001)
	game.resources.set_initial_amount(target.x, target.y, WOOD, 1.0)
	var offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT]
	var started := worker.try_work(actor, 0.0, offsets)
	_check(started and game.movement.is_moving(actor.id), "Строитель выбирает полный запас рядом вместо 0,001 ветки под ногами")


func _test_distant_resources() -> void:
	var game := _fixture(false)
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	var queue := game.commands.action_queue
	var far := Vector2i(11, 6)
	game.resources.set_initial_amount(far.x, far.y, FOOD, 10.0)
	game.resources.set_initial_amount(far.x, far.y, WOOD, 10.0)
	var result := queue.construction.recommend_huts(actor, game.resources, null)
	_check(result.size() == 1 and result[0] == far, "Сильный участок за пределами пяти шагов не дополняется слабыми")
	game.resources.set_initial_amount(3, 10, FOOD, 10.0)
	game.resources.set_initial_amount(3, 10, WOOD, 10.0)
	result = queue.construction.recommend_huts(actor, game.resources, null)
	_check(result.size() == 2 and result.has(far), "Два раздельных сильных участка дают две рекомендации")


func _test_locations() -> void:
	var game := _fixture()
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	var queue := game.commands.action_queue
	var system := queue.construction
	var choices := system.recommend_huts(actor, game.resources, queue.drinking)
	_check(not choices.is_empty() and choices.size() <= 3 and choices == system.recommend_huts(actor, game.resources, queue.drinking),
		"Локальный подбор площадок воспроизводим и ограничен тремя местами")
	if choices.is_empty():
		return
	var valid := true
	for cell in choices:
		valid = valid and system.route_error(actor, cell).is_empty()
	_check(valid and system.sites.is_empty(), "Предпросмотр рекомендует достижимые места и не создаёт постройки")
	actor.inventory.add(InventoryData.PREPARED_BRANCHES, 3.0)
	var offsets: Array[Vector2i] = []
	_check(game.behavior.settler.try_work(actor, 0.0, offsets) and game.behavior.settler.site_cell == choices[0],
		"Строитель использует первое место из общей оценки")
	_check(not system.recommend_huts(actor, game.resources, queue.drinking).has(choices[0]),
		"Занятый участок больше не предлагается")


func _test_build(with_recipe: bool) -> void:
	var game := _fixture()
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	actor.knows_stone_chopper = with_recipe
	if with_recipe:
		actor.inventory.add(STONE, 1.0)
	# Инструмент героя не участвует в выборе NPC.
	var hero := game.players.get_controlled_character(game.local_player.id)
	var foreign_tool := game.commands.items.create_stone_chopper(hero, 50)
	var pending_save: SavedSimulation
	var completed := false
	for tick in range(500):
		game.runner.update(SimulationCore.TICK_INTERVAL)
		var cell := game.behavior.settler.site_cell
		var site: Construction.Site = game.commands.action_queue.construction.sites.get(cell)
		if site != null and site.labor > 0 and pending_save == null:
			pending_save = SaveGameTest.new()._roundtrip(game)
		if site != null and site.is_complete():
			completed = true
			_check(site.builder_id == actor.id and site.bundles == Construction.BUNDLES_REQUIRED,
				"NPC строит свой шалаш из трёх связок (рецепт: %s)" % with_recipe)
			break
	_check(completed and pending_save != null, "NPC начал и завершил стройку без команды игрока (рецепт: %s)" % with_recipe)
	_check(game.commands.items.get_item(foreign_tool).owner_id == hero.id and game.commands.items.equipped_id(hero.id) == -1,
		"NPC оставляет чужой инструмент у владельца")
	_check((game.commands.items.equipped_id(actor.id) > 0) == with_recipe and actor.inventory.get_amount(STONE) == 0.0,
		"Рубило создано из своего камня при известном рецепте; иначе применяется ручная подготовка")
	if pending_save == null:
		return
	var cell := pending_save.behavior.settler.site_cell
	for tick in range(80):
		pending_save.runner.update(SimulationCore.TICK_INTERVAL)
	var restored: Construction.Site = pending_save.commands.action_queue.construction.sites.get(cell)
	_check(restored != null and restored.is_complete() and restored.builder_id == actor.id,
		"Загрузка посреди стройки сохраняет исполнителя, вклад и результат")


func _test_shortage() -> void:
	var game := _fixture(false)
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	var hero := game.players.get_controlled_character(game.local_player.id)
	hero.inventory.add(InventoryData.PREPARED_BRANCHES, 3.0)
	var foreign := hero.get_cell(MovementSystem.TILE_SIZE)
	game.commands.action_queue.construction.place(hero, foreign)
	for tick in range(90):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	var site: Construction.Site = game.commands.action_queue.construction.sites[foreign]
	_check(game.behavior.settler.reason.contains("нет доступных веток") and game.behavior.settler.retry_at > 0
		and site.bundles == 0 and hero.inventory.get_amount(InventoryData.PREPARED_BRANCHES) == 3.0,
		"При дефиците NPC откладывает свой шалаш и продолжает обычное поведение без чужих связок")


func _test_thirst_priority() -> void:
	var dry := _fixture()
	var actor := dry.registry.get_character(dry.behavior.settler.actor_id)
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 5.0)
	for tick in range(45):
		dry.runner.update(SimulationCore.TICK_INTERVAL)
	var pending: ActionQueueSystem.PendingQueue = dry.commands.action_queue._pending.get(actor.id)
	_check(dry.behavior.settler.site_cell == Construction.NO_SITE and actor.inventory.get_amount(WOOD) == 0.0
		and (pending == null or pending.gather_action == null),
		"При критической жажде без доступной воды NPC откладывает работу даже при наличии веток")


func _test_hut_ownership() -> void:
	var game := _fixture()
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	var hero := game.players.get_controlled_character(game.local_player.id)
	var queue := game.commands.action_queue
	var hut := actor.get_cell(MovementSystem.TILE_SIZE)
	queue.construction.place(actor, hut)
	var site := queue.construction.sites[hut]
	site.labor = Construction.LABOR_TICKS
	site.bundles = Construction.BUNDLES_REQUIRED
	game.behavior.settler.site_cell = hut
	_check(queue.construction.owner_name(hut) == actor.get_full_name()
		and not game.commands.execute(Build.new(game.local_player.id, hero.id, Build.Action.REMOVE, hut))
		and queue.construction.sites.has(hut), "Чужой персонаж не может разобрать шалаш владельца")
	var away := hut + Vector2i(3, 0)
	actor.position = GatherSystem.cell_center(away)
	actor.needs.set_value(CharacterNeeds.Need.ENERGY, 39.0)
	for tick in range(10):
		game.runner.update(SimulationCore.TICK_INTERVAL)
		if queue.construction.rest_user(hut) == actor.id:
			break
	_check(queue.construction.rest_user(hut) == actor.id and game.movement.get_target(actor.id) == GatherSystem.cell_center(hut),
		"Уставший строитель предпочитает свой шалаш, даже если он дальше соседней клетки")
	var restored := SaveGameTest.new()._roundtrip(game)
	_check(restored != null and restored.commands.action_queue.construction.rest_user(hut) == actor.id,
		"Владелец и его маршрут к шалашу переживают загрузку")
	queue.cancel(actor.id)
	_check(queue.construction.reserve_rest(hero.id, hut) and not game.behavior.settler.try_hut_rest(actor, game.behavior._time),
		"Занятый шалаш не перехватывается у отдыхающего")


func _fixture(has_wood: bool = true) -> SavedSimulation:
	var game := SaveGameTest.new()._fixture()
	game.behavior.select_first_settler()
	var actor := game.registry.get_character(game.behavior.settler.actor_id)
	var cell := actor.get_cell(MovementSystem.TILE_SIZE)
	actor.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.HYDRATION, 100.0)
	actor.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	actor.inventory.add(FOOD, 5.0)
	game.resources.set_initial_amount(2, 2, WOOD, 0.0)
	game.resources.set_initial_amount(12, 2, WOOD, 0.0)
	if has_wood:
		game.resources.set_initial_amount(cell.x, cell.y, WOOD, 8.0)
	return game


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
