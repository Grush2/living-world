class_name RecoveryCommand
extends SimulationCommand

var action_type: int
var append_to_queue: bool


func _init(issuer: int, actor: int, kind: int, append: bool = false) -> void:
	super(issuer, actor)
	action_type = kind
	append_to_queue = append


func snapshot() -> SimulationCommand:
	return RecoveryCommand.new(player_id, character_id, action_type, append_to_queue)
