class_name ActionQueueSystem
extends RefCounted

signal queue_changed(character_id: int)

const MAX_ACTIONS: int = 32

var movement_system: MovementSystem

# Очереди создаются только для персонажей,
# у которых есть ожидающие действия.
var _pending: Dictionary = {}


class PendingQueue:
	var character: CharacterData
	var expected_target: Vector2
	var actions: Array[CharacterAction] = []


func _init(new_movement_system: MovementSystem) -> void:
	movement_system = new_movement_system
	movement_system.movement_blocked.connect(_on_movement_blocked)


# Начинаем новое движение, отменяя предыдущую очередь.
func replace_target(
	character: CharacterData,
	target: Vector2
) -> bool:
	if character == null or not character.is_alive:
		return false

	if not movement_system.set_target(character.id, target):
		return false

	_pending.erase(character.id)
	queue_changed.emit(character.id)
	return true


# Добавляем действие в конец очереди.
func append_target(
	character: CharacterData,
	target: Vector2
) -> bool:
	if character == null or not character.is_alive:
		return false

	if not movement_system.is_position_walkable(target):
		return false

	if not movement_system.is_moving(character.id):
		return replace_target(character, target)

	if get_action_count(character.id) >= MAX_ACTIONS:
		return false

	var pending: PendingQueue

	if _pending.has(character.id):
		pending = _pending[character.id]
	else:
		pending = PendingQueue.new()
		pending.character = character
		pending.expected_target = movement_system.get_target(
			character.id
		)
		_pending[character.id] = pending

	var action := CharacterAction.new(
		CharacterAction.ActionType.MOVE,
		target
	)

	pending.actions.append(action)
	queue_changed.emit(character.id)

	return true


# Останавливаем персонажа и удаляем его очередь.
func cancel(character_id: int) -> void:
	_pending.erase(character_id)
	movement_system.stop_character(character_id)
	queue_changed.emit(character_id)


# Количество действий, включая текущее.
func get_action_count(character_id: int) -> int:
	var count: int = 0

	if movement_system.is_moving(character_id):
		count += 1

	if _pending.has(character_id):
		var pending: PendingQueue = _pending[character_id]
		count += pending.actions.size()

	return count


# Получаем точки маршрута для отображения.
func get_queued_targets(
	character_id: int
) -> PackedVector2Array:
	var targets := PackedVector2Array()

	if movement_system.is_moving(character_id):
		targets.append(
			movement_system.get_target(character_id)
		)

	if _pending.has(character_id):
		var pending: PendingQueue = _pending[character_id]

		for action in pending.actions:
			targets.append(action.target_position)

	return targets


# Вызывается после обновления системы движения.
func update() -> void:
	for key in _pending.keys():
		var character_id: int = int(key)

		if not _pending.has(character_id):
			continue

		var pending: PendingQueue = _pending[character_id]

		if pending.character == null:
			_pending.erase(character_id)
			queue_changed.emit(character_id)
			continue

		if not pending.character.is_alive:
			_pending.erase(character_id)
			queue_changed.emit(character_id)
			continue

		# Пока текущее действие выполняется, ждём.
		if movement_system.is_moving(character_id):
			continue

		# Проверяем, действительно ли персонаж дошёл до цели.
		var distance: float = pending.character.position.distance_to(
			pending.expected_target
		)

		if distance > 0.1:
			_pending.erase(character_id)
			queue_changed.emit(character_id)
			continue

		if pending.actions.is_empty():
			_pending.erase(character_id)
			queue_changed.emit(character_id)
			continue

		var action: CharacterAction = pending.actions.pop_front()

		match action.action_type:
			CharacterAction.ActionType.MOVE:
				if not movement_system.set_target(
					character_id,
					action.target_position
				):
					_pending.erase(character_id)
					queue_changed.emit(character_id)
					continue

				pending.expected_target = action.target_position

			_:
				_pending.erase(character_id)
				queue_changed.emit(character_id)
				continue

		# Если ожидающих действий больше нет,
		# отдельная очередь больше не нужна.
		if pending.actions.is_empty():
			_pending.erase(character_id)

		queue_changed.emit(character_id)


# При столкновении с препятствием отменяем
# оставшиеся действия.
func _on_movement_blocked(character_id: int) -> void:
	_pending.erase(character_id)
	queue_changed.emit(character_id)
