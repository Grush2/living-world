class_name NpcUtilityAI
extends RefCounted

enum Action {
	IDLE,
	EXPLORE,
	REST,
	FORAGE,
	DRINK
}

const ACTION_COUNT: int = 5
const THIRST_THRESHOLD: float = 25.0
const HUNGER_THRESHOLD: float = 20.0
const REST_THRESHOLD: float = 60.0
const RESERVE_SCORE: float = 19.0

const ACTION_NAMES: Array[String] = [
	"Бездействие",
	"Исследование",
	"Отдых",
	"Поиск пищи",
	"Поиск воды"
]


# Рассчитываем полезность каждого действия.
static func evaluate(
	needs: CharacterNeeds,
	curiosity: float,
	can_explore: bool,
	can_forage: bool,
	can_stock: bool = false,
	can_drink: bool = false,
	hunger_threshold: float = HUNGER_THRESHOLD
) -> PackedFloat64Array:
	var scores := PackedFloat64Array()

	scores.resize(ACTION_COUNT)
	scores.fill(0.0)

	scores[Action.IDLE] = 8.0

	if needs == null:
		return scores

	var hunger: float = needs.get_deficit(
		CharacterNeeds.Need.SATIETY
	)

	var fatigue: float = needs.get_deficit(
		CharacterNeeds.Need.ENERGY
	)

	# Любознательность влияет на желание
	# исследовать окружающую местность.
	if can_explore:
		scores[Action.EXPLORE] = (
			18.0
			+ clampf(curiosity, -100.0, 100.0) * 0.08
		)

	# Отдых становится важнее при усталости.
	if fatigue >= REST_THRESHOLD:
		scores[Action.REST] = (
			10.0 + fatigue * 1.2
		)

	# Поиск еды возможен, только когда
	# обнаружен доступный источник пищи.
	if can_forage and hunger >= hunger_threshold:
		scores[Action.FORAGE] = (
			10.0 + hunger * 1.1
		)
	elif can_stock and hunger < hunger_threshold and fatigue < REST_THRESHOLD:
		scores[Action.FORAGE] = RESERVE_SCORE

	if can_drink:
		var thirst: float = needs.get_deficit(CharacterNeeds.Need.HYDRATION)
		if thirst >= THIRST_THRESHOLD:
			scores[Action.DRINK] = 10.0 + thirst * 1.1
	return scores


# Выбираем действие с наибольшей полезностью.
static func choose_action(
	needs: CharacterNeeds,
	curiosity: float,
	can_explore: bool,
	can_forage: bool,
	can_stock: bool = false,
	can_drink: bool = false,
	hunger_threshold: float = HUNGER_THRESHOLD
) -> int:
	var scores: PackedFloat64Array = evaluate(
		needs,
		curiosity,
		can_explore,
		can_forage,
		can_stock,
		can_drink,
		hunger_threshold
	)

	var best_action: int = Action.IDLE
	var best_score: float = scores[Action.IDLE]

	for action in range(1, ACTION_COUNT):
		if scores[action] > best_score:
			best_score = scores[action]
			best_action = action

	return best_action


static func get_action_name(action: int) -> String:
	if action < 0 or action >= ACTION_COUNT:
		return "Неизвестное действие"

	return ACTION_NAMES[action]
