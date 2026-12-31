class_name GatherSystem
extends RefCounted

const CYCLE_SECONDS: float = 4.0
const CYCLE_TICKS: int = int(CYCLE_SECONDS / SimulationCore.TICK_INTERVAL)
const MAX_AMOUNT: float = 1.0
const ARRIVAL_DISTANCE: float = 0.1
const ACTION_NAMES: Dictionary[int, String] = {
	ResourceData.ResourceType.WOOD: "Сбор веток",
	ResourceData.ResourceType.STONE: "Сбор камней",
	ResourceData.ResourceType.WILD_FOOD: "Сбор ягод",
}

var resources: ResourceData
var _movement: MovementSystem


func _init(resource_data: ResourceData, movement: MovementSystem) -> void:
	resources = resource_data
	_movement = movement


func validate(cell: Vector2i, resource_type: int) -> String:
	if not ACTION_NAMES.has(resource_type):
		return "Этот ресурс пока нельзя собирать"
	if not resources.is_inside(cell.x, cell.y) or not _movement.is_position_walkable(cell_center(cell)):
		return "Источник недоступен"
	if resources.get_amount(cell.x, cell.y, resource_type) < MAX_AMOUNT:
		return "Источник исчерпан"
	return ""


static func cycle_ticks(actor: CharacterData) -> int:
	return actor.work_ticks(CharacterData.GATHERING_SKILL, CYCLE_TICKS)


func advance(character: CharacterData, action: CharacterAction) -> String:
	if action.phase != CharacterAction.Phase.TRAVEL and action.phase != CharacterAction.Phase.GATHER:
		return ""
	if not character.is_alive:
		action.phase = CharacterAction.Phase.CANCELLED
		return "Персонаж мёртв"
	if _movement.is_moving(character.id) and action.phase == CharacterAction.Phase.TRAVEL:
		return ""

	var cell: Vector2i = action.source_cell
	if character.position.distance_to(cell_center(cell)) > ARRIVAL_DISTANCE or _movement.is_moving(character.id):
		action.phase = CharacterAction.Phase.FAILED
		return "Персонаж не находится у источника"
	if action.phase == CharacterAction.Phase.TRAVEL:
		var error: String = validate(cell, action.resource_type)
		if not error.is_empty():
			action.phase = CharacterAction.Phase.FAILED
			return error
		action.phase = CharacterAction.Phase.GATHER
		return ""

	action.gather_ticks += 1
	if action.gather_ticks < cycle_ticks(character):
		return ""

	var error: String = validate(cell, action.resource_type)
	if error.is_empty():
		var collected: float = resources.collect_into(
			cell, action.resource_type, MAX_AMOUNT, character.inventory
		)
		if collected > 0.0:
			character.practice(CharacterData.GATHERING_SKILL, collected)
			character.last_gather_gain = collected
			character.last_gather_resource = action.resource_type
		else:
			error = "Не удалось перенести ресурс в инвентарь"
	action.phase = CharacterAction.Phase.COMPLETED if error.is_empty() else CharacterAction.Phase.FAILED
	return error


static func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * MovementSystem.TILE_SIZE
