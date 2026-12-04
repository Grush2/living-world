
class_name CharacterRegistry
extends RefCounted

# Следующий свободный идентификатор
var _next_id: int = 1

# Хранилище всех персонажей
var _characters: Dictionary = {}


# Создание и регистрация персонажа
func create_character() -> CharacterData:

	var character := CharacterData.new(_next_id)

	_characters[_next_id] = character

	_next_id += 1

	return character


# Получение персонажа по ID
func get_character(character_id: int) -> CharacterData:

	return _characters.get(character_id, null) as CharacterData


# Проверка существования персонажа
func has_character(character_id: int) -> bool:

	return _characters.has(character_id)


# Получение всех персонажей
func get_all_characters() -> Array[CharacterData]:

	var result: Array[CharacterData] = []

	for character in _characters.values():

		result.append(character)

	return result


# Получение живых персонажей
func get_living_characters() -> Array[CharacterData]:

	var result: Array[CharacterData] = []

	for character in _characters.values():

		if character.is_alive:

			result.append(character)

	return result


# Общее количество зарегистрированных персонажей
func get_count() -> int:

	return _characters.size()


# Количество живых персонажей
func get_living_count() -> int:

	var count: int = 0

	for character in _characters.values():

		if character.is_alive:

			count += 1

	return count
