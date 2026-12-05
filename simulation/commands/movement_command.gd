class_name MovementCommand
extends RefCounted

enum CommandType {
	MOVE,
	STOP
}

var command_type: int
var player_id: int
var character_id: int
var target_position: Vector2

# Нужно ли добавить действие в очередь.
var append_to_queue: bool


func _init(
	new_player_id: int,
	new_character_id: int,
	new_target_position: Vector2,
	new_command_type: int = CommandType.MOVE,
	new_append_to_queue: bool = false
) -> void:
	player_id = new_player_id
	character_id = new_character_id
	target_position = new_target_position
	command_type = new_command_type
	append_to_queue = new_append_to_queue
