class_name ResourceRegrowthTest
extends RefCounted

const FOOD: int = ResourceData.ResourceType.WILD_FOOD
const WOOD: int = ResourceData.ResourceType.WOOD
const STONE: int = ResourceData.ResourceType.STONE

var passed: int
var failed: int


func run() -> bool:
	print("\n=== WORLD-005: ВОССТАНОВЛЕНИЕ РЕСУРСОВ ===")
	_test_source()
	_test_order()
	_test_npc()
	_test_clocks()
	_test_save()
	_test_intensive_use()
	return failed == 0


func _test_source() -> void:
	var resources := ResourceData.new(2, 1)
	resources.set_initial_amount(0, 0, FOOD, 0.375)
	resources.set_initial_amount(0, 0, STONE, 2.0)
	resources.extract(0, 0, FOOD, 0.375)
	resources.extract(0, 0, STONE, 2.0)
	resources.step_regrowth(8)
	_check(resources.get_amount(0, 0, FOOD) == 0.0, "Истощённый источник ждёт пакетного обновления")
	_check(resources.step_regrowth(9) == 1 and is_equal_approx(resources.get_amount(0, 0, FOOD), 0.003375),
		"Истощённый источник восстанавливается постепенно и дробно")
	for tick in range(19, 1000, 10):
		resources.step_regrowth(tick)
	var expected := PackedFloat32Array([0.375 * 0.999])
	_check(resources.get_amount(0, 0, FOOD) == expected[0], "Дробный прирост вычисляется от исходного состояния")
	resources.step_regrowth(1009)
	_check(resources.get_amount(0, 0, FOOD) == 0.375 and resources.step_regrowth(1019) == 0,
		"Полный запас ограничен максимумом и исключён из индекса")
	resources.regenerate(0, 0, STONE, 1.0)
	resources.regenerate(1, 0, FOOD, 1.0)
	_check(resources.get_amount(0, 0, STONE) == 0.0 and resources.get_amount(1, 0, FOOD) == 0.0,
		"Минералы и клетки без природной ёмкости не восстанавливаются")
	resources.set_initial_amount(0, 0, FOOD, INF)
	resources.regenerate(0, 0, FOOD, NAN)
	_check(resources.extract(0, 0, FOOD, INF) == 0.0 and resources.extract(0, 0, FOOD, -1.0) == 0.0
		and resources.get_amount(0, 0, FOOD) == 0.375, "Некорректные величины не изменяют запасы")


func _test_order() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var people: Array[CharacterData] = game.registry.get_all_characters()
	var first: CharacterData = people[0]
	var second: CharacterData = people[1]
	var cell := Vector2i.ZERO
	first.position = GatherSystem.cell_center(cell)
	second.position = first.position
	game.resources.set_initial_amount(cell.x, cell.y, WOOD, 1.5)
	_step(game, 9)
	for person: CharacterData in [first, second]:
		game.runner.enqueue_command(GatherCommand.new(game.players.get_character_owner(person.id), person.id, cell, WOOD))
	_step(game, GatherSystem.CYCLE_TICKS)
	# Обе очереди уже работают, но результат ещё не зачислен.
	game.resources.extract(cell.x, cell.y, WOOD, 0.5)
	_step(game, 1)
	var received: float = first.inventory.get_amount(WOOD) + second.inventory.get_amount(WOOD)
	_check(received == 1.0 and game.resources.regrowth_totals[WOOD] > 0.0
		and game.resources.get_amount(cell.x, cell.y, WOOD) == game.resources.regrowth_totals[WOOD],
		"На тике 50 восстановление предшествует сбору, два персонажа делят один доступный запас")
	_check(first.inventory.get_amount(WOOD) == received and second.inventory.get_amount(WOOD) == 0.0,
		"Порядок обработки завершений стабилен")


func _test_npc() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var npc: CharacterData = game.registry.get_all_characters()[2]
	var cell: Vector2i = npc.get_cell()
	npc.inventory.remove(FOOD, npc.inventory.get_amount(FOOD))
	game.resources.set_initial_amount(cell.x, cell.y, FOOD, 3.0)
	game.resources.extract(cell.x, cell.y, FOOD, 3.0)
	_step(game, 1)
	_check(game.behavior._jobs.get(npc.id) == null or game.behavior._jobs[npc.id].phase != NpcBehaviorSystem.Phase.GATHER,
		"NPC пропускает источник с нулевым запасом")
	var observed: bool = false
	for tick in range(2500):
		_step(game, 1)
		if npc.inventory.get_amount(FOOD) > 0.0:
			observed = true
			break
	_check(observed, "NPC через обычный поиск собирает восстановившиеся растения")


func _test_clocks() -> void:
	var reference: PackedFloat32Array
	for speed: float in [1.0, 2.0, 5.0]:
		var game: SavedSimulation = SaveGameTest.new()._fixture()
		game.resources.extract(2, 2, WOOD, 0.375)
		game.runner.set_speed(speed)
		game.runner.set_paused(true)
		game.runner.update(40.0)
		_check(game.runner.get_current_tick() == 0 and game.resources.get_amount(2, 2, WOOD) == 0.0,
			"Пауза останавливает восстановление на ×%d" % int(speed))
		game.runner.set_paused(false)
		_step(game, roundi(100.0 / speed))
		if speed == 1.0:
			reference = game.resources.amounts.duplicate()
		_check(game.runner.get_current_tick() == 100 and game.resources.amounts == reference
			and game.resources.get_amount(2, 2, WOOD) > 0.0, "Одинаковый запас после 100 тиков на ×%d" % int(speed))


func _test_save() -> void:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	_step(game, 3)
	game.resources.extract(2, 2, WOOD, 0.375)
	_step(game, 21)
	var temp: String = OS.get_environment("TEMP")
	if temp.is_empty():
		temp = OS.get_environment("TMPDIR")
	if temp.is_empty():
		temp = "user://"
	var path: String = temp.path_join("living-world-regrowth-%d.json" % OS.get_process_id())
	var slot := SaveSlot.new(path)
	var loaded: SavedSimulation = slot.load_game() if slot.save(game) else null
	_check(loaded != null and loaded.resources.amounts == game.resources.amounts
		and loaded.runner.get_current_tick() == 24, "Временный файл сохраняет запасы и игровое время: " + slot.error)
	if loaded != null:
		_step(game, 197)
		_step(loaded, 197)
		_check(game.resources.amounts == loaded.resources.amounts,
			"Загрузка продолжает накопленный прирост без фонового восстановления")
		var codec := SimulationSnapshot.new()
		var legacy: Dictionary = codec.capture(game)
		legacy["schema_version"] = 3
		legacy["resources"].erase("regrowth")
		var migrated: SavedSimulation = codec.restore(legacy)
		var index: int = game.resources.get_resource_index(2, 2, WOOD)
		_check(migrated != null and migrated.resources.amounts == game.resources.amounts
			and migrated.resources.regrowth_bucket(index).has(index),
			"Миграция схемы 3 строит индекс из сохранённых запасов")
	for suffix: String in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _test_intensive_use() -> void:
	var first: Array = _run_intensive_use()
	var second: Array = _run_intensive_use()
	_check(first == second, "Два прогона интенсивного сбора дают одинаковый результат")
	_check(absf(first[0] + first[1] - first[2] - 0.375) < 0.000000001
		and first[0] >= 0.0 and first[0] <= 0.375 and first[1] > 4.0,
		"За 30 игровых минут баланс дробных остатков, сбора и прироста сходится")


func _run_intensive_use() -> Array:
	var resources := ResourceData.new(1, 1)
	var inventory := InventoryData.new()
	resources.set_initial_amount(0, 0, FOOD, 0.375)
	for tick in range(1, 18001):
		resources.step_regrowth(tick)
		if tick % 7 == 0:
			resources.collect_into(Vector2i.ZERO, FOOD, 0.11, inventory)
	return [resources.get_amount(0, 0, FOOD), inventory.get_amount(FOOD), resources.regrowth_totals[FOOD]]


func _step(game: SavedSimulation, count: int) -> void:
	for i in range(count):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", message)
	else:
		failed += 1
		push_error("[FAIL] " + message)
