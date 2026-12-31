
class_name PlayerData
extends RefCounted

# Уникальный идентификатор игрока
var id: int = -1

# Имя игрока
var player_name: String = ""

# ID управляемого персонажа
var controlled_character_id: int = -1

# Открытые возможности автоматизации
var unlocked_automation: Dictionary = {}
const Policy = preload("res://simulation/commands/personal_policy_command.gd")
var work_order: Array[int] = Policy.TASKS.duplicate()
var routines: Dictionary[int, int] = {}
var personal_policy: int = 0
var policy_retry_tick: int = 0
var policy_deficits: Array[int] = [20, 25, 25]
var stock_targets: Dictionary[int, int] = {
	ResourceData.ResourceType.WILD_FOOD: 0,
	ResourceData.ResourceType.WOOD: 0,
	ResourceData.ResourceType.STONE: 0,
}
var plant_stock_target: int:
	get:
		return stock_targets[ResourceData.ResourceType.WILD_FOOD]
	set(value):
		stock_targets[ResourceData.ResourceType.WILD_FOOD] = value


# Создание данных игрока
func _init(
	player_id: int,
	new_player_name: String = "Игрок"
) -> void:

	id = player_id
	player_name = new_player_name


# Проверка наличия привязанного персонажа
func has_character() -> bool:

	return controlled_character_id >= 0


# Проверка открытой автоматизации
func has_automation(
	automation_id: StringName
) -> bool:

	return unlocked_automation.get(automation_id, false)
