class_name CharacterAction
extends RefCounted

enum ActionType {
	MOVE
}

var action_type: int
var target_position: Vector2


func _init(
	new_action_type: int,
	new_target_position: Vector2
) -> void:
	action_type = new_action_type
	target_position = new_target_position
