class_name WaterSurvivalTest
extends RefCounted

const WATER: int = CharacterNeeds.Need.HYDRATION
const FRESH := Vector2i(5, 1)
const SALT := Vector2i(0, 7)
const SEALED := Vector2i(13, 13)

var passed: int
var failed: int


func run() -> bool:
	print("\n=== SURV-002: ВОДА И УТОЛЕНИЕ ЖАЖДЫ ===")
	_test_classification()
	_test_hero()
	_test_queue_and_rejections()
	_test_npc_and_utility()
	_test_speeds()
	_test_saves()
	return failed == 0


func _test_classification() -> void:
	var game: SavedSimulation = _fixture()
	_check(game.world.get_water_type(FRESH) == WorldData.WaterType.FRESH
		and game.world.get_water_type(SALT) == WorldData.WaterType.SALT
		and game.world.get_water_type(SALT + Vector2i.RIGHT) == WorldData.WaterType.SALT,
		"Глубокое озеро пресное, мелководье на краю солёное, глубина не разделяет связную воду")
	for seed_value: int in [0, 42, 12345, 981518787, 2147483647]:
		var first: WorldData = WorldGenerator.new().generate(128, 128, seed_value)
		var second: WorldData = WorldGenerator.new().generate(128, 128, seed_value)
		_check(first.water_types == second.water_types, "Вода воспроизводится для seed %d" % seed_value)
		var resources: ResourceData = ResourceGenerator.new().generate(first)
		var registry := CharacterRegistry.new()
		var group: Array[CharacterData] = CharacterGenerator.new(seed_value ^ 86420).generate_starting_group(
			registry, first, resources, 8)
		var reachable: bool = group.size() == 8 and WaterMap.ensure_starting_water(first, resources, group)
		var water := DrinkSystem.new(PathMovementSystem.new(first, registry))
		for actor in group:
			var shore: Vector2i = water.nearest_shore(actor.position)
			reachable = reachable and water.valid_shore(water.source_for_shore(shore), shore)
		_check(reachable, "У стартовой группы есть доступная вода для seed %d" % seed_value)


func _test_hero() -> void:
	var game: SavedSimulation = _fixture()
	var hero: CharacterData = _hero(game)
	_send(game, FRESH)
	_step(game, 1)
	var action: CharacterAction = _drink(game)
	_check(action != null and action.phase == CharacterAction.Phase.TRAVEL, "Герой начинает с подхода к берегу")
	if not _wait_for_drinking(game, hero):
		return
	var shore: Vector2i = hero.get_cell(MovementSystem.TILE_SIZE)
	_check(game.commands.action_queue.drinking.valid_shore(FRESH, shore) and not game.world.is_water(shore.x, shore.y)
		and not game.movement.is_moving(hero.id), "Герой остановился на суше у воды")
	_check(game.commands.action_queue.get_activity_text(hero.id).begins_with("Пьёт воду"),
		"HUD и инспектор получают прогресс питья из очереди")
	game.runner.set_paused(true)
	var paused: String = _snapshot(game)
	game.runner.update(5.0)
	_check(_snapshot(game) == paused, "Пауза замораживает начатое питьё и потребности")
	game.runner.set_paused(false)
	_step(game, 19)
	_check(_drink(game) != null and hero.needs.get_value(WATER) < 20.0, "До завершения 20 тиков вода не восстанавливается")
	var before: float = hero.needs.get_value(WATER)
	_step(game, 1)
	_check(_drink(game) != null and absf(hero.needs.get_value(WATER) - before - 35.0) < 0.3,
		"Первая порция восстанавливает 35 пунктов и питьё продолжается")
	_step(game, 40)
	_check(_drink(game) == null and hero.needs.get_value(WATER) == 100.0,
		"Питьё завершается при 100%")
	hero.needs.set_value(WATER, 98.0)
	_send(game, FRESH)
	_step(game, 21)
	_check(hero.needs.get_value(WATER) == 100.0, "Восстановление ограничено 100")


func _test_queue_and_rejections() -> void:
	var game: SavedSimulation = _fixture()
	var hero: CharacterData = _hero(game)
	var actions: ActionQueueSystem = game.commands.action_queue
	var results: Array[Array] = []
	SaveGameTest.new()._record_results(game, results)
	_move(game, Vector2i(2, 1))
	_send(game, SALT)
	_send(game, SEALED)
	_send(game, FRESH, false, game.registry.get_all_characters()[1].id)
	_step(game, 1)
	_check(results.size() == 4 and results[0][2] and not results[1][2]
		and "Солёная" in results[1][3] and not results[2][2] and "маршрута" in results[2][3]
		and not results[3][2] and game.movement.get_target(hero.id) == GatherSystem.cell_center(Vector2i(2, 1)),
		"Солёная вода, непроходимый берег и чужой персонаж отклоняются без очистки маршрута")
	_send(game, FRESH, true)
	game.runner.enqueue_command(RecoveryCommand.new(game.local_player.id, hero.id, CharacterAction.ActionType.REST, true))
	_step(game, 1)
	_check(actions.get_action_count(hero.id) == 3, "Движение, питьё и отдых образуют общую очередь")
	_check_roundtrip(game, "Снимок сохраняет питьё в смешанной очереди")
	if not _wait_for_drinking(game, hero):
		return
	hero.needs.set_value(WATER, 98.0)
	_step(game, 20)
	_check(_drink(game) != null and _drink(game).action_type == CharacterAction.ActionType.REST,
		"После питья запускается следующий отдых")
	hero.needs.set_value(WATER, 20.0)
	_send(game, FRESH)
	_step(game, 10)
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, hero.id, hero.position, MovementCommand.CommandType.STOP))
	_step(game, 25)
	_check(actions.get_action_count(hero.id) == 0 and hero.needs.get_value(WATER) < 20.0,
		"Отмена S прекращает питьё без восстановления")
	_send(game, FRESH)
	_step(game, 1)
	game.players.release_character(game.local_player.id)
	_check(_drink(game) == null, "При смене управления прежнее питьё очищается")
	game.players.assign_character(game.local_player.id, hero.id)
	_send(game, FRESH)
	_step(game, 1)
	hero.die()
	_step(game, 25)
	_check(_drink(game) == null and hero.activity == CharacterData.Activity.DEAD
		and hero.needs.get_value(WATER) <= 20.0, "Смерть отменяет питьё")


func _test_npc_and_utility() -> void:
	var game: SavedSimulation = _fixture()
	var hero: CharacterData = _hero(game)
	var npc: CharacterData = game.registry.get_all_characters()[2]
	npc.needs.set_value(WATER, 5.0)
	npc.needs.set_value(CharacterNeeds.Need.SATIETY, 100.0)
	npc.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	var found: bool = _wait_for_drinking(game, npc)
	_check_roundtrip(game, "Снимок сохраняет автономное питьё NPC")
	_step(game, 20)
	_check(found and npc.needs.get_value(WATER) > 30.0, "NPC находит берег и пьёт через реальную симуляцию")
	_check(hero.needs.get_value(WATER) < 20.0 and _drink(game) == null,
		"Герой не начинает пить автоматически")
	var needs := CharacterNeeds.new()
	needs.set_value(WATER, 55.0)
	needs.set_value(CharacterNeeds.Need.SATIETY, 20.0)
	needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	_check(NpcUtilityAI.choose_action(needs, 0.0, true, true, false, true) == NpcUtilityAI.Action.FORAGE,
		"Более сильный голод выигрывает у жажды")
	needs.set_value(CharacterNeeds.Need.ENERGY, 5.0)
	_check(NpcUtilityAI.choose_action(needs, 0.0, true, true, false, true) == NpcUtilityAI.Action.REST,
		"Сильная усталость выигрывает у голода и жажды")
	game = _fixture()
	npc = game.registry.get_all_characters()[2]
	npc.needs.set_value(WATER, 1.0)
	npc.needs.set_value(CharacterNeeds.Need.SATIETY, 40.0)
	npc.needs.set_value(CharacterNeeds.Need.ENERGY, 100.0)
	npc.inventory.add(NpcBehaviorSystem.FOOD, 1.0)
	var cached := game.commands.action_queue.drinking.nearest_shore(npc.position)
	_check(cached != WaterMap.INVALID_CELL, "NPC видит берег в индексе")
	if cached != WaterMap.INVALID_CELL:
		game.movement.navigation._grid.set_point_solid(cached, true)
		_step(game, 1)
		_check(npc.activity == CharacterData.Activity.EATING and not game.movement.is_moving(npc.id),
			"Отказ маршрута к воде оставляет доступную еду в выборе NPC")
		var retry: float = game.behavior._water_retry_at.get(npc.id, 0.0)
		_check(retry > game.behavior._time, "Повторный поиск отказавшего маршрута отложен")
		_check_roundtrip(game, "Пауза повторного поиска воды сохраняется при загрузке")


func _test_speeds() -> void:
	var baseline: String
	for speed: float in [1.0, 2.0, 5.0]:
		var game: SavedSimulation = _fixture()
		game.runner.set_speed(speed)
		game.runner.set_paused(true)
		_send(game, FRESH)
		game.runner.update(3.0)
		_check(game.runner.get_current_tick() == 0 and _drink(game) == null, "Команда воды ждёт снятия паузы")
		game.runner.set_paused(false)
		for step in range(roundi(100.0 / speed)):
			game.runner.update(SimulationCore.TICK_INTERVAL)
		game.runner.set_speed(1.0)
		var snapshot: Dictionary = SimulationSnapshot.new().capture(game)
		var accumulator: float = snapshot["runtime"]["clock"]["accumulator"]
		snapshot["runtime"]["clock"]["accumulator"] = snappedf(accumulator, SimulationCore.TICK_ROUNDING_TOLERANCE)
		var actual: String = JSON.stringify(snapshot, "", true, true)
		if speed == 1.0:
			baseline = actual
		_check(game.runner.get_current_tick() == 100 and _hero(game).needs.get_value(WATER) > 40.0
			and actual == baseline, "Одинаковые тики дают одинаковое состояние на ×%d" % int(speed))


func _test_saves() -> void:
	var game: SavedSimulation = _fixture()
	var codec := SimulationSnapshot.new()
	var old: Dictionary = codec.capture(game)
	old["schema_version"] = 2
	old["world"].erase("water_types")
	var migrated: SavedSimulation = codec.restore(old)
	_check(migrated != null and migrated.world.water_types == game.world.water_types,
		"Схема 2 классифицирует сохранённый рельеф при загрузке")
	_send(game, FRESH)
	_check_roundtrip(game, "Снимок сохраняет входящую команду питья")
	_step(game, 1)
	_check_roundtrip(game, "Снимок сохраняет незавершённый подход к берегу")
	if not _wait_for_drinking(game, _hero(game)):
		return
	_step(game, 8)
	var path: String = OS.get_environment("TEMP").path_join("living-world-water-test-%d.json" % OS.get_process_id())
	var slot := SaveSlot.new(path)
	var saved: bool = slot.save(game)
	var loaded: SavedSimulation = slot.load_game() if saved else null
	_check(loaded != null and _snapshot(loaded) == _snapshot(game),
		"Отдельный тестовый файл сохраняет тип воды и прогресс питья: " + slot.error)
	if loaded != null:
		_step(game, 52)
		_step(loaded, 52)
		_check(_snapshot(loaded) == _snapshot(game) and _hero(loaded).needs.get_value(WATER) > 99.0
			and _drink(loaded) == null, "Питьё до полного восстановления после загрузки совпадает с непрерывным")
	for suffix: String in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _check_roundtrip(game: SavedSimulation, message: String) -> void:
	var codec := SimulationSnapshot.new()
	var before: String = _snapshot(game)
	var result: SavedSimulation = codec.restore(codec.capture(game))
	_check(result != null and _snapshot(result) == before, message + " " + codec.error)


func _fixture() -> SavedSimulation:
	var game: SavedSimulation = SaveGameTest.new()._fixture()
	for water: Vector2i in [FRESH, SALT, SALT + Vector2i.RIGHT, SEALED]:
		game.world.terrain[game.world.get_index(water.x, water.y)] = (
			WorldData.Terrain.SHALLOW_WATER if water == SALT else WorldData.Terrain.DEEP_WATER)
	for direction in WaterMap.DIRECTIONS:
		var barrier: Vector2i = SEALED + direction
		game.world.terrain[game.world.get_index(barrier.x, barrier.y)] = WorldData.Terrain.HIGH_MOUNTAINS
	WaterMap.classify(game.world)
	game.movement = PathMovementSystem.new(game.world, game.registry)
	game.commands = CommandProcessor.new(game.players, game.movement, game.resources)
	game.needs = NeedsSystem.new(game.registry, game.movement, game.world.world_seed)
	game.behavior = NpcBehaviorSystem.new(game.world, game.resources, game.registry, game.players,
		game.movement, game.commands.action_queue, game.world.world_seed)
	game.runner = SimulationRunner.new(game.commands, game.needs, game.behavior)
	_hero(game).needs.set_value(WATER, 20.0)
	return game


func _hero(game: SavedSimulation) -> CharacterData:
	return game.registry.get_all_characters()[0]


func _drink(game: SavedSimulation) -> CharacterAction:
	return game.commands.action_queue.get_recovery_action(_hero(game).id)


func _send(game: SavedSimulation, cell: Vector2i, append: bool = false, actor_id: int = -1) -> void:
	game.runner.enqueue_command(DrinkCommand.new(game.local_player.id,
		_hero(game).id if actor_id == -1 else actor_id, cell, append))


func _move(game: SavedSimulation, target: Vector2i) -> void:
	game.runner.enqueue_command(MovementCommand.new(game.local_player.id, _hero(game).id, GatherSystem.cell_center(target)))


func _step(game: SavedSimulation, count: int) -> void:
	for i in range(count):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _wait_for_drinking(game: SavedSimulation, actor: CharacterData) -> bool:
	for i in range(150):
		var action: CharacterAction = game.commands.action_queue.get_recovery_action(actor.id)
		if action != null and action.action_type == CharacterAction.ActionType.DRINK and action.phase == CharacterAction.Phase.RECOVER:
			return true
		_step(game, 1)
	_check(false, "Персонаж должен начать пить")
	return false


func _snapshot(game: SavedSimulation) -> String:
	return JSON.stringify(SimulationSnapshot.new().capture(game), "", true, true)


func _check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", message)
	else:
		failed += 1
		push_error("[FAIL] " + message)
