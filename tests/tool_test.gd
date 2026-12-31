extends RefCounted

const Prepare = preload("res://simulation/commands/prepare_branches_command.gd")
const Craft = preload("res://simulation/commands/craft_command.gd")
const Items = preload("res://simulation/characters/item_system.gd")
const ItemOrder = preload("res://simulation/commands/item_command.gd")
const WOOD := ResourceData.ResourceType.WOOD
const STONE := ResourceData.ResourceType.STONE
const BUNDLE := InventoryData.PREPARED_BRANCHES
var passed: int = 0
var failed: int = 0


func run() -> bool:
	var game := SaveGameTest.new()._fixture()
	var player := game.local_player.id
	var hero := game.players.get_controlled_character(player)
	var hand := Prepare.new(player, hero.id, false)
	var tool := Prepare.new(player, hero.id, true)
	_check(not game.commands.execute(hand) and not game.commands.execute(Prepare.new(player + 1, hero.id, false)),
		"Без сырья и прав на персонажа работа не начинается")
	hero.inventory.add(WOOD, 2.0)
	_check(not game.commands.execute(tool), "Инструментальный способ требует рубило в руке")
	var id := game.commands.items.create_stone_chopper(hero, 50)
	game.commands.items.apply(hero, id, Items.Action.EQUIP)
	game.runner.enqueue_command(tool)
	var codec := SimulationSnapshot.new()
	var waiting := _roundtrip(codec, game)
	_check(waiting != null and waiting.runner._pending.size() == 1, "Команда подготовки сохраняется до тика")
	if waiting == null:
		return false
	_step(waiting, ActionQueueSystem.CHOPPER_BRANCH_TICKS - 1)
	var resumed := _roundtrip(codec, waiting)
	_check(resumed != null and resumed.registry.get_character(hero.id).inventory.get_amount(WOOD) == 2.0,
		"Загрузка посреди работы сохраняет сырьё и таймер")
	if resumed == null:
		return false
	_step(resumed, 1)
	var actor := resumed.registry.get_character(hero.id)
	_check(actor.inventory.get_amount(BUNDLE) == 1.0 and actor.inventory.get_amount(WOOD) == 1.0,
		"Рубило даёт одну связку на двадцатом тике после загрузки без дублирования")
	_check(resumed.commands.execute(tool) and not resumed.commands.execute(tool), "Повтор не запускает параллельную обработку")
	resumed.commands.items.apply(actor, id, Items.Action.UNEQUIP)
	_step(resumed, 1)
	_check(actor.inventory.get_amount(WOOD) == 1.0 and actor.inventory.get_amount(BUNDLE) == 1.0,
		"Снятие рубила останавливает работу с сохранением материала")
	_check(resumed.commands.execute(hand), "Ручной способ остаётся доступен")
	resumed.commands.action_queue.cancel(actor.id)
	_step(resumed, ActionQueueSystem.MANUAL_BRANCH_TICKS)
	_check(actor.inventory.get_amount(WOOD) == 1.0 and actor.inventory.get_amount(BUNDLE) == 1.0,
		"Отмена ручной работы сохраняет обе позиции инвентаря")
	var receiver := resumed.players.get_controlled_character(player + 1)
	receiver.position = actor.position
	var transfer := ItemOrder.new(player, actor.id, -1, Items.Action.TRANSFER, receiver.id)
	transfer.resource_type = BUNDLE
	transfer.amount = 1.0
	resumed.runner.enqueue_command(transfer)
	var loaded := _roundtrip(codec, resumed)
	_check(loaded != null, "Готовая связка и ожидающая передача загружаются")
	if loaded != null:
		_step(loaded, 1)
		_check(loaded.registry.get_character(actor.id).inventory.get_amount(BUNDLE) == 0.0
			and loaded.registry.get_character(receiver.id).inventory.get_amount(BUNDLE) == 1.0,
			"Подготовленная связка переносится из одного инвентаря в другой")
	_test_comparison()
	return failed == 0


func _test_comparison() -> void:
	var base := SaveGameTest.new()._fixture()
	var hero := base.players.get_controlled_character(base.local_player.id)
	var cell := hero.get_cell(MovementSystem.TILE_SIZE)
	hero.inventory.add(WOOD, 3.0)
	base.resources.set_initial_amount(cell.x, cell.y, STONE, 1.0)
	var codec := SimulationSnapshot.new()
	var snapshot := codec.capture(base)
	var hand := codec.restore(snapshot)
	var tool := codec.restore(snapshot)
	_check(hand != null and tool != null, "Обе ветки начинаются из одного снимка")
	if hand == null or tool == null:
		return
	var actor := tool.registry.get_character(hero.id)
	tool.runner.enqueue_command(GatherCommand.new(tool.local_player.id, actor.id, cell, STONE))
	var elapsed := 0
	while actor.inventory.get_amount(STONE) < 1.0 and elapsed < 50:
		_step(tool, 1)
		elapsed += 1
	_check(elapsed <= 50 and actor.inventory.get_amount(STONE) == 1.0
		and tool.commands.execute(Craft.new(tool.local_player.id, actor.id, true)), "Ветка рубила сначала собирает камень и открывает рецепт")
	_step(tool, ActionQueueSystem.CRAFT_TICKS)
	elapsed += ActionQueueSystem.CRAFT_TICKS
	var ids := tool.commands.items.item_ids(actor.id)
	if ids.size() != 1:
		_check(false, "Изготовлено одно рубило")
		return
	tool.commands.items.apply(actor, ids[0], Items.Action.EQUIP)
	var manual_ticks := 0
	var tool_ticks := elapsed
	for count in range(1, 4):
		var manual_actor := hand.registry.get_character(hero.id)
		var accepted := hand.commands.execute(Prepare.new(hand.local_player.id, hero.id, false))
		accepted = tool.commands.execute(Prepare.new(tool.local_player.id, hero.id, true)) and accepted
		var manual_cost := manual_actor.work_ticks(&"craft", ActionQueueSystem.MANUAL_BRANCH_TICKS)
		var tool_cost := actor.work_ticks(&"craft", ActionQueueSystem.CHOPPER_BRANCH_TICKS)
		_step(hand, manual_cost)
		_step(tool, tool_cost)
		manual_ticks += manual_cost
		tool_ticks += tool_cost
		print("TOOL-001 comparison: %d bundle(s), manual %d ticks, chopper %d ticks" % [count, manual_ticks, tool_ticks])
		_check(accepted and manual_actor.inventory.get_amount(BUNDLE) == count and actor.inventory.get_amount(BUNDLE) == count
			and manual_actor.inventory.get_amount(WOOD) == actor.inventory.get_amount(WOOD)
			and tool.commands.items.get_item(ids[0]).condition == 100 - 4 * count
			and (manual_ticks < tool_ticks if count <= 2 else tool_ticks < manual_ticks),
			"Сопоставлены время и одинаковый выход для %d связок" % count)


func _roundtrip(codec: SimulationSnapshot, game: SavedSimulation) -> SavedSimulation:
	return codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))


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
