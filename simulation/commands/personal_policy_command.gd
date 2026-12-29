extends SimulationCommand

const PLANT_STOCK := -1
const MAX_PLANT_STOCK := 50
const MIN_DEFICIT := 5
const MAX_DEFICIT := 95

var action_type: int
var enabled: bool
var value: int


func _init(issuer: int, actor: int, kind: int, enable: bool, setting: int = -1) -> void:
	super(issuer, actor)
	action_type = kind
	enabled = enable
	value = setting


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, action_type, enabled, value)
