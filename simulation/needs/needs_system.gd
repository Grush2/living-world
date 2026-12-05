class_name NeedsSystem
extends RefCounted

const UPDATE_INTERVAL: float = 1.0

var character_registry: CharacterRegistry
var movement_system: MovementSystem

var world_seed: int
var _elapsed: float = 0.0


func _init(
	new_registry: CharacterRegistry,
	new_movement_system: MovementSystem,
	new_world_seed: int,
	initialize_new_game: bool = true
) -> void:
	character_registry = new_registry
	movement_system = new_movement_system
	world_seed = new_world_seed

	if initialize_new_game:
		_initialize_starting_population()


# Настраиваем начальное состояние новой игры.
func _initialize_starting_population() -> void:
	var characters := character_registry.get_living_characters()

	for character in characters:
		var needs: CharacterNeeds = character.needs

		if needs == null:
			continue

		var rng := RandomNumberGenerator.new()

		rng.seed = (
			world_seed
			^ character.id
			^ 538127
		)

		var satiety: float = rng.randf_range(75.0, 95.0)
		var hydration: float = rng.randf_range(75.0, 95.0)
		var energy: float = rng.randf_range(80.0, 100.0)

		# Не перезаписываем значения, если
		# генератор уже установил потребности.
		if needs.get_value(CharacterNeeds.Need.SATIETY) == 100.0:
			needs.set_value(
				CharacterNeeds.Need.SATIETY,
				satiety
			)

		if needs.get_value(CharacterNeeds.Need.HYDRATION) == 100.0:
			needs.set_value(
				CharacterNeeds.Need.HYDRATION,
				hydration
			)

		if needs.get_value(CharacterNeeds.Need.ENERGY) == 100.0:
			needs.set_value(
				CharacterNeeds.Need.ENERGY,
				energy
			)


# Возвращаем существующие потребности персонажа.
func get_needs(character_id: int) -> CharacterNeeds:
	var character: CharacterData = character_registry.get_character(
		character_id
	)

	if character == null:
		return null

	return character.needs


func get_state_count() -> int:
	var count: int = 0

	var characters := character_registry.get_living_characters()

	for character in characters:
		if character.needs != null:
			count += 1

	return count


func update(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_elapsed += delta

	if _elapsed + 0.000001 < UPDATE_INTERVAL:
		return

	var intervals: float = floorf(
		(_elapsed + 0.000001)
		/ UPDATE_INTERVAL
	)

	var elapsed_seconds: float = (
		intervals * UPDATE_INTERVAL
	)

	_elapsed = maxf(
		0.0,
		_elapsed - elapsed_seconds
	)

	var characters := character_registry.get_living_characters()

	for character in characters:
		var needs: CharacterNeeds = character.needs

		if needs == null:
			continue

		var moving: bool = movement_system.is_moving(
			character.id
		)

		needs.advance(
			elapsed_seconds,
			moving
		)
