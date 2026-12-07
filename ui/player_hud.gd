
class_name PlayerHUD
extends CanvasLayer

var player_manager: PlayerManager
var action_queue: ActionQueueSystem
var _simulation: SimulationRunner
var _last_action_error: String = ""
var _last_failure_tick: int = -1

var player_id: int = -1

var _panel: PanelContainer
var _name_label: Label
var _health_bar: ProgressBar
var _food_bar: ProgressBar
var _water_bar: ProgressBar
var _energy_bar: ProgressBar
var _hint_label: Label
var _eat_button: Button
var _rest_button: Button

var _refresh_timer: float = 0.0

const REFRESH_INTERVAL: float = 0.25


# Создание интерфейса
func _ready() -> void:

	layer = 3

	_panel = PanelContainer.new()

	add_child(_panel)

	_panel.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM
	)

	_panel.offset_left = -190.0
	_panel.offset_right = 190.0
	_panel.offset_top = -219.0
	_panel.offset_bottom = -12.0

	_panel.mouse_filter = (
		Control.MOUSE_FILTER_STOP
	)

	var margin := MarginContainer.new()

	margin.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	margin.add_theme_constant_override(
		"margin_left", 12
	)

	margin.add_theme_constant_override(
		"margin_right", 12
	)

	margin.add_theme_constant_override(
		"margin_top", 10
	)

	margin.add_theme_constant_override(
		"margin_bottom", 10
	)

	_panel.add_child(margin)

	var content := VBoxContainer.new()

	content.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_theme_constant_override(
		"separation", 5
	)

	margin.add_child(content)

	# Имя главного персонажа
	_name_label = Label.new()

	_name_label.text = "Главный персонаж"

	_name_label.add_theme_font_size_override(
		"font_size", 18
	)

	_name_label.add_theme_color_override(
		"font_color",
		Color("#ffd54f")
	)

	_name_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_child(_name_label)

	# Индикаторы состояния
	_health_bar = _create_stat_row(
		content,
		"Здоровье",
		Color("#b94c4c")
	)

	_food_bar = _create_stat_row(
		content,
		"Сытость",
		Color("#c39b49")
	)

	_water_bar = _create_stat_row(
		content,
		"Утоление жажды",
		Color("#4d91c9")
	)
	_water_bar.tooltip_text = "100% — жажда полностью утолена"

	_energy_bar = _create_stat_row(
		content,
		"Бодрость",
		Color("#62a66b")
	)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(actions)
	_eat_button = _create_action_button(actions, "Поесть", CharacterAction.ActionType.EAT)
	_rest_button = _create_action_button(actions, "Отдохнуть", CharacterAction.ActionType.REST)

	_hint_label = Label.new()

	_hint_label.text = (
		"F1 — информация о своём персонаже"
	)

	_hint_label.add_theme_font_size_override(
		"font_size", 12
	)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_hint_label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	content.add_child(_hint_label)


func _create_action_button(row: HBoxContainer, title: String, kind: int) -> Button:
	var button := Button.new()
	button.text = title
	button.tooltip_text = "Щелчок заменяет действия. Shift + щелчок добавляет в очередь."
	button.pressed.connect(func() -> void: _request_recovery(kind, Input.is_physical_key_pressed(KEY_SHIFT)))
	row.add_child(button)
	return button


func _request_recovery(kind: int, append: bool) -> void:
	var hero := player_manager.get_controlled_character(player_id)
	if hero != null:
		_simulation.enqueue_command(RecoveryCommand.new(player_id, hero.id, kind, append))


# Подключение игрока
func setup(
	new_player_manager: PlayerManager,
	new_player_id: int,
	actions: ActionQueueSystem,
	simulation: SimulationRunner
) -> void:

	player_manager = new_player_manager

	player_id = new_player_id
	action_queue = actions
	_simulation = simulation
	action_queue.action_failed.connect(_on_action_failed)
	simulation.command_resolved.connect(_on_command_resolved)

	_refresh()


func _on_action_failed(character_id: int, reason: String) -> void:
	var hero := player_manager.get_controlled_character(player_id)
	if hero != null and hero.id == character_id:
		_last_action_error = reason
		_last_failure_tick = _simulation.get_current_tick()


func _on_command_resolved(_sequence: int, issuer: int, accepted: bool, reason: String, tick: int) -> void:
	if issuer != player_id:
		return
	if not accepted:
		_last_action_error = reason
	elif _last_failure_tick != tick:
		_last_action_error = ""


# Создание индикатора состояния
func _create_stat_row(
	parent: VBoxContainer,
	stat_name: String,
	bar_color: Color
) -> ProgressBar:

	var row := HBoxContainer.new()

	row.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	parent.add_child(row)

	var label := Label.new()

	label.text = stat_name

	label.custom_minimum_size.x = 95.0

	label.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	row.add_child(label)

	var bar := ProgressBar.new()

	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0

	bar.show_percentage = true

	bar.custom_minimum_size = Vector2(
		220.0,
		20.0
	)

	bar.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	bar.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	var background_style := StyleBoxFlat.new()

	background_style.bg_color = Color(
		"#343840"
	)

	background_style.set_corner_radius_all(3)

	bar.add_theme_stylebox_override(
		"background",
		background_style
	)

	var fill_style := StyleBoxFlat.new()

	fill_style.bg_color = bar_color

	fill_style.set_corner_radius_all(3)

	bar.add_theme_stylebox_override(
		"fill",
		fill_style
	)

	row.add_child(bar)

	return bar


# Периодическое обновление интерфейса
func _process(delta: float) -> void:

	_refresh_timer += delta

	if _refresh_timer >= REFRESH_INTERVAL:

		_refresh_timer = 0.0

		_refresh()


# Обновление данных персонажа
func _refresh() -> void:

	if player_manager == null:

		return

	var character: CharacterData = (
		player_manager.get_controlled_character(
			player_id
		)
	)

	if character == null:

		_name_label.text = (
			"Нет живого управляемого персонажа"
		)

		_health_bar.value = 0.0
		_food_bar.value = 0.0
		_water_bar.value = 0.0
		_energy_bar.value = 0.0
		_hint_label.text = ""
		_eat_button.disabled = true
		_rest_button.disabled = true

		return

	_name_label.text = (
		character.get_full_name()
		+ " | "
		+ str(int(character.age))
		+ " лет"
	)

	_health_bar.value = character.health

	_food_bar.value = character.needs.get_value(
		CharacterNeeds.Need.SATIETY
	)

	_water_bar.value = character.needs.get_value(
		CharacterNeeds.Need.HYDRATION
	)

	_energy_bar.value = character.needs.get_value(
		CharacterNeeds.Need.ENERGY
	)
	_eat_button.disabled = false
	_rest_button.disabled = false
	var food: float = character.inventory.get_amount(RecoveryActionSystem.FOOD)
	_eat_button.text = "Поесть (%s)" % String.num_scientific(food)
	var activity: String = action_queue.get_activity_text(character.id)
	if activity.is_empty():
		activity = "Движение" if character.activity == CharacterData.Activity.MOVING else "Ожидание"
	_hint_label.text = activity if _last_action_error.is_empty() else (
		activity + " · " + _last_action_error
	)
