extends SimulationCommand

var is_probe: bool


func _init(issuer: int, actor: int, probe: bool = false) -> void:
	super(issuer, actor)
	is_probe = probe


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, is_probe)
