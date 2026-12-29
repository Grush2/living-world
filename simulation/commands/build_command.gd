extends SimulationCommand

enum Action { PLACE, WORK, REMOVE, REST }
var action: int
var cell: Vector2i


func _init(issuer: int, actor: int, kind: int, target: Vector2i) -> void:
	super(issuer, actor)
	action = kind
	cell = target


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, action, cell)
