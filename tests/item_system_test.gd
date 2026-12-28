extends RefCounted

const ItemSystem = preload("res://simulation/characters/item_system.gd")
const ItemCommand = preload("res://simulation/commands/item_command.gd")

var passed: int = 0
var failed: int = 0


func run() -> bool:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var other := game.players.get_controlled_character(game.local_player.id + 1)
	var system := game.commands.items
	system.next_id = 9007199254741999
	var id := system.create_stone_chopper(hero, 63, 87)
	var spare := system.create_stone_chopper(hero, 50)
	_check(id > 0 and spare > id and system.item_ids(hero.id) == [id, spare], "Рубила получают разные идентификаторы")
	_check(_send(game, game.local_player.id, hero.id, id, ItemSystem.Action.EQUIP)
		and system.equipped_id(hero.id) == id and system.get_item(id).owner_id == hero.id,
		"Рука ссылается на тот же экземпляр, что инвентарь")
	_check(_send(game, game.local_player.id, hero.id, id, ItemSystem.Action.UNEQUIP)
		and system.equipped_id(hero.id) == -1 and system.item_ids(hero.id).has(id), "Снятие оставляет рубило у владельца")
	_send(game, game.local_player.id, hero.id, id, ItemSystem.Action.EQUIP)
	_check(not _send(game, game.local_player.id + 1, hero.id, id, ItemSystem.Action.TRANSFER, other.id)
		and not _send(game, game.local_player.id + 1, other.id, id, ItemSystem.Action.EQUIP),
		"Команды за чужого персонажа и с чужим рубилом отклоняются")
	other.position = hero.position + Vector2(2.0 * MovementSystem.TILE_SIZE, 0)
	_check(not system.apply(hero, id, ItemSystem.Action.TRANSFER, other).is_empty()
		and system.equipped_id(hero.id) == id, "Неудачная передача на расстоянии сохраняет предмет и хват")
	other.position = hero.position + Vector2.ONE
	game.runner.enqueue_command(ItemCommand.new(game.local_player.id, hero.id, id, ItemSystem.Action.TRANSFER, other.id))
	var codec := SimulationSnapshot.new()
	var snapshot := codec.capture(game)
	var restored := codec.restore(JSON.parse_string(JSON.stringify(snapshot)))
	_check(restored != null, "Предметы и ожидающая передача загружаются: " + codec.error)
	if restored == null:
		return false
	_check(restored.commands.items.equipped_id(hero.id) == id and restored.commands.items.next_id == spare + 1,
		"Сохранение восстанавливает экипировку и следующий идентификатор")
	game.runner.update(SimulationCore.TICK_INTERVAL)
	restored.runner.update(SimulationCore.TICK_INTERVAL)
	var after := restored.commands.items
	var item := after.get_item(id)
	_check(after.item_ids(hero.id) == [spare] and after.item_ids(other.id) == [id] and after.equipped_id(hero.id) == -1,
		"Передача снимает рубило с руки и оставляет ровно одного владельца")
	_check(not _send(restored, game.local_player.id, hero.id, id, ItemSystem.Action.TRANSFER, other.id),
		"Повтор передачи после смены владельца отклоняется")
	_check(item.id == id and item.quality == 63 and item.condition == 87
		and item.owner_id == system.get_item(id).owner_id, "Загрузка сохраняет идентичность, качество и состояние рубила")
	_check(_send(restored, game.local_player.id + 1, other.id, id, ItemSystem.Action.EQUIP)
		and after.equipped_id(other.id) == id, "Получатель может взять переданное рубило")
	var corrupt := snapshot.duplicate(true)
	corrupt["items"]["records"].append(corrupt["items"]["records"][0].duplicate())
	_check(codec.restore(corrupt) == null, "Дубликат экземпляра в сохранении отклонён")
	corrupt = snapshot.duplicate(true)
	corrupt["items"]["records"][1]["equipped"] = true
	_check(codec.restore(corrupt) == null, "Два предмета в одной руке отклонены")
	corrupt = snapshot.duplicate(true)
	corrupt["items"]["records"][0]["owner"] = "9999"
	_check(codec.restore(corrupt) == null, "Владелец должен существовать")
	var legacy := snapshot.duplicate(true)
	legacy["schema_version"] = 4
	legacy.erase("items")
	legacy["runtime"]["commands"].clear()
	var old := codec.restore(legacy)
	_check(old != null and old.commands.items.item_ids(hero.id).is_empty()
		and old.registry.get_character(hero.id).inventory.get_contents() == hero.inventory.get_contents(),
		"Старое сохранение загружается с прежним сырьём и без экземпляров")
	_test_transfer_approach()
	return failed == 0


func _test_transfer_approach() -> void:
	var game := SaveGameTest.new()._fixture()
	var hero := game.players.get_controlled_character(game.local_player.id)
	var other := game.players.get_controlled_character(game.local_player.id + 1)
	var stone := ResourceData.ResourceType.STONE
	other.position = GatherSystem.cell_center(Vector2i(12, 1))
	hero.inventory.add(stone, 2.5)
	var command := ItemCommand.new(game.local_player.id, hero.id, -1, ItemSystem.Action.TRANSFER, other.id)
	command.resource_type = stone
	command.amount = 0.75
	game.runner.enqueue_command(command)
	command.amount = 100.0
	game.runner.update(SimulationCore.TICK_INTERVAL)
	_check(game.movement.is_moving(hero.id) and hero.inventory.get_amount(stone) == 2.5
		and other.inventory.get_amount(stone) == 0.0, "Дальняя передача запускает подход без списания")
	var codec := SimulationSnapshot.new()
	var loaded := codec.restore(JSON.parse_string(JSON.stringify(codec.capture(game))))
	_check(loaded != null, "Передача в пути загружается: " + codec.error)
	if loaded == null:
		return
	var moved := GatherSystem.cell_center(Vector2i(12, 9))
	other.position = moved
	loaded.registry.get_character(other.id).position = moved
	for tick in range(160):
		game.runner.update(SimulationCore.TICK_INTERVAL)
		loaded.runner.update(SimulationCore.TICK_INTERVAL)
		if game.commands.action_queue.get_action_count(hero.id) == 0:
			break
	var loaded_hero := loaded.registry.get_character(hero.id)
	var loaded_other := loaded.registry.get_character(other.id)
	_check(hero.inventory.get_amount(stone) == 1.75 and other.inventory.get_amount(stone) == 0.75
		and loaded_hero.inventory.get_amount(stone) == 1.75 and loaded_other.inventory.get_amount(stone) == 0.75
		and hero.position.distance_to(moved) <= ItemSystem.TRANSFER_DISTANCE,
		"Смена позиции получателя и загрузка сохраняют одну точную дробную передачу")
	command.amount = 1.0
	other.position = GatherSystem.cell_center(Vector2i(2, 1))
	_check(game.commands.execute(command), "Можно начать новый подход")
	game.commands.action_queue.cancel(hero.id)
	for tick in range(8):
		game.runner.update(SimulationCore.TICK_INTERVAL)
	_check(hero.inventory.get_amount(stone) == 1.75 and other.inventory.get_amount(stone) == 0.75,
		"Отмена подхода сохраняет обе стороны")
	for y in range(game.world.height):
		game.movement.navigation._grid.set_point_solid(Vector2i(7, y), true)
	_check(not game.commands.execute(command) and hero.inventory.get_amount(stone) == 1.75,
		"При недоступном маршруте ресурсы остаются у отправителя")


func _send(game: SavedSimulation, player: int, actor: int, id: int, action: int, recipient: int = -1) -> bool:
	return game.commands.execute(ItemCommand.new(player, actor, id, action, recipient))


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] " + label)
	else:
		failed += 1
		push_error("[FAIL] " + label)
