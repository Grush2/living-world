class_name DrinkCommand
extends SimulationCommand

var source: Vector2i
var append_to_queue: bool


func _init(issuer: int, actor: int, water_cell: Vector2i, append: bool = false) -> void:
	super(issuer, actor)
	source = water_cell
	append_to_queue = append


func snapshot() -> SimulationCommand:
	return DrinkCommand.new(player_id, character_id, source, append_to_queue)
