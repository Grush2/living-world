extends RefCounted

const CraftCommand = preload("res://simulation/commands/craft_command.gd")
const STONE := ResourceData.ResourceType.STONE
var passed: int = 0
var failed: int = 0


func run() -> bool:
	_test_discovery()
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	hero.knows_stone_chopper = true
	var command := CraftCommand.new(game.local_player.id, hero.id)
	_check(not game.commands.execute(command), "Без камня ремесло недоступно")
	hero.inventory.add(STONE, 2.0)
	_check(not game.commands.execute(CraftCommand.new(game.local_player.id + 1, hero.id)),
		"Чужой игрок не может начать ремесло за героя")
	_check(game.commands.execute(command) and not game.commands.execute(command), "Повтор не создаёт второе действие")
	_step(game, 5)
	game.commands.action_queue.cancel(hero.id)
	_step(game, ActionQueueSystem.CRAFT_TICKS)
	_check(hero.inventory.get_amount(STONE) == 2.0 and game.commands.items.item_ids(hero.id).is_empty(),
		"Отмена до завершения не расходует камень и не создаёт рубило")
	game.runner.enqueue_command(command)
	var codec := SimulationSnapshot.new()
	var loaded := codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))
	_check(loaded != null and loaded.runner._pending.size() == 1, "Команда ремесла сохраняется до исполнения")
	if loaded == null:
		return false
	_step(loaded, ActionQueueSystem.CRAFT_TICKS - 1)
	var actor := loaded.registry.get_character(hero.id)
	_check(actor.inventory.get_amount(STONE) == 2.0 and loaded.commands.items.item_ids(hero.id).is_empty(),
		"До последнего тика вход и выход не меняются")
	var mid := codec.capture(loaded)
	var resumed := codec.restore(JSON.parse_string(JSON.stringify(mid)))
	_check(resumed != null, "Ремесло на последнем тике загружается")
	if resumed == null:
		return false
	_step(loaded, 1)
	_step(resumed, 1)
	var ids := resumed.commands.items.item_ids(hero.id)
	var resumed_hero := resumed.registry.get_character(hero.id)
	_check(resumed_hero.inventory.get_amount(STONE) == 1.0 and ids.size() == 1
		and ids == loaded.commands.items.item_ids(hero.id), "Завершение один раз списывает камень и создаёт тот же экземпляр после загрузки")
	if ids.size() != 1:
		return false
	var product := resumed.commands.items.get_item(ids[0])
	_check(product.owner_id == hero.id and product.quality == ActionQueueSystem.CHOPPER_QUALITY
		and product.condition == 100 and product.quality == loaded.commands.items.get_item(ids[0]).quality,
		"Качество воспроизводимо, новое рубило принадлежит герою")
	_step(resumed, ActionQueueSystem.CRAFT_TICKS)
	_check(resumed.commands.items.item_ids(hero.id) == ids and resumed_hero.inventory.get_amount(STONE) == 1.0,
		"Дополнительные тики не повторяют завершение")
	var bad := mid.duplicate(true)
	for record: Dictionary in bad["runtime"]["queues"]:
		if record["actor"] == str(hero.id):
			record["craft_ticks_left"] = ActionQueueSystem.CRAFT_TICKS + 1
	_check(codec.restore(bad) == null, "Недопустимый таймер сохранения отклоняется")
	_check(resumed.commands.execute(command), "Можно начать следующий цикл")
	resumed_hero.inventory.remove(STONE, 1.0)
	_step(resumed, ActionQueueSystem.CRAFT_TICKS)
	_check(resumed.commands.items.item_ids(hero.id) == ids and resumed_hero.inventory.get_amount(STONE) == 0.0,
		"Выбывшее к завершению сырьё не создаёт бесплатный предмет")
	return failed == 0


func _test_discovery() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var other := game.players.get_controlled_character(game.local_player.id + 1)
	var normal := CraftCommand.new(game.local_player.id, hero.id)
	var probe := CraftCommand.new(game.local_player.id, hero.id, true)
	_check(not hero.knows_stone_chopper and not game.commands.execute(probe), "Новому персонажу для пробы нужен камень")
	hero.inventory.add(STONE, 2.0)
	_check(not game.commands.execute(normal), "Закрытый рецепт нельзя вызвать напрямую")
	_check(game.commands.execute(probe), "Проба доступна без знания рецепта")
	_step(game, 4)
	game.commands.action_queue.cancel(hero.id)
	_check(not hero.knows_stone_chopper and hero.inventory.get_amount(STONE) == 2.0,
		"Отмена пробы сохраняет камень и закрытый рецепт")
	game.runner.enqueue_command(probe)
	var codec := SimulationSnapshot.new()
	var waiting := codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))
	_check(waiting != null, "Ожидающая команда пробы загружается")
	if waiting == null:
		return
	_step(waiting, ActionQueueSystem.CRAFT_TICKS - 1)
	var mid := codec.capture(waiting)
	var resumed := codec.restore(JSON.parse_string(JSON.stringify(mid)))
	_check(resumed != null and not resumed.registry.get_character(hero.id).knows_stone_chopper,
		"Загрузка пробы до завершения не открывает рецепт")
	if resumed == null:
		return
	_step(resumed, 1)
	var actor := resumed.registry.get_character(hero.id)
	_check(actor.knows_stone_chopper and not resumed.registry.get_character(other.id).knows_stone_chopper
		and actor.inventory.get_amount(STONE) == 1.0 and resumed.commands.items.item_ids(hero.id).size() == 1,
		"Первое рубило открывает рецепт только исполнителю и стоит один камень")
	_check(not resumed.commands.execute(probe) and resumed.commands.execute(normal),
		"Повтор пробы недоступен, обычное изготовление открыто")
	_step(resumed, ActionQueueSystem.CRAFT_TICKS)
	var finished := codec.restore(JSON.parse_string(JSON.stringify(codec.capture(resumed))))
	_check(finished != null and finished.registry.get_character(hero.id).knows_stone_chopper
		and finished.commands.items.item_ids(hero.id).size() == 2 and actor.inventory.get_amount(STONE) == 0.0,
		"Открытый рецепт сохраняется, вторая работа расходует отдельный камень")
	var legacy := mid.duplicate(true)
	legacy["schema_version"] = 7
	var migrated := codec.restore(legacy)
	if migrated != null:
		_step(migrated, 1)
	_check(migrated != null and migrated.registry.get_character(hero.id).knows_stone_chopper
		and migrated.commands.items.item_ids(hero.id).size() == 1, "Незавершённое изготовление схемы 7 доходит до результата")


func _step(game: SavedSimulation, ticks: int) -> void:
	for index in range(ticks):
		game.runner.update(SimulationCore.TICK_INTERVAL)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] " + label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
