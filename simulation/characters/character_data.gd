
class_name CharacterData
extends RefCounted

signal skill_raised(actor: CharacterData, skill: StringName, level: int)

const PROFESSIONS := {
	&"gathering": "Собиратель", &"woodcutting": "Лесоруб",
	&"construction": "Строитель", &"craft": "Ремесленник"
}

const GATHERING_SKILL: StringName = &"gathering"
const Trait := CharacterAttributes.Attribute
const SKILL_TRAITS := {
	GATHERING_SKILL: [Trait.PERCEPTION, Trait.AGILITY],
	&"craft": [Trait.INTELLIGENCE, Trait.AGILITY],
	&"woodcutting": [Trait.STRENGTH, Trait.ENDURANCE],
	&"construction": [Trait.STRENGTH, Trait.INTELLIGENCE, Trait.ENDURANCE]
}

enum Sex {
	MALE,
	FEMALE
}

enum LifeStage {
	INFANT,
	CHILD,
	ADOLESCENT,
	ADULT,
	ELDER
}

enum Activity {
	IDLE,
	MOVING,
	WORKING,
	EATING,
	DRINKING,
	SLEEPING,
	SOCIALIZING,
	FIGHTING,
	LEARNING,
	DEAD
}

# Идентификация
var id: int = -1
var first_name: String = ""
var last_name: String = ""

# Биологические данные
var race_id: StringName = &"human"
var sex: int = Sex.MALE
var age: float = 20.0

# Родственные связи
var mother_id: int = -1
var father_id: int = -1
var partner_id: int = -1

var children_ids: PackedInt64Array = PackedInt64Array()

# Социальная принадлежность
var settlement_id: int = -1
var faction_id: int = -1
var culture_id: StringName = &""
var religion_id: StringName = &""

# Местоположение в мировых координатах
var position: Vector2 = Vector2.ZERO

# Состояние
var is_alive: bool = true
var activity: int = Activity.IDLE

var health: float = 100.0
var mental_health: float = 100.0
var mood: float = 100.0

# Характеристики, потребности и личность
var attributes: CharacterAttributes = CharacterAttributes.new()
var needs: CharacterNeeds = CharacterNeeds.new()
var personality: CharacterPersonality = CharacterPersonality.new()
var inventory := InventoryData.new()

# Приобретённые навыки и знания
var skills: Dictionary = {}
# Подсказка текущего сеанса. В снимке хранится только накопленный навык.
var last_gather_gain: float = 0.0
var last_gather_resource: int = -1
var knowledge: Dictionary = {}
var knows_stone_chopper: bool = false
var fire_drill_uses: int = 0


# Создание персонажа
func _init(character_id: int) -> void:

	id = character_id


# Полное имя
func get_full_name() -> String:

	if last_name.is_empty():
		return first_name

	return first_name + " " + last_name


# Получение жизненного этапа
# Временные возрастные границы для человека
func get_life_stage() -> int:

	if age < 3.0:
		return LifeStage.INFANT

	if age < 12.0:
		return LifeStage.CHILD

	if age < 18.0:
		return LifeStage.ADOLESCENT

	if age < 60.0:
		return LifeStage.ADULT

	return LifeStage.ELDER


# Получение клетки персонажа
func get_cell(tile_size: int = 32) -> Vector2i:

	if tile_size <= 0:
		return Vector2i(-1, -1)

	return Vector2i(
		floori(position.x / tile_size),
		floori(position.y / tile_size)
	)


# Получение урона
func take_damage(amount: float) -> void:

	if not is_alive:
		return

	health = maxf(
		health - maxf(amount, 0.0),
		0.0
	)

	if health <= 0.0:
		die()


# Восстановление здоровья
func heal(amount: float) -> void:

	if not is_alive:
		return

	health = minf(
		health + maxf(amount, 0.0),
		100.0
	)


# Смерть персонажа
func die() -> void:

	is_alive = false
	health = 0.0
	activity = Activity.DEAD


func total_level() -> int:
	var total := 0
	for value: float in skills.values():
		total += floori(value)
	return total


func profession_title() -> String:
	var titles := PackedStringArray()
	var best := 0
	for key: StringName in PROFESSIONS:
		var level := floori(get_skill(key))
		if level > best:
			best = level
			titles.clear()
		if level == best and best > 0 and titles.size() < 2:
			titles.append(PROFESSIONS[key])
	return "Без профессии" if titles.is_empty() else " · ".join(titles)


func record_use(kind: int) -> void:
	knowledge[StringName("used_%d" % kind)] = 100.0


func has_used(kind: int) -> bool:
	return get_knowledge(StringName("used_%d" % kind)) > 0


func skill_progress(skill_id: StringName) -> int:
	# Дробная часть старого сохранения остаётся долей уровня.
	var value := get_skill(skill_id)
	var level := floori(value)
	return mini(level, roundi((value - level) * (level + 1)))


func practice(skill_id: StringName, amount: float = 1.0) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	# Одна завершённая работа даёт ровно одно очко независимо от выхода продукции.
	var current := get_skill(skill_id)
	var level := floori(current)
	# Двоичная доля переживает запись и повторное чтение JSON без дрейфа.
	var fraction := float(skill_progress(skill_id) + 1) / (level + 1)
	var target := level + roundf(fraction * 1048576.0) / 1048576.0
	improve_skill(skill_id, target - current)


func work_ticks(skill_id: StringName, base_ticks: int) -> int:
	# При средних задатках уровень 10 даёт +60% к скорости, 30 — +100%.
	# Генетика меняет прибавку скорости, не затрагивая опыт и базовое время.
	var level := floorf(maxf(0.0, get_skill(skill_id)))
	if level == 0.0:
		return base_ticks
	var related: Array = SKILL_TRAITS.get(skill_id, [])
	var delta := 0.0
	for trait_id: int in related:
		delta += attributes.get_value(trait_id) - CharacterAttributes.DEFAULT_VALUE
	var aptitude := 1.0 + clampf(delta / maxi(1, related.size()) * 0.05, -0.3, 0.3)
	return ceili(base_ticks / (1.0 + aptitude * 1.5 * level / (15.0 + level)))


func get_skill(skill_id: StringName) -> float:

	return float(skills.get(skill_id, 0.0))


# Получение опыта практического навыка
func improve_skill(
	skill_id: StringName,
	amount: float
) -> void:

	if not is_alive or skill_id.is_empty() or not is_finite(amount) or amount <= 0.0:
		return

	var total: float = get_skill(skill_id) + amount
	if is_finite(total):
		var previous := floori(get_skill(skill_id))
		skills[skill_id] = total
		if floori(total) > previous:
			skill_raised.emit(self, skill_id, floori(total))


# Получение уровня теоретического знания
func get_knowledge(knowledge_id: StringName) -> float:

	return float(
		knowledge.get(knowledge_id, 0.0)
	)


# Приобретение теоретического знания
func learn(
	knowledge_id: StringName,
	amount: float
) -> void:

	if not is_alive or amount <= 0.0:
		return

	knowledge[knowledge_id] = clampf(
		get_knowledge(knowledge_id) + amount,
		0.0,
		100.0
	)
