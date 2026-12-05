class_name ReproducibilityTest
extends RefCounted

const SEED: int = 981518787
const SIZE := Vector2i(128, 128)
const POPULATION: int = 8

var passed: int = 0
var failed: int = 0


func run() -> bool:
	passed = 0
	failed = 0
	var first := WorldGenerator.new().generate(SIZE.x, SIZE.y, SEED)
	var second := WorldGenerator.new().generate(SIZE.x, SIZE.y, SEED)
	var different := WorldGenerator.new().generate(SIZE.x, SIZE.y, SEED + 1)
	var cells: int = SIZE.x * SIZE.y
	_check(first != second and first.width == SIZE.x and first.height == SIZE.y
		and second.width == SIZE.x and second.height == SIZE.y, "Независимые миры заданного размера")
	_check(first.elevation.size() == cells and first.elevation == second.elevation, "Одинаковые высоты")
	_check(first.terrain.size() == cells and first.terrain == second.terrain, "Одинаковый рельеф")
	_check(first.biome.size() == cells and first.biome == second.biome, "Одинаковые биомы")
	_check(first.temperature.size() == cells and first.temperature == second.temperature, "Одинаковая температура")
	_check(first.moisture.size() == cells and first.moisture == second.moisture, "Одинаковая влажность")
	_check(first.elevation != different.elevation and first.terrain != different.terrain,
		"Другой seed меняет высоты и рельеф")

	var first_resources := ResourceGenerator.new().generate(first)
	var second_resources := ResourceGenerator.new().generate(second)
	_check(first_resources != second_resources
		and first_resources.amounts.size() == cells * ResourceData.RESOURCE_COUNT
		and first_resources.amounts.count(0.0) < first_resources.amounts.size()
		and first_resources.amounts == second_resources.amounts, "Одинаковые начальные запасы по клеткам")
	_check(first_resources.capacities == second_resources.capacities
		and first_resources.fertility == second_resources.fertility, "Одинаковые ёмкости и плодородие")

	var first_registry := CharacterRegistry.new()
	var second_registry := CharacterRegistry.new()
	var first_group := CharacterGenerator.new(SEED ^ 86420).generate_starting_group(
		first_registry, first, first_resources, POPULATION)
	var second_group := CharacterGenerator.new(SEED ^ 86420).generate_starting_group(
		second_registry, second, second_resources, POPULATION)
	var full_groups: bool = first_group.size() == POPULATION and second_group.size() == POPULATION
	_check(full_groups, "Обе стартовые группы созданы полностью")
	if not full_groups:
		return false

	var first_snapshots: Array[Dictionary] = []
	var second_snapshots: Array[Dictionary] = []
	for index in range(POPULATION):
		first_snapshots.append(_snapshot(first_group[index]))
		second_snapshots.append(_snapshot(second_group[index]))
	_check(first_group[0] != second_group[0] and first_snapshots == second_snapshots,
		"Воспроизводятся стартовые персонажи, характеристики, потребности и черты")

	var first_needs := NeedsSystem.new(first_registry, MovementSystem.new(first, first_registry), SEED)
	var second_needs := NeedsSystem.new(second_registry, MovementSystem.new(second, second_registry), SEED)
	first_snapshots.clear()
	second_snapshots.clear()
	for index in range(POPULATION):
		first_snapshots.append(_snapshot(first_group[index]))
		second_snapshots.append(_snapshot(second_group[index]))
	_check(first_needs.get_state_count() == POPULATION and second_needs.get_state_count() == POPULATION
		and first_snapshots == second_snapshots, "Воспроизводятся состояния после инициализации потребностей")
	return failed == 0


func _snapshot(character: CharacterData) -> Dictionary:
	var attributes := PackedFloat64Array()
	var needs := PackedFloat64Array()
	var traits := PackedFloat64Array()
	for index in range(CharacterAttributes.ATTRIBUTE_COUNT):
		attributes.append(character.attributes.get_value(index))
	for index in range(CharacterNeeds.NEED_COUNT):
		needs.append(character.needs.get_value(index))
	for index in range(CharacterPersonality.TRAIT_COUNT):
		traits.append(character.personality.get_value(index))
	return {
		"id": character.id,
		"first_name": character.first_name,
		"last_name": character.last_name,
		"race": character.race_id,
		"sex": character.sex,
		"age": character.age,
		"position": character.position,
		"alive": character.is_alive,
		"activity": character.activity,
		"health": character.health,
		"mental_health": character.mental_health,
		"mood": character.mood,
		"attributes": attributes,
		"needs": needs,
		"traits": traits,
	}


func _check(condition: bool, test_name: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", test_name)
	else:
		failed += 1
		push_error("[FAIL] " + test_name)
