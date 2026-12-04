
class_name CharacterInspector
extends CanvasLayer

var renderer: CharacterRenderer

var _panel: PanelContainer
var _label: Label

var _selected_character: CharacterData = null


# Создание интерфейса
func _ready() -> void:

	layer = 2

	_panel = PanelContainer.new()

	add_child(_panel)

	_panel.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT
	)

	_panel.offset_left = -302.0
	_panel.offset_right = -12.0
	_panel.offset_top = 12.0

	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var margin := MarginContainer.new()

	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)

	_panel.add_child(margin)

	var scroll := ScrollContainer.new()

	scroll.custom_minimum_size = Vector2(260, 380)

	scroll.horizontal_scroll_mode = (
		ScrollContainer.SCROLL_MODE_DISABLED
	)

	margin.add_child(scroll)

	_label = Label.new()

	_label.add_theme_font_size_override("font_size", 14)

	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_label.text = "Выбери персонажа на карте"

	scroll.add_child(_label)

	set_process_input(true)


# Подключение отображения персонажей
func setup(
	new_renderer: CharacterRenderer
) -> void:

	renderer = new_renderer

	print("Инспектор персонажей подключён")


# Обработка нажатия мыши
func _input(event: InputEvent) -> void:

	if renderer == null:

		return

	if not event is InputEventMouseButton:

		return

	if event.button_index != MOUSE_BUTTON_LEFT:

		return

	if not event.pressed:

		return

	# Не выбираем персонажей при нажатии на инспектор
	if _panel.get_global_rect().has_point(event.position):

		return

	# Переводим координаты мыши в координаты мира
	var mouse_position: Vector2 = (
		renderer.get_local_mouse_position()
	)

	print("Нажатие мыши: ", mouse_position)

	# Ищем персонажа под курсором
	_selected_character = renderer.find_character_at(
		mouse_position
	)

	if _selected_character != null:

		renderer.set_selected_character(
			_selected_character.id
		)

		_show_character(_selected_character)

		print(
			"Выбран персонаж: ",
			_selected_character.get_full_name(),
			" | ID: ",
			_selected_character.id
		)

		get_viewport().set_input_as_handled()

	else:

		renderer.set_selected_character(-1)

		_label.text = "Выбери персонажа на карте"

		print("Персонаж под курсором не найден")


# Отображение информации
func _show_character(
	character: CharacterData
) -> void:

	var lines := PackedStringArray()

	lines.append("ПЕРСОНАЖ")
	lines.append("")

	lines.append(
		"Имя: " + character.get_full_name()
	)

	lines.append(
		"ID: " + str(character.id)
	)

	lines.append("Раса: Человек")

	var sex_name: String = "Мужчина"

	if character.sex == CharacterData.Sex.FEMALE:

		sex_name = "Женщина"

	lines.append("Пол: " + sex_name)

	lines.append(
		"Возраст: " + str(int(character.age))
	)

	lines.append(
		"Клетка: " + str(character.get_cell())
	)

	lines.append("")

	lines.append(
		"Здоровье: %.0f%%" % character.health
	)

	lines.append(
		"Психическое здоровье: %.0f%%"
		% character.mental_health
	)

	lines.append(
		"Настроение: %.0f%%" % character.mood
	)

	lines.append("")
	lines.append("ХАРАКТЕРИСТИКИ")

	for attribute_id in range(
		CharacterAttributes.ATTRIBUTE_COUNT
	):

		lines.append(
			"%s: %.0f" % [
				CharacterAttributes.ATTRIBUTE_NAMES[attribute_id],
				character.attributes.get_value(attribute_id)
			]
		)

	lines.append("")
	lines.append("ПОТРЕБНОСТИ")

	for need_id in range(
		CharacterNeeds.NEED_COUNT
	):

		lines.append(
			"%s: %.0f%%" % [
				CharacterNeeds.NEED_NAMES[need_id],
				character.needs.get_value(need_id)
			]
		)

	lines.append("")
	lines.append("ЧЕРТЫ ХАРАКТЕРА")

	var expressed_traits: int = 0

	for trait_id in range(
		CharacterPersonality.TRAIT_COUNT
	):

		var value: float = character.personality.get_value(
			trait_id
		)

		if absf(value) >= 30.0:

			lines.append(
				"%s: %.0f" % [
					character.personality.get_trait_name(trait_id),
					absf(value)
				]
			)

			expressed_traits += 1

	if expressed_traits == 0:

		lines.append("Нет выраженных черт")

	lines.append("")
	lines.append("НАВЫКИ")

	if character.skills.is_empty():

		lines.append("Нет приобретённых навыков")

	else:

		for skill_id in character.skills:

			lines.append(
				"%s: %.1f" % [
					str(skill_id),
					character.get_skill(skill_id)
				]
			)

	lines.append("")
	lines.append("ЗНАНИЯ")

	if character.knowledge.is_empty():

		lines.append("Нет приобретённых знаний")

	else:

		for knowledge_id in character.knowledge:

			lines.append(
				"%s: %.1f" % [
					str(knowledge_id),
					character.get_knowledge(knowledge_id)
				]
			)

	_label.text = "\n".join(lines)
