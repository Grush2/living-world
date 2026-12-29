class_name CharacterAction
extends RefCounted

enum ActionType {
	MOVE,
	GATHER,
	EAT,
	REST,
	DRINK
}

enum Phase { WAITING, TRAVEL, GATHER, COMPLETED, CANCELLED, FAILED, RECOVER }

var action_type: int
var target_position: Vector2
var phase: Phase = Phase.WAITING
var source_cell: Vector2i
var resource_type: int
var gather_limit: float = GatherSystem.MAX_AMOUNT
var gather_ticks: int = 0
var repeat_gather: bool = false
var remaining: float = 0.0
var rest_elapsed: float = 0.0


func _init(
	new_action_type: int,
	new_target_position: Vector2
) -> void:
	action_type = new_action_type
	target_position = new_target_position
