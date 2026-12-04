
class_name CharacterGenerator
extends RefCounted

# Временный набор мужских имён
const MALE_NAMES: Array[String] = [
	"Альрик",
	"Бран",
	"Эрик",
	"Роланд",
	"Гаррет",
	"Торен",
	"Леон",
	"Оскар",
	"Дариан",
	"Ренар",
	"Вальтер",
	"Арден",
	"Эдрик",
	"Рагнар",
	"Кай",
	"Мартен",
	"Лоран",
	"Гален",
	"Эдгар",
	"Феликс"
]

# Временный набор женских имён
const FEMALE_NAMES: Array[String] = [
	"Алина",
	"Элина",
	"Мира",
	"Лира",
	"Фрея",
	"Руна",
	"Астрид",
	"Эрика",
	"Лиана",
	"Селена",
	"Ария",
	"Нора",
	"Ингрид",
	"Тара",
	"Эйра",
	"Лана",
	"Роза",
	"Мара",
	"Вера",
	"Элла"
]

var _rng := RandomNumberGenerator.new()


# Инициализация генератора
func _init(generation_seed: int = 0) -> void:

	_rng.seed = generation_seed


# Создание стартовой группы
func generate_starting_group(
	registry: CharacterRegistry,
	world: WorldData,
	resources: ResourceData,
	count: int
) -> Array[CharacterData]:

	var result: Array[CharacterData] = []

	if count <= 0:

		return result

	var finder := SpawnLocationFinder.new()

	var center: Vector2i = finder.find_spawn_location(
		world,
		resources,
		count
	)

	if center == SpawnLocationFinder.INVALID_CELL:

		push_warning(
			"Не найдена подходящая стартовая территория"
		)

		return result

	var cells := finder.get_spawn_cells(
		world,
		center,
		count
	)

	if cells.size() < count:

		return result

	for i in range(count):

		var character: CharacterData = generate_character(
			registry,
			cells[i]
		)

		result.append(character)

	return result


# Генерация отдельного персонажа
func generate_character(
	registry: CharacterRegistry,
	cell: Vector2i
) -> CharacterData:

	var character: CharacterData = registry.create_character()

	# Раса
	character.race_id = &"human"

	# Пол
	if _rng.randi_range(0, 1) == 0:

		character.sex = CharacterData.Sex.MALE

	else:

		character.sex = CharacterData.Sex.FEMALE

	# Имя
	character.first_name = _generate_name(
		character.sex
	)

	# Фамилии пока отсутствуют
	character.last_name = ""

	# Возраст
	character.age = float(
		_rng.randi_range(18, 45)
	)

	# Координаты центра клетки
	character.position = (
		Vector2(cell) + Vector2(0.5, 0.5)
	) * WorldRenderer.TILE_SIZE

	# Индивидуальные характеристики
	for attribute_id in range(
		CharacterAttributes.ATTRIBUTE_COUNT
	):

		var value: float = float(
			_rng.randi_range(6, 14)
		)

		character.attributes.set_value(
			attribute_id,
			value
		)

	# Индивидуальные потребности
	for need_id in range(
		CharacterNeeds.NEED_COUNT
	):

		var value: float = float(
			_rng.randi_range(75, 100)
		)

		character.needs.set_value(
			need_id,
			value
		)

	# Индивидуальные черты характера
	for trait_id in range(
		CharacterPersonality.TRAIT_COUNT
	):

		var value: float = float(
			_rng.randi_range(-100, 100)
			+ _rng.randi_range(-100, 100)
		) / 2.0

		character.personality.set_value(
			trait_id,
			value
		)

	# Начальное состояние здоровья
	character.health = 100.0
	character.mental_health = 100.0

	character.mood = float(
		_rng.randi_range(65, 100)
	)

	return character


# Генерация имени
func _generate_name(sex_id: int) -> String:

	if sex_id == CharacterData.Sex.MALE:

		return MALE_NAMES[
			_rng.randi_range(0, MALE_NAMES.size() - 1)
		]

	return FEMALE_NAMES[
		_rng.randi_range(0, FEMALE_NAMES.size() - 1)
	]
