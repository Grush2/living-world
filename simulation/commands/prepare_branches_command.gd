extends SimulationCommand

var use_chopper: bool


func _init(issuer: int, actor: int, with_chopper: bool) -> void:
	super(issuer, actor)
	use_chopper = with_chopper


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, use_chopper)
