
class_name PlayerManager
extends RefCounted

signal character_owner_changed(character_id: int)

# Реестр жителей мира
var registry: CharacterRegistry

# Следующий идентификатор игрока
var _next_player_id: int = 1

# Все зарегистрированные игроки
var _players: Dictionary = {}

# Привязки персонажей к игрокам
var _character_owners: Dictionary = {}


# Подключение реестра персонажей
func _init(
	new_registry: CharacterRegistry
) -> void:

	registry = new_registry


# Создание игрока
func create_player(
	player_name: String = "Игрок"
) -> PlayerData:

	var player := PlayerData.new(
		_next_player_id,
		player_name
	)

	_players[player.id] = player

	_next_player_id += 1

	return player


# Получение игрока по ID
func get_player(player_id: int) -> PlayerData:

	return _players.get(
		player_id,
		null
	) as PlayerData


# Количество игроков
func get_player_count() -> int:

	return _players.size()


# Привязка игрока к персонажу
func assign_character(
	player_id: int,
	character_id: int
) -> bool:

	var player: PlayerData = get_player(
		player_id
	)

	if player == null:

		return false

	var character: CharacterData = (
		registry.get_character(character_id)
	)

	if character == null:

		return false

	if not character.is_alive:

		return false

	# Проверяем, не управляет ли персонажем
	# другой игрок
	var owner_id: int = int(
		_character_owners.get(
			character_id,
			-1
		)
	)

	if owner_id != -1 and owner_id != player_id:

		return false

	var previous_id: int = player.controlled_character_id
	if previous_id == character_id:
		return true

	# Убираем предыдущую привязку
	if player.has_character():

		_character_owners.erase(
			player.controlled_character_id
		)

	# Создаём новую привязку
	player.controlled_character_id = character_id

	_character_owners[character_id] = player_id
	if previous_id != -1:
		character_owner_changed.emit(previous_id)
	character_owner_changed.emit(character_id)

	return true


# Получение управляемого персонажа
func get_controlled_character(
	player_id: int
) -> CharacterData:

	var player: PlayerData = get_player(
		player_id
	)

	if player == null:

		return null

	if not player.has_character():

		return null

	var character: CharacterData = (
		registry.get_character(
			player.controlled_character_id
		)
	)

	if character == null:

		return null

	if not character.is_alive:

		return null

	return character


# Проверка управления персонажем
func is_character_controlled(
	character_id: int
) -> bool:

	var owner_id: int = get_character_owner(
		character_id
	)

	return owner_id != -1


# Получение ID владельца управления
func get_character_owner(
	character_id: int
) -> int:

	var character: CharacterData = (
		registry.get_character(character_id)
	)

	if character == null:

		return -1

	if not character.is_alive:

		return -1

	return int(
		_character_owners.get(
			character_id,
			-1
		)
	)


# Снятие привязки
func release_character(
	player_id: int
) -> bool:

	var player: PlayerData = get_player(
		player_id
	)

	if player == null:

		return false

	if not player.has_character():

		return false

	var previous_id: int = player.controlled_character_id
	_character_owners.erase(previous_id)

	player.controlled_character_id = -1
	character_owner_changed.emit(previous_id)

	return true
