extends SimulationCommand

const PLANT_STOCK := -1
const WOOD_STOCK := -2
const STONE_STOCK := -3
const BUILD := CharacterAction.ActionType.DRINK + 1
const BUNDLES := -5
const TIMBER := -6
const NIGHT_REST := -7
const NIGHT_FIRE := -8
const SLEEP_HOUR := -10
const WAKE_HOUR := -11
const CHOPPER := -12
const DRILL := -13
const UNLOCKS := {BUNDLES: &"bundles", TIMBER: &"timber", NIGHT_FIRE: &"night_fire", CHOPPER: &"chopper", DRILL: &"drill"}
const DEFAULTS := {BUNDLES: 0, TIMBER: 0, NIGHT_FIRE: 0, NIGHT_REST: 0, SLEEP_HOUR: 22, WAKE_HOUR: 6, CHOPPER: 0, DRILL: 0}
const PRIORITIES := -4
const TASKS: Array[int] = [BUILD, PLANT_STOCK, WOOD_STOCK, STONE_STOCK]
const BUILD_BIT := 1 << BUILD
const STOCK_RESOURCES: Dictionary[int, int] = {
	PLANT_STOCK: ResourceData.ResourceType.WILD_FOOD,
	WOOD_STOCK: ResourceData.ResourceType.WOOD,
	STONE_STOCK: ResourceData.ResourceType.STONE,
}
const MAX_PLANT_STOCK := 50
const MIN_DEFICIT := 5
const MAX_DEFICIT := 95

var action_type: int
var enabled: bool
var value: int
var order: Array[int] = []


func _init(issuer: int, actor: int, kind: int, enable: bool, setting: int = -1, priorities: Array[int] = []) -> void:
	super(issuer, actor)
	action_type = kind
	enabled = enable
	value = setting
	order.assign(priorities)


static func valid_routine(kind: int, setting: int, player: PlayerData) -> bool:
	if not DEFAULTS.has(kind) or setting < 0:
		return false
	if setting > 0 and UNLOCKS.has(kind) and not player.has_automation(UNLOCKS[kind]):
		return false
	if kind in [SLEEP_HOUR, WAKE_HOUR]:
		return setting < 24
	if kind in [TIMBER, BUNDLES]:
		return setting <= MAX_PLANT_STOCK
	return setting <= 1


static func valid_order(priorities: Array[int]) -> bool:
	if priorities.size() != TASKS.size():
		return false
	for task in TASKS:
		if not priorities.has(task):
			return false
	return true


func snapshot() -> SimulationCommand:
	return get_script().new(player_id, character_id, action_type, enabled, value, order)
