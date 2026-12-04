
class_name PlayerManagerTest
extends RefCounted

var _passed: int = 0
var _failed: int = 0


# Запуск тестов
func run() -> bool:

	_passed = 0
	_failed = 0

	print("")
	print("=== NPC-003: ТЕСТЫ ИГРОКА ===")

	var registry := CharacterRegistry.new()

	var first_character := registry.create_character()
	var second_character := registry.create_character()
	var third_character := registry.create_character()

	var manager := PlayerManager.new(registry)

	var first_player := manager.create_player(
		"Игрок 1"
	)

	var second_player := manager.create_player(
		"Игрок 2"
	)

	# Тест 1
	_check(
		first_player.id == 1,
		"Первый идентификатор игрока"
	)

	# Тест 2
	_check(
		second_player.id == 2,
		"Уникальные идентификаторы игроков"
	)

	# Тест 3
	_check(
		manager.get_player_count() == 2,
		"Количество игроков"
	)

	# Тест 4
	_check(
		not first_player.has_character(),
		"Отсутствие начальной привязки"
	)

	# Тест 5
	_check(
		manager.assign_character(
			first_player.id,
			first_character.id
		),
		"Привязка игрока к персонажу"
	)

	# Тест 6
	_check(
		manager.get_controlled_character(
			first_player.id
		) == first_character,
		"Получение управляемого персонажа"
	)

	# Тест 7
	_check(
		manager.is_character_controlled(
			first_character.id
		),
		"Определение управляемого персонажа"
	)

	# Тест 8
	_check(
		not manager.assign_character(
			second_player.id,
			first_character.id
		),
		"Запрет двойного управления"
	)

	# Тест 9
	_check(
		manager.assign_character(
			second_player.id,
			second_character.id
		),
		"Независимое управление вторым игроком"
	)

	# Тест 10
	_check(
		not manager.assign_character(
			first_player.id,
			9999
		),
		"Запрет управления отсутствующим персонажем"
	)

	# Тест 11
	_check(
		not manager.assign_character(
			9999,
			third_character.id
		),
		"Запрет привязки отсутствующего игрока"
	)

	# Тест 12
	_check(
		manager.release_character(
			second_player.id
		)
		and not second_player.has_character()
		and not manager.is_character_controlled(
			second_character.id
		),
		"Снятие привязки персонажа"
	)

	# Подготавливаем проверку смерти
	first_player.unlocked_automation[
		&"test_automation"
	] = true

	first_character.improve_skill(
		&"gathering",
		15.0
	)

	first_character.die()

	# Тест 13
	_check(
		manager.get_controlled_character(
			first_player.id
		) == null
		and not manager.is_character_controlled(
			first_character.id
		),
		"Прекращение управления после смерти"
	)

	# Тест 14
	_check(
		not manager.assign_character(
			second_player.id,
			first_character.id
		),
		"Запрет управления мёртвым персонажем"
	)

	# Тест 15
	var reassigned: bool = manager.assign_character(
		first_player.id,
		third_character.id
	)

	_check(
		reassigned
		and first_player.has_automation(
			&"test_automation"
		)
		and third_character.get_skill(
			&"gathering"
		) == 0.0,
		"Сохранение автоматизации без передачи навыков"
	)

	print("-----------------------------")
	print("Пройдено: ", _passed)
	print("Провалено: ", _failed)
	print("=============================")
	print("")

	return _failed == 0


# Проверка отдельного условия
func _check(
	condition: bool,
	test_name: String
) -> void:

	if condition:

		_passed += 1

		print("[OK] ", test_name)

	else:

		_failed += 1

		push_error("[FAIL] " + test_name)
