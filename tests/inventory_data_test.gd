class_name InventoryDataTest
extends RefCounted

const WOOD: int = ResourceData.ResourceType.WOOD
const STONE: int = ResourceData.ResourceType.STONE

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	_test_character_inventory()
	_test_quantities()
	_test_invalid_operations()
	_test_transfers()
	_test_reproducibility()
	return failed == 0


func _test_character_inventory() -> void:
	var registry := CharacterRegistry.new()
	var first := registry.create_character()
	var second := registry.create_character()
	_check(first.inventory.is_empty() and first.inventory.get_contents().is_empty()
		and first.inventory.get_amount(WOOD) == 0.0, "Инвентарь нового персонажа пуст")
	_check(first.inventory != second.inventory and first.inventory.add(WOOD, 1.25)
		and second.inventory.is_empty(), "У каждого персонажа собственный инвентарь")

	var contents: Dictionary[int, float] = first.inventory.get_contents()
	contents[WOOD] = 99.0
	contents[STONE] = 10.0
	_check(first.inventory.get_amount(WOOD) == 1.25 and first.inventory.get_amount(STONE) == 0.0
		and first.inventory.get_revision() == 1, "Изменение снимка не меняет инвентарь и его версию")


func _test_quantities() -> void:
	var inventory := InventoryData.new()
	_check(inventory.add(WOOD, 0.25) and inventory.add(WOOD, 3.125)
		and inventory.get_amount(WOOD) == 3.375, "Дробные количества суммируются")
	_check(inventory.add(STONE, 2.5) and inventory.get_contents() == {WOOD: 3.375, STONE: 2.5},
		"Разные ресурсы хранятся отдельно")
	_check(inventory.has_amount(WOOD, 3.375) and not inventory.has_amount(WOOD, 3.5),
		"Проверка наличия учитывает полное запрошенное количество")
	_check(inventory.remove(WOOD, 0.125) and inventory.get_amount(WOOD) == 3.25,
		"Дробное изъятие сохраняет остаток")
	_check(not inventory.remove(WOOD, 3.5) and inventory.get_amount(WOOD) == 3.25
		and inventory.get_revision() == 4, "Недостаток ресурса не меняет остаток или версию")
	_check(inventory.remove(WOOD, 3.25) and not inventory.get_contents().has(WOOD),
		"Строка ресурса удаляется после полного изъятия")
	_check(inventory.remove(STONE, 2.5) and inventory.is_empty(), "Полное изъятие опустошает инвентарь")


func _test_invalid_operations() -> void:
	var source := InventoryData.new()
	var target := InventoryData.new()
	source.add(WOOD, 2.0)
	for amount: float in [0.0, -0.5, NAN, INF, -INF]:
		_check(not source.add(WOOD, amount) and not source.remove(WOOD, amount)
			and not source.transfer_to(target, WOOD, amount) and not source.has_amount(WOOD, amount),
			"Недопустимое количество отвергается: %s" % str(amount))
	for resource_type: int in [-1, ResourceData.RESOURCE_COUNT]:
		_check(not source.add(resource_type, 1.0) and not source.remove(resource_type, 1.0)
			and not source.transfer_to(target, resource_type, 1.0) and not source.has_amount(resource_type, 1.0)
			and source.get_amount(resource_type) == 0.0, "Неизвестный идентификатор не создаёт запись")
	_check(source.get_contents() == {WOOD: 2.0} and source.get_revision() == 1
		and target.is_empty() and target.get_revision() == 0, "Неверные запросы оставляют оба инвентаря без изменений")

	var large := InventoryData.new()
	_check(large.add(WOOD, 1e308) and not large.add(WOOD, 1e308)
		and large.get_amount(WOOD) == 1e308, "Переполнение при добавлении отвергается")
	_check(not large.add(WOOD, 1.0) and not large.remove(WOOD, 1.0)
		and not source.add(WOOD, 1e308), "Операции с потерей значимого остатка отвергаются")


func _test_transfers() -> void:
	var source := InventoryData.new()
	var target := InventoryData.new()
	source.add(WOOD, 5.125)
	target.add(WOOD, 0.25)
	var total: float = source.get_amount(WOOD) + target.get_amount(WOOD)
	_check(source.transfer_to(target, WOOD, 1.375) and source.get_amount(WOOD) == 3.75
		and target.get_amount(WOOD) == 1.625, "Перемещение списывает и зачисляет дробное количество")
	_check(source.get_amount(WOOD) + target.get_amount(WOOD) == total,
		"Общий запас при перемещении сохранён")
	_check(not source.transfer_to(target, WOOD, 4.0) and not source.transfer_to(null, WOOD, 1.0)
		and source.get_amount(WOOD) == 3.75 and target.get_amount(WOOD) == 1.625
		and source.get_revision() == 2 and target.get_revision() == 2,
		"Недостаток и отсутствие получателя оставляют обе стороны без изменений")
	_check(not source.transfer_to(source, WOOD, 1.0) and source.get_amount(WOOD) == 3.75
		and source.get_revision() == 2, "Перемещение в тот же инвентарь отклоняется")
	_check(source.transfer_to(target, WOOD, 3.75) and source.is_empty() and target.get_amount(WOOD) == total,
		"Полное перемещение удаляет пустую строку источника")

	source.add(WOOD, 1e308)
	target.add(STONE, 1e308)
	var overflow := InventoryData.new()
	overflow.add(WOOD, 1e308)
	_check(not source.transfer_to(overflow, WOOD, 1e308)
		and source.get_amount(WOOD) == 1e308 and overflow.get_amount(WOOD) == 1e308,
		"Переполнение получателя не списывает источник")
	var small := InventoryData.new()
	small.add(STONE, 0.125)
	_check(not small.transfer_to(target, STONE, 0.125) and small.get_amount(STONE) == 0.125
		and target.get_amount(STONE) == 1e308, "Округление у получателя не поглощает отправленный ресурс")


func _test_reproducibility() -> void:
	var first: Array[Dictionary] = _apply_same_operations()
	var second: Array[Dictionary] = _apply_same_operations()
	_check(first == second and not first.is_empty(), "Одинаковые операции воспроизводят оба инвентаря")


func _apply_same_operations() -> Array[Dictionary]:
	var source := InventoryData.new()
	var target := InventoryData.new()
	if not (source.add(WOOD, 0.1) and source.add(WOOD, 0.2) and source.add(STONE, 0.125)
		and source.transfer_to(target, WOOD, 0.15) and target.remove(WOOD, 0.025)):
		return []
	return [source.get_contents(), target.get_contents()]


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
