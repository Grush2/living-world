class_name GatherCommand
extends SimulationCommand

var cell: Vector2i
var resource_type: int
var append_to_queue: bool
var repeat: bool


func _init(issuer: int, actor: int, source_cell: Vector2i, resource: int, append: bool = false, repeat_collection: bool = false) -> void:
	super(issuer, actor)
	cell = source_cell
	resource_type = resource
	append_to_queue = append
	repeat = repeat_collection


func snapshot() -> SimulationCommand:
	return GatherCommand.new(player_id, character_id, cell, resource_type, append_to_queue, repeat)
