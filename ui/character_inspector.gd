class_name CharacterInspector
extends CanvasLayer

const REFRESH_INTERVAL: float = 0.5
const ItemInventoryPanel = preload("res://ui/item_inventory_panel.gd")
var item_panel: ItemInventoryPanel

const TRAIT_NEGATIVE_COLOR := Color(1.0, 0.28, 0.28)
const TRAIT_NEUTRAL_COLOR := Color(0.95, 0.95, 0.95)
const TRAIT_POSITIVE_COLOR := Color(0.25, 0.95, 0.40)

var renderer: CharacterRenderer
var player_manager: PlayerManager
var behavior_system: NpcBehaviorSystem
var action_queue: ActionQueueSystem

var player_id: int = -1

var _panel: PanelContainer
var _label: RichTextLabel
var _scroll: ScrollContainer
var _inventory_label: Label
var _shown_inventory: InventoryData
var _shown_inventory_revision: int = -1

var _selected_character: CharacterData

var _refresh_elapsed: float = 0.0


func _ready() -> void:
	_create_interface()


func setup(
	new_renderer: CharacterRenderer,
	new_player_manager: PlayerManager,
	new_player_id: int
) -> void:
	renderer = new_renderer
	player_manager = new_player_manager
	player_id = new_player_id

	print("Инспектор персонажей подключён")


func set_behavior_system(
	new_behavior_system: NpcBehaviorSystem
) -> void:
	behavior_system = new_behavior_system


func setup_items(commands: CommandProcessor, simulation: SimulationRunner) -> void:
	item_panel = ItemInventoryPanel.new()
	item_panel.system = commands.items
	item_panel.runner = simulation
	item_panel.actions = commands.action_queue
	item_panel.player_id = player_id
	_inventory_label.get_parent().add_child(item_panel)
	_inventory_label.get_parent().move_child(item_panel, _inventory_label.get_index() + 1)


func _create_interface() -> void:
	_panel = PanelContainer.new()
	add_child(_panel)

	_panel.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT
	)

	_panel.offset_left = -360.0
	_panel.offset_right = -12.0
	_panel.offset_top = TimeControls.HEADER_BOTTOM

	var margin := MarginContainer.new()

	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)

	_panel.add_child(margin)

	_scroll = ScrollContainer.new()

	_scroll.custom_minimum_size = Vector2(320.0, 460.0)

	_scroll.horizontal_scroll_mode = (
		ScrollContainer.SCROLL_MODE_DISABLED
	)

	margin.add_child(_scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)

	var inventory_title := Label.new()
	inventory_title.text = "Инвентарь"
	content.add_child(inventory_title)

	_inventory_label = Label.new()
	_inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_inventory_label)

	_label = RichTextLabel.new()

	_label.bbcode_enabled = false
	_label.fit_content = true
	_label.scroll_active = false

	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	content.add_child(_label)

	_panel.hide()


func _input(event: InputEvent) -> void:
	if renderer == null:
		return

	if event is InputEventKey and not PlayerController.keyboard_is_blocked(get_viewport()):
		if event.pressed and not event.echo:
			if PlayerController.keyboard_position(event) == KEY_F1:
				show_player_character()
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(event: InputEvent) -> void:
	if renderer != null and event is InputEventMouseButton:
		if renderer.use_playtest_mouse_controls:
			return
		if not event.pressed:
			return

		if event.button_index != MOUSE_BUTTON_LEFT:
			return

		if _panel.visible:
			if _panel.get_global_rect().has_point(event.position):
				return

		var mouse_position: Vector2 = (
			renderer.get_local_mouse_position()
		)

		var character: CharacterData = renderer.find_character_at(
			mouse_position
		)

		if character != null:
			select_character(character)
		else:
			clear_selection()


func show_player_character() -> void:
	if player_manager == null:
		return

	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null:
		clear_selection()
		return

	select_character(character)


func select_character(character: CharacterData) -> void:
	if character == null:
		clear_selection()
		return

	var changed: bool = _selected_character != character

	_selected_character = character
	_refresh_elapsed = 0.0

	renderer.set_selected_character(character.id)

	_show_character(character)

	if changed:
		_scroll.scroll_vertical = 0

	print(
		"Выбран персонаж: ",
		character.get_full_name()
	)


func clear_selection() -> void:
	_selected_character = null

	if renderer != null:
		renderer.set_selected_character(-1)

	if _panel != null:
		_panel.hide()


func get_selected_character_id() -> int:
	if _selected_character == null:
		return -1

	return _selected_character.id


func get_activity_text(character: CharacterData) -> String:
	if character == null:
		return "Нет данных"

	if not character.is_alive:
		return "Мёртв"

	if action_queue != null:
		var queued_activity: String = action_queue.get_activity_text(character.id)
		if not queued_activity.is_empty():
			return queued_activity

	if behavior_system != null:
		return behavior_system.get_activity_text(character.id)

	return "Бездействует"


# Обновляем только открытый инспектор.
func _process(delta: float) -> void:
	if not visible or _panel == null or not _panel.visible:
		return

	if _selected_character == null:
		return

	_refresh_elapsed += delta

	if _refresh_elapsed < REFRESH_INTERVAL:
		return

	_refresh_elapsed = 0.0

	var old_scroll: int = _scroll.scroll_vertical

	_show_character(_selected_character)

	_scroll.set_deferred(
		"scroll_vertical",
		old_scroll
	)


func _show_character(character: CharacterData) -> void:
	_show_inventory(character.inventory)
	if item_panel != null:
		item_panel.show_actor(character, player_manager.get_controlled_character(player_id) == character)
	var lines: Array[String] = []

	lines.append("Навык сбора: " + _amount_text(character.get_skill(CharacterData.GATHERING_SKILL)))
	if character.last_gather_gain > 0.0:
		lines.append("Последний сбор: +%s (%s)" % [
			_amount_text(character.last_gather_gain),
			ResourceData.RESOURCE_NAMES[character.last_gather_resource].to_lower()
		])
	else:
		lines.append("1 ед. добычи даёт 1 ед. практики")
	lines.append("")
	lines.append("ИНФОРМАЦИЯ О ПЕРСОНАЖЕ")
	lines.append("")

	var controlled: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if controlled != null:
		if controlled.id == character.id:
			lines.append("ГЛАВНЫЙ ПЕРСОНАЖ")
			lines.append("")

	lines.append("Имя: " + character.get_full_name())
	lines.append("ID: " + str(character.id))
	lines.append("Раса: Человек")

	var sex_name: String = "Мужской"

	if character.sex == CharacterData.Sex.FEMALE:
		sex_name = "Женский"

	lines.append("Пол: " + sex_name)
	lines.append("Возраст: " + str(character.age))

	lines.append("")
	lines.append("=== СОСТОЯНИЕ ===")

	lines.append("Действие: " + get_activity_text(character))

	lines.append("Здоровье: " + str(character.health))

	lines.append(
		"Психическое здоровье: " + str(character.mental_health)
	)

	lines.append("Настроение: " + str(character.mood))

	lines.append("Позиция: " + str(character.position))

	lines.append("")
	lines.append("=== ХАРАКТЕРИСТИКИ ===")

	for attribute_id in range(
		CharacterAttributes.ATTRIBUTE_COUNT
	):
		var attribute_name: String = (
			CharacterAttributes.ATTRIBUTE_NAMES[attribute_id]
		)

		var attribute_value = character.attributes.get_value(
			attribute_id
		)

		lines.append(
			attribute_name + ": " + str(attribute_value)
		)

	lines.append("")
	lines.append("=== ПОТРЕБНОСТИ ===")

	for need_id in range(CharacterNeeds.NEED_COUNT):
		var need_name: String = (
			CharacterNeeds.NEED_NAMES[need_id]
		)

		var need_value: float = character.needs.get_display_value(
			need_id
		)

		lines.append(
			need_name + ": " + str(roundi(need_value)) + "%"
		)

	lines.append("")
	lines.append("=== ЧЕРТЫ ХАРАКТЕРА ===")

	_label.clear()
	_label.add_text("\n".join(lines) + "\n")

	# Цветные числовые значения черт характера.
	for trait_id in range(CharacterPersonality.TRAIT_COUNT):
		var trait_name: String = (
			CharacterPersonality.POSITIVE_NAMES[trait_id]
		)

		var trait_value: float = character.personality.get_value(
			trait_id
		)

		var value_text: String = "%.1f" % trait_value

		if trait_value > 0.0:
			value_text = "+" + value_text

		var value_color: Color = _get_trait_color(trait_value)

		_label.add_text(trait_name + ": ")

		_label.push_color(value_color)
		_label.add_text(value_text)
		_label.pop()

		_label.add_text("\n")

	lines.clear()

	for skill_id in character.skills:
		if skill_id != CharacterData.GATHERING_SKILL:
			if lines.is_empty():
				lines.append("\n=== ДРУГИЕ НАВЫКИ ===")
			lines.append(str(skill_id) + ": " + _amount_text(character.get_skill(skill_id)))

	lines.append("")
	lines.append("=== ЗНАНИЯ ===")

	if character.knowledge.is_empty():
		lines.append("Нет изученных знаний")
	else:
		for knowledge_id in character.knowledge:
			lines.append(
				str(knowledge_id)
				+ ": "
				+ str(character.get_knowledge(knowledge_id))
			)

	_label.add_text("\n".join(lines))

	_panel.show()


func _amount_text(value: float) -> String:
	var amount := String.num_scientific(value) if value > 0.0 and value < 0.000001 else str(value)
	return amount.trim_suffix(".0").replace(".", ",")


func _show_inventory(inventory: InventoryData) -> void:
	var revision: int = inventory.get_revision()
	if inventory == _shown_inventory and revision == _shown_inventory_revision:
		return
	_shown_inventory = inventory
	_shown_inventory_revision = revision
	if inventory.is_empty():
		_inventory_label.text = "Сырья нет"
		return

	var contents: Dictionary[int, float] = inventory.get_contents()
	var resource_ids: Array[int] = contents.keys()
	resource_ids.sort()
	var lines := PackedStringArray()
	for resource_type in resource_ids:
		var amount: float = contents[resource_type]
		var display_amount: String = _amount_text(amount)
		lines.append("%s: %s" % [InventoryData.kind_name(resource_type), display_amount])
	_inventory_label.text = "\n".join(lines)


func _get_trait_color(value: float) -> Color:
	var normalized: float = clampf(
		value / 100.0,
		-1.0,
		1.0
	)

	if normalized < 0.0:
		return TRAIT_NEUTRAL_COLOR.lerp(
			TRAIT_NEGATIVE_COLOR,
			absf(normalized)
		)

	return TRAIT_NEUTRAL_COLOR.lerp(
		TRAIT_POSITIVE_COLOR,
		normalized
	)
