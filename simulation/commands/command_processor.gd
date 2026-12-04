
class_name CommandProcessor
extends RefCounted

var player_manager: PlayerManager
var movement_system: MovementSystem

var last_error: String = ""


func _init(
	new_player_manager: PlayerManager,
	new_movement_system: MovementSystem
) -> void:

	player_manager = new_player_manager

	movement_system = new_movement_system


# Проверка и выполнение команды
func execute(
	command: MovementCommand
) -> bool:

	last_error = ""

	if command == null:

		last_error = "Команда отсутствует"

		return false

	var character: CharacterData = (
		player_manager.get_controlled_character(
			command.player_id
		)
	)

	if character == null:

		last_error = (
			"Нет управляемого персонажа"
		)

		return false

	# Игрок может управлять только
	# собственным персонажем
	if character.id != command.character_id:

		last_error = (
			"Нет прав на управление персонажем"
		)

		return false

	match command.command_type:

		MovementCommand.CommandType.MOVE:

			return _execute_move(command)

		MovementCommand.CommandType.STOP:

			movement_system.stop_character(
				character.id
			)

			return true

	last_error = "Неизвестный тип команды"

	return false


# Выполнение команды движения
func _execute_move(
	command: MovementCommand
) -> bool:

	if not movement_system.is_position_walkable(
		command.target_position
	):

		last_error = (
			"Целевая территория непроходима"
		)

		return false

	var accepted: bool = (
		movement_system.set_target(
			command.character_id,
			command.target_position
		)
	)

	if not accepted:

		last_error = (
			"Не удалось назначить цель"
		)

		return false

	return true
