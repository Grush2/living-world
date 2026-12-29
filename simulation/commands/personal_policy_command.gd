extends SimulationCommand

var action_type: int
var enabled: bool


func _init(issuer: int, actor: int, kind: int, enable: bool) -> void:
	super(issuer, actor)
	action_type = kind
	enabled = enable


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, action_type, enabled)
