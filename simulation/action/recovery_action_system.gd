class_name RecoveryActionSystem
extends RefCounted

const FOOD: int = ResourceData.ResourceType.WILD_FOOD
const FOOD_AMOUNT: float = 1.0
const FOOD_SATIETY: float = 35.0
const BAKED_SATIETY: float = 55.0
const EATING_DURATION: float = 2.0
const REST_DURATION: float = 5.0
const REST_RECOVERY_RATE: float = 8.0
const DRINK_DURATION: float = 2.0
const DRINK_HYDRATION: float = 35.0


static func food_amount(character: CharacterData) -> float:
	return character.inventory.get_amount(FOOD) + character.inventory.get_amount(InventoryData.BAKED_ROOTS)


static func supports(kind: int) -> bool:
	return kind in [CharacterAction.ActionType.EAT, CharacterAction.ActionType.REST, CharacterAction.ActionType.DRINK]


static func duration(kind: int) -> float:
	match kind:
		CharacterAction.ActionType.EAT:
			return EATING_DURATION
		CharacterAction.ActionType.DRINK:
			return DRINK_DURATION
	return REST_DURATION


static func validate(character: CharacterData, kind: int) -> String:
	if character == null or not character.is_alive:
		return "Персонаж мёртв"
	if kind != CharacterAction.ActionType.EAT and kind != CharacterAction.ActionType.REST:
		return "Неизвестное действие"
	if kind == CharacterAction.ActionType.EAT and food_amount(character) <= 0.0:
		return "Нет ягод"
	return ""


static func start(character: CharacterData, action: CharacterAction) -> void:
	action.phase = CharacterAction.Phase.RECOVER
	action.remaining = duration(action.action_type)
	match action.action_type:
		CharacterAction.ActionType.EAT:
			character.activity = CharacterData.Activity.EATING
		CharacterAction.ActionType.DRINK:
			character.activity = CharacterData.Activity.DRINKING
		_:
			character.activity = CharacterData.Activity.SLEEPING


static func advance(character: CharacterData, action: CharacterAction, delta: float,
	rest_rate: float = REST_RECOVERY_RATE, sleep_until_morning: bool = false) -> String:
	if action.action_type == CharacterAction.ActionType.DRINK:
		action.remaining -= delta
		if action.remaining > 0.000001:
			return ""
		character.needs.satisfy(CharacterNeeds.Need.HYDRATION, DRINK_HYDRATION)
	elif action.action_type == CharacterAction.ActionType.EAT:
		action.remaining -= delta
		if action.remaining > 0.000001:
			return ""
		# Сначала съедаем готовую еду, потом сырую. Учитываем и переданные доли порций.
		var baked := character.inventory.get_amount(InventoryData.BAKED_ROOTS) > 0.0
		var resource := InventoryData.BAKED_ROOTS if baked else FOOD
		var before: float = character.inventory.get_amount(resource)
		var portion: float = minf(before, FOOD_AMOUNT)
		if portion <= 0.0 or not character.inventory.remove(resource, portion):
			action.phase = CharacterAction.Phase.FAILED
			return "Не удалось съесть ягоды: нет доступной порции"
		character.record_use(resource)
		var consumed: float = before - character.inventory.get_amount(resource)
		character.needs.satisfy(CharacterNeeds.Need.SATIETY, consumed * (BAKED_SATIETY if baked else FOOD_SATIETY))
	else:
		action.rest_elapsed += delta
		# Бодрость восстанавливается порциями за игровую секунду, как у NPC.
		var seconds: float = floorf(action.rest_elapsed + 0.000001)
		if seconds < 1.0:
			return ""
		action.rest_elapsed = maxf(0.0, action.rest_elapsed - seconds)
		var recovery_time: float = minf(seconds, action.remaining)
		character.needs.satisfy(CharacterNeeds.Need.ENERGY, recovery_time * rest_rate)
		action.remaining -= recovery_time
		if sleep_until_morning:
			if action.remaining <= 0.0:
				action.remaining = REST_DURATION
			return ""
		if action.remaining > 0.0 and character.needs.get_value(CharacterNeeds.Need.ENERGY) < 100.0:
			return ""
	action.phase = CharacterAction.Phase.COMPLETED
	return ""
