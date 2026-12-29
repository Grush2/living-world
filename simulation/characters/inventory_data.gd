class_name InventoryData
extends RefCounted

# Допуск относительной погрешности операции с float.
const DELTA_TOLERANCE: float = 1e-12
const PREPARED_BRANCHES: int = ResourceData.RESOURCE_COUNT
const KIND_COUNT: int = PREPARED_BRANCHES + 1

var _amounts: Dictionary[int, float] = {}
var _revision: int = 0


func get_amount(resource_type: int) -> float:
	return _amounts.get(resource_type, 0.0)


func has_amount(resource_type: int, amount: float) -> bool:
	return _is_valid_request(resource_type, amount) and get_amount(resource_type) >= amount


func add(resource_type: int, amount: float) -> bool:
	if not _is_valid_request(resource_type, amount):
		return false
	var current: float = get_amount(resource_type)
	var updated: float = current + amount
	if not _can_credit(current, amount, updated):
		return false
	_set_amount(resource_type, updated)
	return true


func remove(resource_type: int, amount: float) -> bool:
	if not has_amount(resource_type, amount):
		return false
	var current: float = get_amount(resource_type)
	var updated: float = current - amount
	if not _matches_amount(current - updated, amount):
		return false
	_set_amount(resource_type, updated)
	return true


func get_contents() -> Dictionary[int, float]:
	return _amounts.duplicate()


func is_empty() -> bool:
	return _amounts.is_empty()


func get_revision() -> int:
	return _revision


func prepare_branch_bundle() -> bool:
	var source := get_amount(ResourceData.ResourceType.WOOD)
	var destination := get_amount(PREPARED_BRANCHES)
	if not _matches_amount(source - (source - 1.0), 1.0) or source < 1.0:
		return false
	if not _can_credit(destination, 1.0, destination + 1.0):
		return false
	_set_amount(ResourceData.ResourceType.WOOD, source - 1.0)
	_set_amount(PREPARED_BRANCHES, destination + 1.0)
	return true


static func kind_name(id: int) -> String:
	if id == PREPARED_BRANCHES:
		return "Подготовленные связки"
	return ResourceData.RESOURCE_NAMES[id]


func transfer_to(destination: InventoryData, resource_type: int, amount: float) -> bool:
	if destination == null or destination == self or not has_amount(resource_type, amount):
		return false

	var source_before: float = get_amount(resource_type)
	var destination_before: float = destination.get_amount(resource_type)
	var source_after: float = source_before - amount
	var destination_after: float = destination_before + amount
	var debit: float = source_before - source_after
	var credit: float = destination_after - destination_before
	if not _matches_amount(debit, amount) or not _can_credit(destination_before, amount, destination_after):
		return false
	if not _matches_amount(credit, debit):
		return false

	# Обе стороны проверены. Между записями нет сигналов и вызовов интерфейса.
	_set_amount(resource_type, source_after)
	destination._set_amount(resource_type, destination_after)
	return true


func _set_amount(resource_type: int, amount: float) -> void:
	if amount == 0.0:
		_amounts.erase(resource_type)
	else:
		_amounts[resource_type] = amount
	_revision += 1


static func _is_valid_request(resource_type: int, amount: float) -> bool:
	return resource_type >= 0 and resource_type < KIND_COUNT and is_finite(amount) and amount > 0.0


static func _can_credit(current: float, amount: float, updated: float) -> bool:
	# Проверяем также исходный остаток: большое пополнение может поглотить его при округлении.
	return is_finite(updated) and _matches_amount(updated - current, amount) and (
		current == 0.0 or _matches_amount(updated - amount, current)
	)


static func _matches_amount(actual: float, expected: float) -> bool:
	return actual > 0.0 and absf(actual - expected) / expected <= DELTA_TOLERANCE
