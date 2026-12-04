
class_name MovementCommand
extends RefCounted

enum CommandType {
	MOVE,
	STOP
}

# Тип команды
var command_type: int = CommandType.MOVE

# Идентификатор игрока
var player_id: int = -1

# Идентификатор персонажа
var character_id: int = -1

# Целевые координаты
var target_position: Vector2 = Vector2.ZERO


func _init(
	new_player_id: int,
	new_character_id: int,
	new_target_position: Vector2,
	new_command_type: int = CommandType.MOVE
) -> void:

	player_id = new_player_id
	character_id = new_character_id
	target_position = new_target_position
	command_type = new_command_type
