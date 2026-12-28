extends SimulationCommand

var item_id: int
var action: int
var recipient_id: int
var resource_type: int = -1
var amount: float = 0.0


func _init(issuer: int, actor: int, instance_id: int, operation: int, recipient: int = -1) -> void:
	super(issuer, actor)
	item_id = instance_id
	action = operation
	recipient_id = recipient


func snapshot() -> SimulationCommand:
	var copy = get_script().new(player_id, character_id, item_id, action, recipient_id)
	copy.resource_type = resource_type
	copy.amount = amount
	return copy
