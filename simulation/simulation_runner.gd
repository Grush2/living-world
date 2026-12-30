class_name SimulationRunner
extends RefCounted

signal command_resolved(sequence: int, player_id: int, accepted: bool, reason: String, tick: int)
signal tick_completed(tick: int)

var _clock := SimulationCore.new()
var _commands: CommandProcessor
var _needs: NeedsSystem
var _behavior: NpcBehaviorSystem
var _movement: MovementSystem
var _resources: ResourceData
var _pending: Array[PendingCommand] = []
var _next_sequence: int = 1
var _updating: bool = false


class PendingCommand:
	var sequence: int
	var command: SimulationCommand
	var accepted: bool
	var reason: String

	func _init(new_sequence: int, new_command: SimulationCommand) -> void:
		sequence = new_sequence
		command = new_command


func _init(
	commands: CommandProcessor, needs: NeedsSystem, behavior: NpcBehaviorSystem
) -> void:
	_commands = commands
	_needs = needs
	_behavior = behavior
	_movement = commands.movement_system
	if commands.action_queue.gathering != null:
		_resources = commands.action_queue.gathering.resources
	_clock.tick_completed.connect(_run_tick)


# Порядковый номер служит идентификатором команды в пределах этого запуска.
func enqueue_command(command: SimulationCommand) -> int:
	if command == null:
		return 0
	var sequence: int = _next_sequence
	_next_sequence += 1
	_pending.append(PendingCommand.new(sequence, command.snapshot()))
	return sequence


func update(delta: float) -> void:
	if _updating:
		return
	_updating = true
	_clock.update(delta)
	_updating = false


func set_paused(paused: bool) -> void:
	_clock.set_paused(paused)


func is_paused() -> bool:
	return _clock.is_paused


func set_speed(speed: float) -> void:
	_clock.set_speed(speed)


func get_speed() -> float:
	return _clock.simulation_speed


func get_simulation_time() -> float:
	return _clock.get_simulation_time()


func is_falling_behind() -> bool:
	return _clock.is_falling_behind()


func get_current_tick() -> int:
	return _clock.current_tick


func get_visual_tick_fraction() -> float:
	return clampf(_clock._accumulator / SimulationCore.TICK_INTERVAL, 0.0, 1.0)


func _run_tick(tick: int) -> void:
	_update_resources(tick)
	# Отделяем пакет до выполнения команд. Новые заявки попадут в следующий тик.
	var batch: Array[PendingCommand] = _pending
	var has_commands: bool = not batch.is_empty()
	if has_commands:
		_pending = []
		for entry in batch:
			entry.accepted = _commands.execute_at_tick(entry.command, tick)
			entry.reason = _commands.last_error

	_needs.update(SimulationCore.TICK_INTERVAL)
	_commands.update_personal_policies(tick)
	_behavior.update(SimulationCore.TICK_INTERVAL, tick)
	_movement.update(SimulationCore.TICK_INTERVAL)
	_commands.update()

	# Публикуем только после обновления всех систем, сохраняя порядок пакета.
	if has_commands:
		for entry in batch:
			command_resolved.emit(
				entry.sequence, entry.command.player_id, entry.accepted, entry.reason, tick
			)
	tick_completed.emit(tick)


func _update_resources(tick: int) -> int:
	return _resources.step_regrowth(tick) if _resources != null else 0
