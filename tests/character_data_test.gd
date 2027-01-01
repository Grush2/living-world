
class_name CharacterDataTest
extends RefCounted

var _passed: int = 0
var _failed: int = 0


# Запуск всех проверок
func run() -> bool:

	_passed = 0
	_failed = 0

	print("")
	print("=== NPC-001: ТЕСТЫ ПЕРСОНАЖА ===")

	var character := CharacterData.new(1)
	var other := CharacterData.new(2)
	for skill: StringName in CharacterData.PROFESSIONS:
		var student := CharacterData.new(3)
		var correct := student.get_skill(skill) == 0.0
		for target in range(1, 41):
			for point in target:
				correct = correct and student.total_level() == target - 1 and student.skill_progress(skill) == point
				student.practice(skill, 3.0 if point % 2 == 0 else 0.25)
		_check(correct and student.total_level() == 40, "%s — за 820 работ ровно 40 уровней" % skill)
		var normal := student.work_ticks(skill, 100)
		for stat: int in CharacterData.SKILL_TRAITS[skill]:
			student.attributes.set_value(stat, 14)
			_check(student.work_ticks(skill, 100) < normal and student.skill_progress(skill) == 0,
				"%s — %s ускоряет работу без выдачи опыта" % [skill, CharacterAttributes.ATTRIBUTE_NAMES[stat]])
			student.attributes.set_value(stat, 10)

	character.first_name = "Альрик"
	character.last_name = "Каменев"
	character.age = 24.0
	character.position = Vector2(320, 640)

	_check(
		character.id == 1,
		"Уникальный идентификатор"
	)

	_check(
		character.get_full_name() == "Альрик Каменев",
		"Полное имя"
	)

	_check(
		character.get_life_stage() == CharacterData.LifeStage.ADULT,
		"Жизненный этап"
	)

	_check(
		character.get_cell() == Vector2i(10, 20),
		"Координаты клетки"
	)

	# Характеристики
	character.attributes.set_value(
		CharacterAttributes.Attribute.STRENGTH,
		15.0
	)

	_check(
		character.attributes.get_value(
			CharacterAttributes.Attribute.STRENGTH
		) == 15.0,
		"Установка характеристики"
	)

	_check(
		other.attributes.get_value(
			CharacterAttributes.Attribute.STRENGTH
		) == 10.0,
		"Независимость характеристик NPC"
	)

	# Потребности
	character.needs.modify(
		CharacterNeeds.Need.SATIETY,
		-30.0
	)

	_check(
		character.needs.get_value(
			CharacterNeeds.Need.SATIETY
		) == 70.0,
		"Изменение потребности"
	)

	_check(
		other.needs.get_value(
			CharacterNeeds.Need.SATIETY
		) == 100.0,
		"Независимость потребностей NPC"
	)

	character.needs.modify(
		CharacterNeeds.Need.SATIETY,
		-200.0
	)

	_check(
		character.needs.get_value(
			CharacterNeeds.Need.SATIETY
		) == 0.0,
		"Ограничение потребности"
	)

	_check(
		character.needs.is_critical(
			CharacterNeeds.Need.SATIETY
		),
		"Критическая потребность"
	)

	# Личность
	character.personality.set_value(
		CharacterPersonality.Trait.COURAGE,
		-70.0
	)

	_check(
		character.personality.get_trait_name(
			CharacterPersonality.Trait.COURAGE
		) == "Трусость",
		"Отрицательная черта характера"
	)

	character.personality.set_value(
		CharacterPersonality.Trait.DILIGENCE,
		80.0
	)

	_check(
		character.personality.get_trait_name(
			CharacterPersonality.Trait.DILIGENCE
		) == "Трудолюбие",
		"Положительная черта характера"
	)

	_check(
		other.personality.get_value(
			CharacterPersonality.Trait.DILIGENCE
		) == 0.0,
		"Независимость личности NPC"
	)

	# Навыки и знания
	character.improve_skill(&"gathering", 5.0)
	for invalid: float in [0.0, -1.0, NAN, INF]:
		character.improve_skill(&"gathering", invalid)
	_check(character.get_skill(&"gathering") == 5.0, "Некорректная практика не портит навык")
	character.learn(&"botany", 10.0)

	_check(
		character.get_skill(&"gathering") == 5.0,
		"Развитие навыка"
	)

	_check(
		character.get_knowledge(&"botany") == 10.0,
		"Получение знания"
	)

	_check(
		character.get_skill(&"botany") == 0.0,
		"Разделение навыков и знаний"
	)

	_check(
		other.get_skill(&"gathering") == 0.0,
		"Независимость навыков NPC"
	)

	# Здоровье
	character.take_damage(25.0)

	_check(
		character.health == 75.0,
		"Получение урона"
	)

	character.heal(10.0)

	_check(
		character.health == 85.0,
		"Восстановление здоровья"
	)

	character.take_damage(200.0)

	_check(
		not character.is_alive,
		"Смерть персонажа"
	)

	character.heal(100.0)

	_check(
		character.health == 0.0,
		"Запрет обычного лечения после смерти"
	)

	print("-----------------------------")
	print("Пройдено: ", _passed)
	print("Провалено: ", _failed)
	print("=============================")
	print("")

	return _failed == 0


# Проверка отдельного условия
func _check(condition: bool, test_name: String) -> void:

	if condition:
		_passed += 1
		print("[OK] ", test_name)

	else:
		_failed += 1
		push_error("[FAIL] " + test_name)
