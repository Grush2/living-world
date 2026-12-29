class_name NeedsInspector
extends CanvasLayer

const REFRESH_INTERVAL: float = 0.25
const MAX_LIST_CHARACTERS: int = 100

var needs_system: NeedsSystem

var character_registry: CharacterRegistry
var player_manager: PlayerManager

var resource_inspector: ResourceInspector
var character_inspector: CharacterInspector

var player_id: int

var _panel: PanelContainer
var _character_selector: OptionButton
var _priority_label: Label
var _activity_label: Label

var _bars: Array[ProgressBar] = []
var _character_ids: Array[int] = []

var _refresh_elapsed: float = 0.0

var _saved_inspectors: Array[InspectorState] = []


class InspectorState:
	var inspector: CanvasLayer
	var was_visible: bool
	var was_processing_input: bool
	var was_processing_unhandled_input: bool


func setup(
	new_needs_system: NeedsSystem,
	new_registry: CharacterRegistry,
	new_player_manager: PlayerManager,
	new_player_id: int,
	new_resource_inspector: ResourceInspector,
	new_character_inspector: CharacterInspector
) -> void:
	needs_system = new_needs_system
	character_registry = new_registry
	player_manager = new_player_manager
	player_id = new_player_id

	resource_inspector = new_resource_inspector
	character_inspector = new_character_inspector

	layer = 20

	_create_interface()

	print("Инспектор потребностей подключён")


func _create_interface() -> void:
	_panel = PanelContainer.new()
	add_child(_panel)

	_panel.position = Vector2(12.0, 120.0)

	_panel.custom_minimum_size = Vector2(360.0, 0.0)

	# Непрозрачный фон.
	var panel_style := StyleBoxFlat.new()

	panel_style.bg_color = Color(0.08, 0.10, 0.12, 1.0)

	panel_style.corner_radius_top_left = 8
	panel_style.corner_radius_top_right = 8
	panel_style.corner_radius_bottom_left = 8
	panel_style.corner_radius_bottom_right = 8

	_panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)

	var margin := MarginContainer.new()

	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)

	_panel.add_child(margin)

	var content := VBoxContainer.new()

	content.add_theme_constant_override("separation", 8)

	margin.add_child(content)

	var title := Label.new()

	title.text = "Потребности персонажей"

	title.add_theme_font_size_override("font_size", 20)

	content.add_child(title)

	_character_selector = OptionButton.new()

	_character_selector.item_selected.connect(
		_on_character_selected
	)

	content.add_child(_character_selector)

	# Текущее действие.
	_activity_label = Label.new()

	_activity_label.text = "Действие: —"

	_activity_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	content.add_child(_activity_label)

	content.add_child(HSeparator.new())

	for need in range(CharacterNeeds.NEED_COUNT):
		_create_need_bar(
			content,
			CharacterNeeds.NEED_NAMES[need]
		)

	content.add_child(HSeparator.new())

	_priority_label = Label.new()
	_priority_label.text = "Нет срочных потребностей"

	content.add_child(_priority_label)

	var close_button := Button.new()

	close_button.text = "Закрыть (F4)"

	close_button.pressed.connect(_close_panel)

	content.add_child(close_button)

	_panel.hide()


func _create_need_bar(
	parent: VBoxContainer,
	need_name: String
) -> void:
	var row := HBoxContainer.new()

	parent.add_child(row)

	var label := Label.new()

	label.text = need_name

	label.custom_minimum_size = Vector2(155.0, 0.0)

	row.add_child(label)

	var bar := ProgressBar.new()

	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.step = 0.1

	bar.custom_minimum_size = Vector2(140.0, 22.0)

	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	bar.show_percentage = true

	row.add_child(bar)

	_bars.append(bar)


func _unhandled_input(event: InputEvent) -> void:
	if _panel == null:
		return

	if event is InputEventKey:
		if not event.pressed or event.echo or PlayerController.keyboard_is_blocked(get_viewport()):
			return

		if PlayerController.keyboard_position(event) == KEY_F4:
			_toggle_panel()

			get_viewport().set_input_as_handled()

		elif PlayerController.keyboard_position(event) == KEY_F1:
			if _panel.visible:
				_close_panel()

				if character_inspector != null:
					character_inspector.show_player_character()

				get_viewport().set_input_as_handled()


func _toggle_panel() -> void:
	if _panel.visible:
		_close_panel()
	else:
		_open_panel()


func _open_panel() -> void:
	_hide_other_inspectors()

	_populate_characters()

	_panel.show()

	_refresh_panel()


func _close_panel() -> void:
	_panel.hide()

	_restore_other_inspectors()


# Временно скрываем остальные инспекторы.
func _hide_other_inspectors() -> void:
	_saved_inspectors.clear()

	_hide_inspector(resource_inspector)
	_hide_inspector(character_inspector)


func _hide_inspector(inspector: CanvasLayer) -> void:
	if inspector == null:
		return

	var state := InspectorState.new()

	state.inspector = inspector
	state.was_visible = inspector.visible

	state.was_processing_input = (
		inspector.is_processing_input()
	)

	state.was_processing_unhandled_input = (
		inspector.is_processing_unhandled_input()
	)

	_saved_inspectors.append(state)

	inspector.hide()

	inspector.set_process_input(false)
	inspector.set_process_unhandled_input(false)


func _restore_other_inspectors() -> void:
	for state in _saved_inspectors:
		if not is_instance_valid(state.inspector):
			continue

		state.inspector.visible = state.was_visible

		state.inspector.set_process_input(
			state.was_processing_input
		)

		state.inspector.set_process_unhandled_input(
			state.was_processing_unhandled_input
		)

	_saved_inspectors.clear()


# Заполняем список персонажей.
func _populate_characters() -> void:
	_character_selector.clear()
	_character_ids.clear()

	var controlled: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if controlled != null and controlled.is_alive:
		_add_character(controlled.id, true)

	# Получаем ID персонажа, выбранного через ЛКМ.
	var preferred_id: int = -1

	if character_inspector != null:
		preferred_id = character_inspector.get_selected_character_id()

	# Выбранный NPC должен попадать в список
	# даже при большом населении.
	if preferred_id >= 0:
		if not _character_ids.has(preferred_id):
			var preferred: CharacterData = (
				character_registry.get_character(preferred_id)
			)

			if preferred != null and preferred.is_alive:
				_add_character(preferred.id, false)

	var characters := character_registry.get_living_characters()

	for character in characters:
		if _character_ids.size() >= MAX_LIST_CHARACTERS:
			break

		if _character_ids.has(character.id):
			continue

		_add_character(character.id, false)

	# Выбираем NPC, отмеченного через ЛКМ.
	# Если никто не выбран, показываем главного персонажа.
	if not _character_ids.is_empty():
		var preferred_index: int = _character_ids.find(
			preferred_id
		)

		_character_selector.select(
			maxi(0, preferred_index)
		)


func _add_character(
	character_id: int,
	is_player: bool
) -> void:
	var label: String

	if is_player:
		label = "Главный персонаж #%d" % character_id
	else:
		label = "Житель #%d" % character_id

	_character_selector.add_item(label)
	_character_ids.append(character_id)


func _on_character_selected(index: int) -> void:
	# Обе панели наблюдают одного персонажа. Иначе при следующем F4
	# список восстановит прежний выбор с карты вместо выбранного здесь NPC.
	if character_inspector != null and index >= 0 and index < _character_ids.size():
		var character := character_registry.get_character(_character_ids[index])
		if character != null and character.is_alive:
			character_inspector.select_character(character)
	_refresh_panel()


func _process(delta: float) -> void:
	if _panel == null or not _panel.visible:
		return

	_refresh_elapsed += delta

	if _refresh_elapsed >= REFRESH_INTERVAL:
		_refresh_elapsed = 0.0
		_refresh_panel()


# Обновляем потребности выбранного персонажа.
func _refresh_panel() -> void:
	var selected_index: int = _character_selector.selected

	if selected_index < 0:
		_clear_values("Нет доступных персонажей")
		return

	if selected_index >= _character_ids.size():
		_clear_values("Персонаж не найден")
		return

	var character_id: int = _character_ids[selected_index]

	var character: CharacterData = character_registry.get_character(
		character_id
	)

	if character == null or not character.is_alive:
		_clear_values("Персонаж недоступен")
		return

	var needs: CharacterNeeds = needs_system.get_needs(
		character_id
	)

	if needs == null:
		_clear_values("Нет данных о потребностях")
		return

	# Отображаем реальное действие персонажа.
	if character_inspector != null:
		_activity_label.text = (
			"Действие: "
			+ character_inspector.get_activity_text(character)
		)

	# Обновляем значения и цвет шкал.
	for need in range(CharacterNeeds.NEED_COUNT):
		_bars[need].value = needs.get_display_value(need)

		var bar_color := Color.WHITE

		match needs.get_urgency(need):
			CharacterNeeds.Urgency.HIGH:
				bar_color = Color(1.0, 0.85, 0.4)

			CharacterNeeds.Urgency.CRITICAL:
				bar_color = Color(1.0, 0.45, 0.45)

		_bars[need].modulate = bar_color

	var priority: int = needs.get_most_urgent_need()

	match priority:
		CharacterNeeds.Need.SATIETY:
			_priority_label.text = "Приоритет: найти еду"

		CharacterNeeds.Need.HYDRATION:
			_priority_label.text = "Приоритет: найти воду"

		CharacterNeeds.Need.ENERGY:
			_priority_label.text = "Приоритет: отдохнуть"

		_:
			if priority == CharacterNeeds.NO_NEED:
				_priority_label.text = "Нет срочных потребностей"
			else:
				_priority_label.text = (
					"Приоритет: "
					+ CharacterNeeds.NEED_NAMES[priority]
				)


func _clear_values(message: String) -> void:
	for bar in _bars:
		bar.value = 0.0
		bar.modulate = Color.WHITE

	_priority_label.text = message

	_activity_label.text = "Действие: —"
