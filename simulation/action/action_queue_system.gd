class_name ActionQueueSystem
extends RefCounted

signal queue_changed(character_id: int)
signal action_failed(character_id: int, reason: String)
signal gather_finished(character_id: int, reason: String)

const MAX_ACTIONS: int = 32
const NO_GATHER_ROUTE: String = "Нет маршрута к источнику"

var movement_system: MovementSystem
var gathering: GatherSystem
var _pending: Dictionary[int, PendingQueue] = {}


class PendingQueue:
	var character: CharacterData
	var expected_target: Vector2
	var gather_action: CharacterAction
	var actions: Array[CharacterAction] = []

	func _init(actor: CharacterData, target: Vector2) -> void:
		character = actor
		expected_target = target


func _init(new_movement_system: MovementSystem, gather_system: GatherSystem = null) -> void:
	movement_system = new_movement_system
	gathering = gather_system
	movement_system.movement_blocked.connect(_on_movement_blocked)


func replace_target(character: CharacterData, target: Vector2) -> bool:
	if character == null or not character.is_alive:
		return false
	if not movement_system.set_target(character.id, target):
		return false
	_discard(character.id)
	queue_changed.emit(character.id)
	return true


func append_target(character: CharacterData, target: Vector2) -> bool:
	if character == null or not character.is_alive or not movement_system.is_position_walkable(target):
		return false
	var action := CharacterAction.new(CharacterAction.ActionType.MOVE, target)
	if get_action_count(character.id) == 0:
		return replace_target(character, target)
	if get_action_count(character.id) >= MAX_ACTIONS or not _can_plan(character, target):
		return false
	_append(character, action)
	return true


func submit_gather(
	character: CharacterData, cell: Vector2i, resource_type: int, append: bool,
	limit: float = GatherSystem.MAX_AMOUNT
) -> String:
	if character == null or not character.is_alive:
		return "Персонаж мёртв"
	if gathering == null:
		return "Сбор ресурсов недоступен"
	if not is_finite(limit) or limit <= 0.0:
		return "Недопустимый объём сбора"
	var error: String = gathering.validate(cell, resource_type)
	if not error.is_empty():
		return error
	var action := CharacterAction.new(CharacterAction.ActionType.GATHER, GatherSystem.cell_center(cell))
	action.source_cell = cell
	action.resource_type = resource_type
	action.gather_limit = minf(limit, GatherSystem.MAX_AMOUNT)

	if append and get_action_count(character.id) > 0:
		if get_action_count(character.id) >= MAX_ACTIONS:
			return "Очередь действий переполнена"
		if not _can_plan(character, action.target_position):
			return NO_GATHER_ROUTE
		_append(character, action)
		return ""

	var pending := PendingQueue.new(character, action.target_position)
	error = _start_gather(pending, action)
	if not error.is_empty():
		return error
	_discard(character.id)
	_pending[character.id] = pending
	queue_changed.emit(character.id)
	return ""


func _can_plan(character: CharacterData, target: Vector2) -> bool:
	var path_movement := movement_system as PathMovementSystem
	if path_movement == null:
		return true
	var targets: PackedVector2Array = get_queued_targets(character.id)
	var origin: Vector2 = targets[-1] if not targets.is_empty() else character.position
	return not path_movement.navigation.find_path(origin, target).is_empty()


func _append(character: CharacterData, action: CharacterAction) -> void:
	var pending: PendingQueue = _pending.get(character.id)
	if pending == null:
		pending = PendingQueue.new(character, movement_system.get_target(character.id))
		_pending[character.id] = pending
	pending.actions.append(action)
	queue_changed.emit(character.id)


func _start_gather(pending: PendingQueue, action: CharacterAction) -> String:
	var error: String = gathering.validate(action.source_cell, action.resource_type)
	if not error.is_empty():
		return error
	var character: CharacterData = pending.character
	if character.position.distance_to(action.target_position) > GatherSystem.ARRIVAL_DISTANCE:
		if not movement_system.set_target(character.id, action.target_position):
			return NO_GATHER_ROUTE
	else:
		movement_system.stop_character(character.id)
	pending.gather_action = action
	pending.expected_target = action.target_position
	action.phase = CharacterAction.Phase.TRAVEL
	return ""


func cancel(character_id: int) -> void:
	_discard(character_id)
	movement_system.stop_character(character_id)
	queue_changed.emit(character_id)


func _discard(character_id: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return
	if pending.gather_action != null:
		pending.gather_action.phase = CharacterAction.Phase.CANCELLED
	for action in pending.actions:
		action.phase = CharacterAction.Phase.CANCELLED
	_pending.erase(character_id)


func get_action_count(character_id: int) -> int:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return int(movement_system.is_moving(character_id))
	return int(pending.gather_action != null or movement_system.is_moving(character_id)) + pending.actions.size()


func get_queued_targets(character_id: int) -> PackedVector2Array:
	var targets := PackedVector2Array()
	var pending: PendingQueue = _pending.get(character_id)
	if movement_system.is_moving(character_id):
		targets.append(movement_system.get_target(character_id))
	elif pending != null and pending.gather_action != null:
		targets.append(pending.expected_target)
	if pending != null:
		for action in pending.actions:
			targets.append(action.target_position)
	return targets


func get_gather_text(character_id: int) -> String:
	var pending: PendingQueue = _pending.get(character_id)
	if pending == null:
		return ""
	var action: CharacterAction = pending.gather_action
	if action != null:
		match action.phase:
			CharacterAction.Phase.TRAVEL:
				return "Движение к источнику"
			CharacterAction.Phase.GATHER:
				return "%s — %d%%" % [
					GatherSystem.ACTION_NAMES[action.resource_type],
					roundi(100.0 * action.gather_ticks / GatherSystem.CYCLE_TICKS),
				]
	for waiting in pending.actions:
		if waiting.action_type == CharacterAction.ActionType.GATHER:
			return "Сбор в очереди · ожидание"
	return ""


# Вызывается после движения. Перебираются только активные очереди.
func update() -> void:
	if _pending.is_empty():
		return
	for character_id in _pending.keys():
		var pending: PendingQueue = _pending.get(character_id)
		if pending == null:
			continue
		if not pending.character.is_alive:
			cancel(character_id)
			continue
		if pending.gather_action != null:
			var error: String = gathering.advance(pending.character, pending.gather_action)
			if error.is_empty() and pending.gather_action.phase != CharacterAction.Phase.COMPLETED:
				continue
			pending.gather_action = null
			_advance_queue(character_id, pending)
			if not error.is_empty():
				action_failed.emit(character_id, error)
			gather_finished.emit(character_id, error)
			continue
		elif movement_system.is_moving(character_id):
			continue
		elif pending.character.position.distance_to(pending.expected_target) > GatherSystem.ARRIVAL_DISTANCE:
			_discard(character_id)
			queue_changed.emit(character_id)
			continue
		_advance_queue(character_id, pending)


func _advance_queue(character_id: int, pending: PendingQueue) -> void:
	while not pending.actions.is_empty():
		var action: CharacterAction = pending.actions.pop_front()
		if action.action_type == CharacterAction.ActionType.GATHER:
			var error: String = _start_gather(pending, action)
			if not error.is_empty():
				action.phase = CharacterAction.Phase.FAILED
				action_failed.emit(character_id, error)
				continue
		elif movement_system.set_target(character_id, action.target_position):
			pending.expected_target = action.target_position
			if pending.actions.is_empty():
				_pending.erase(character_id)
		else:
			_discard(character_id)
			action_failed.emit(character_id, "Нет маршрута к следующей цели")
		queue_changed.emit(character_id)
		return
	_pending.erase(character_id)
	queue_changed.emit(character_id)


func _on_movement_blocked(character_id: int) -> void:
	var pending: PendingQueue = _pending.get(character_id)
	var was_gathering: bool = pending != null and pending.gather_action != null
	_discard(character_id)
	if was_gathering:
		var error: String = "Маршрут к источнику заблокирован"
		action_failed.emit(character_id, error)
		gather_finished.emit(character_id, error)
	queue_changed.emit(character_id)
