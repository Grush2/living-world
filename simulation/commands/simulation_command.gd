class_name SimulationCommand
extends RefCounted

var player_id: int
var character_id: int


func _init(new_player_id: int, new_character_id: int) -> void:
	player_id = new_player_id
	character_id = new_character_id


# Подтипы копируют здесь все данные, необходимые для выполнения команды.
func snapshot() -> SimulationCommand:
	return SimulationCommand.new(player_id, character_id)
