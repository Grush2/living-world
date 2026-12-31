extends RefCounted

const Build = preload("res://simulation/commands/build_command.gd")
const Construction = preload("res://simulation/world/construction_system.gd")
const BUNDLE := InventoryData.PREPARED_BRANCHES
var passed: int = 0
var failed: int = 0


func run() -> bool:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	var cell := Vector2i(12, 1)
	var center := GatherSystem.cell_center(cell + Vector2i.DOWN)
	var place := Build.new(player, hero.id, Build.Action.PLACE, cell)
	var work := Build.new(player, hero.id, Build.Action.WORK, cell)
	var construction := game.commands.action_queue.construction
	_check(not game.commands.execute(Build.new(player + 1, hero.id, Build.Action.PLACE, cell)),
		"Чужой игрок не может размечать площадку за героя")
	var water := Vector2i(2, 1)
	game.world.terrain[game.world.get_index(water.x, water.y)] = WorldData.Terrain.DEEP_WATER
	_check(not game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, water)),
		"На воде нельзя разместить шалаш")
	game.world.terrain[game.world.get_index(water.x, water.y)] = WorldData.Terrain.PLAINS
	_check(game.commands.execute(place) and not game.commands.execute(place) and construction.sites.size() == 1,
		"Повтор размещения в той же клетке отклоняется")
	_check(not game.commands.execute(work), "Без связок пустая стройка не начинается")
	hero.inventory.add(BUNDLE, 1.0)
	_check(game.commands.execute(work) and game.movement.is_moving(hero.id)
		and hero.inventory.get_amount(BUNDLE) == 1.0 and construction.sites[cell].bundles == 0,
		"Дальняя команда запускает маршрут без удалённого списания")
	var codec := SimulationSnapshot.new()
	var loaded := _roundtrip(codec, game)
	_check(loaded != null, "Подход к стройке загружается: " + codec.error)
	if loaded == null:
		return false
	var resumed := loaded.registry.get_character(hero.id)
	var sites := loaded.commands.action_queue.construction.sites
	_arrive(loaded, hero.id, cell + Vector2i.DOWN)
	_check(resumed.position == center and resumed.inventory.get_amount(BUNDLE) == 0.0
		and sites[cell].bundles == 1 and sites[cell].labor == 0,
		"Неполная доставка остаётся на площадке, труд ждёт недостающие связки")
	resumed.inventory.add(BUNDLE, 5.0)
	loaded.runner.enqueue_command(work)
	var pending := _roundtrip(codec, loaded)
	_check(pending != null and pending.runner._pending.size() == 1, "Команда строительства в очереди сохраняется")
	if pending == null:
		return false
	var worker := pending.registry.get_character(hero.id)
	var unfinished := pending.commands.action_queue.construction.sites[cell]
	_step(pending, 17)
	pending.commands.action_queue.cancel(worker.id)
	_step(pending, 3)
	_check(unfinished.bundles == 3 and unfinished.labor == 17 and worker.inventory.get_amount(BUNDLE) == 3.0,
		"Отмена оставляет материалы и выполненный труд, лишние связки не списываются")
	_check(pending.commands.execute(work), "Стройку можно продолжить")
	_step(pending, 5)
	var final_game := _roundtrip(codec, pending)
	_check(final_game != null, "Сохраняются незавершённый шалаш и активная работа")
	if final_game == null:
		return false
	_step(final_game, Construction.LABOR_TICKS)
	var completed := final_game.commands.action_queue.construction.sites[cell]
	var final_hero := final_game.registry.get_character(hero.id)
	_check(completed.is_complete() and completed.bundles == 3 and final_hero.inventory.get_amount(BUNDLE) == 3.0
		and not final_game.commands.execute(work), "Продолжение после загрузки завершает шалаш без повторной оплаты")
	var bad := codec.capture(final_game)
	bad["construction_sites"].append(bad["construction_sites"][0].duplicate())
	_check(codec.restore(bad) == null, "Дубликат площадки в сохранении отклонён")
	var legacy := codec.capture(game)
	legacy["schema_version"] = 10
	legacy["runtime"]["queues"].clear()
	legacy.erase("construction_sites")
	var old := codec.restore(legacy)
	_check(old != null and old.commands.action_queue.construction.sites.is_empty(), "Старые сохранения открываются без новых построек")
	_test_blocked_approach()
	_test_shared_site()
	_test_removal()
	return failed == 0


func _test_removal() -> void:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	var place := Build.new(player, hero.id, Build.Action.PLACE, cell)
	var work := Build.new(player, hero.id, Build.Action.WORK, cell)
	var remove := Build.new(player, hero.id, Build.Action.REMOVE, cell)
	hero.inventory.add(BUNDLE, 3.0)
	var started := game.commands.execute(place) and game.commands.execute(work)
	_step(game, 15)
	_check(started and not game.commands.execute(Build.new(player + 1, hero.id, Build.Action.REMOVE, cell)),
		"Чужой игрок не может отправить команду удаления от имени героя")
	game.runner.enqueue_command(remove)
	var codec := SimulationSnapshot.new()
	var loaded := _roundtrip(codec, game)
	_check(loaded != null, "Ожидающее удаление и недостроенная площадка загружаются")
	if loaded == null:
		return
	_step(loaded, 1)
	var restored_hero := loaded.registry.get_character(hero.id)
	_check(not loaded.commands.action_queue.construction.sites.has(cell)
		and loaded.commands.action_queue.get_action_count(hero.id) == 0
		and restored_hero.inventory.get_amount(BUNDLE) == 0.0,
		"Удаление освобождает клетку, отменяет труд и не возвращает вложения")
	_check(not loaded.commands.execute(remove) and loaded.commands.execute(place),
		"Повтор удаления отклоняется, освобождённая клетка снова доступна")
	var saved := _roundtrip(codec, loaded)
	_check(saved != null and saved.commands.action_queue.construction.sites[cell].labor == 0
		and saved.commands.action_queue.construction.sites[cell].bundles == 0,
		"Новая площадка не наследует состояние удалённого шалаша")


func _test_shared_site() -> void:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	var helper := game.players.get_controlled_character(player + 1)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	helper.position = hero.position
	hero.inventory.add(BUNDLE, 3.0)
	helper.inventory.add(BUNDLE, 3.0)
	_check(game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, cell))
		and game.commands.execute(Build.new(player, hero.id, Build.Action.WORK, cell))
		and game.commands.execute(Build.new(player + 1, helper.id, Build.Action.WORK, cell)),
		"Два исполнителя могут подать команды работы на одной площадке")
	_step(game, Construction.LABOR_TICKS)
	var site := game.commands.action_queue.construction.sites[cell]
	_check(site.is_complete() and site.bundles == 3 and site.labor == Construction.LABOR_TICKS
		and hero.inventory.get_amount(BUNDLE) + helper.inventory.get_amount(BUNDLE) == 3.0,
		"Одновременный вклад не превышает потребность в материалах и труде")


func _test_blocked_approach() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var cell := Vector2i(12, 1)
	var player := game.local_player.id
	hero.inventory.add(BUNDLE, 3.0)
	var placed := game.commands.execute(Build.new(player, hero.id, Build.Action.PLACE, cell))
	for y in range(game.world.height):
		game.movement.navigation._grid.set_point_solid(Vector2i(7, y), true)
	_check(placed and not game.commands.execute(Build.new(player, hero.id, Build.Action.WORK, cell))
		and hero.inventory.get_amount(BUNDLE) == 3.0, "После разметки путь проверяется заново перед доставкой")


func _arrive(game: SavedSimulation, id: int, cell: Vector2i) -> void:
	for index in range(160):
		_step(game, 1)
		if game.registry.get_character(id).position == GatherSystem.cell_center(cell):
			return


func _step(game: SavedSimulation, ticks: int) -> void:
	for index in range(ticks):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _roundtrip(codec: SimulationSnapshot, game: SavedSimulation) -> SavedSimulation:
	return codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] " + label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
