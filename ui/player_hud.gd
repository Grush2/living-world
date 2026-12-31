
class_name PlayerHUD
extends CanvasLayer

const FirstSessionGuide = preload("res://ui/first_session_guide.gd")
const Construction = preload("res://simulation/world/construction_system.gd")
const PersonalPolicyCommand = preload("res://simulation/commands/personal_policy_command.gd")
var guide := FirstSessionGuide.new()
var _guide_controls: PlayerController
var _guide_panel: PanelContainer
var _guide_label: Label
var _guide_button: Button
var guide_context: String = "":
	set(value):
		if guide_context == value:
			return
		guide_context = value
		if _guide_controls != null:
			_show_guide(player_manager.get_controlled_character(player_id))
var _completed_hints: Dictionary[String, bool] = {}
var _notice_until := 0
var _dismissed_hints: Dictionary[String, bool] = {}
var _policy_button: Button
var _policy_dialog: AcceptDialog
var _policy_scroll := ScrollContainer.new()
var policy_content: VBoxContainer
var _policy_checks: Dictionary[int, CheckBox] = {}
var _policy_sliders: Dictionary[int, HSlider] = {}
var _work_rows := VBoxContainer.new()
var _work_order: Array[int] = PersonalPolicyCommand.TASKS.duplicate()
var _task_controls: Dictionary[int, HBoxContainer] = {}
var _routine_rows: Dictionary[int, Control] = {}
var _hours: Dictionary[int, OptionButton] = {}
var _policy_labels: Array[Callable] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		for refresh in _policy_labels:
			refresh.call()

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
	_panel.offset_top = -264.0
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
		CharacterNeeds.NEED_NAMES[CharacterNeeds.Need.HYDRATION],
		Color("#4d91c9")
	)
	_water_bar.tooltip_text = "100% — жажда полностью утолена, 0% — сильная жажда"

	_energy_bar = _create_stat_row(
		content,
		"Бодрость",
		Color("#62a66b")
	)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(actions)
	_rest_button = _create_action_button(actions, "Отдохнуть", CharacterAction.ActionType.REST)
	_guide_button = Button.new()
	_guide_button.toggle_mode = true
	_guide_button.text = "Подсказки"
	_guide_button.tooltip_text = "Показывать подсказки для первой игры"
	_guide_button.toggled.connect(_on_guide_toggled)
	actions.add_child(_guide_button)
	_policy_button = Button.new()
	_policy_button.text = "Поведение героя"
	_policy_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(_policy_button)
	_policy_button.pressed.connect(_open_policy_dialog)
	_create_policy_dialog()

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
	_create_guide_panel()


func _create_guide_panel() -> void:
	_guide_panel = PanelContainer.new()
	add_child(_guide_panel)
	_guide_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_guide_panel.offset_left = -192.0
	_guide_panel.offset_right = 192.0
	_guide_panel.offset_top = 92.0
	_guide_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_panel.hide()
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_guide_panel.add_child(margin)
	_guide_label = Label.new()
	_guide_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(content)
	content.add_child(_guide_label)
	var close := Button.new()
	close.text = "guide.close"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	content.add_child(close)
	close.pressed.connect(_dismiss_guide)


func bind_guide(controller: PlayerController, saved_flags: int) -> void:
	_guide_controls = controller
	controller.tutorial_panel = _guide_panel
	action_queue.branch_work_finished.connect(_on_bundle_completed)
	guide.flags = saved_flags & FirstSessionGuide.SAVED_FLAGS
	_guide_button.set_pressed_no_signal(guide.is_enabled())
	controller.cell_actions_opened.connect(_on_cell_actions_opened)
	_refresh()


func _on_cell_actions_opened(missing_bundles: bool) -> void:
	guide.menu_opened(missing_bundles)
	_refresh()


func _on_guide_toggled(enabled: bool) -> void:
	guide.set_enabled(enabled)
	if enabled:
		_dismissed_hints.clear()
	_refresh()


func _on_rest_completed(character_id: int) -> void:
	var hero := player_manager.get_controlled_character(player_id)
	if hero != null and hero.id == character_id:
		guide.rest_completed()


func _on_bundle_completed(actor_id: int) -> void:
	var hero := player_manager.get_controlled_character(player_id)
	if hero != null and actor_id == hero.id:
		complete_hint("guide.optional_tool")
		complete_hint("guide.use_tool")


func complete_hint(key: String) -> void:
	if _completed_hints.has(key):
		return
	_completed_hints[key] = true
	if _guide_panel.visible and _guide_label.text == tr(key):
		_notice_until = Time.get_ticks_msec() + 1250
		_guide_label.text = tr("guide.done")
		_guide_label.modulate = Color("#99efad")


func _dismiss_guide() -> void:
	_notice_until = 0
	_dismissed_hints[_guide_label.text] = true
	_guide_panel.hide()


func _show_guide(character: CharacterData) -> void:
	if character == null or _guide_controls == null:
		_guide_panel.hide()
		return
	if guide.is_enabled() and Time.get_ticks_msec() < _notice_until:
		return
	_guide_label.modulate = Color.WHITE
	var recovery := action_queue.get_recovery_action(character.id)
	var resting := recovery != null and recovery.action_type == CharacterAction.ActionType.REST
	var hint := guide.message(
		character.needs.get_value(CharacterNeeds.Need.ENERGY), resting,
		character.inventory.has_amount(ResourceData.ResourceType.WOOD, 1.0),
		character.inventory.has_amount(InventoryData.PREPARED_BRANCHES, 1.0), _guide_controls.follow_controls
	)
	if _guide_controls.follow_controls and guide.is_enabled() and (hint != tr("guide.rest") or _dismissed_hints.has(hint)):
		var context := guide_context
		if _guide_controls.placing_hut and _guide_controls._suggest:
			context = "guide.no_sites" if _guide_controls.recommended.is_empty() else "guide.green_sites"
		if not context.is_empty():
			hint = "" if _completed_hints.has(context) else tr(context)
	if _guide_label.text != hint:
		_guide_label.text = hint
	_guide_panel.visible = not hint.is_empty() and not _dismissed_hints.has(hint)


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


func _create_policy_dialog() -> void:
	_policy_dialog = AcceptDialog.new()
	_policy_dialog.title = "policy.title"
	_policy_dialog.exclusive = true
	_policy_dialog.get_ok_button().hide()
	_policy_dialog.close_requested.connect(_apply_policy_dialog)
	add_child(_policy_dialog)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 310
	policy_content = content
	content.add_theme_constant_override("separation", 4)
	_policy_scroll.custom_minimum_size = Vector2(335, 340)
	_policy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_policy_dialog.add_child(_policy_scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_policy_scroll.add_child(content)
	_policy_heading(content, "policy.needs")
	_add_policy_row(content, CharacterAction.ActionType.EAT, "policy.eat", "policy.satiety")
	_add_policy_row(content, CharacterAction.ActionType.DRINK, "policy.drink", "policy.hydration")
	_add_policy_row(content, CharacterAction.ActionType.REST, "policy.rest", "policy.energy")
	content.add_child(HSeparator.new())
	_policy_heading(content, "policy.priority")
	content.add_child(_work_rows)
	_work_rows.add_theme_constant_override("separation", 2)
	_add_policy_row(content, PersonalPolicyCommand.PLANT_STOCK, "stock.food", "")
	_add_policy_row(content, PersonalPolicyCommand.WOOD_STOCK, "stock.wood", "")
	_add_policy_row(content, PersonalPolicyCommand.STONE_STOCK, "stock.stone", "")
	var build := CheckBox.new()
	build.text = "policy.build"
	build.tooltip_text = "policy.build_help"
	_policy_checks[PersonalPolicyCommand.BUILD] = build
	_task_row(PersonalPolicyCommand.BUILD).add_child(build)
	_refresh_order()
	content.add_child(HSeparator.new())
	_policy_heading(content, "policy.night")
	var hours := HBoxContainer.new()
	content.add_child(hours)
	_add_hour(hours, PersonalPolicyCommand.SLEEP_HOUR, "policy.from")
	_add_hour(hours, PersonalPolicyCommand.WAKE_HOUR, "policy.to")
	_routine_toggle(content, PersonalPolicyCommand.NIGHT_REST, "policy.sleep")
	_routine_toggle(content, PersonalPolicyCommand.NIGHT_FIRE, "policy.fire")
	_policy_heading(content, "policy.learned")
	for kind: int in [PersonalPolicyCommand.BUNDLES, PersonalPolicyCommand.TIMBER]:
		var group := VBoxContainer.new()
		_routine_rows[kind] = group
		content.add_child(group)
		_add_policy_row(group, kind, "stock.bundles" if kind == PersonalPolicyCommand.BUNDLES else "stock.timber", "")
	_routine_toggle(content, PersonalPolicyCommand.CHOPPER, "policy.chopper")
	_routine_toggle(content, PersonalPolicyCommand.DRILL, "policy.drill")
	for kind in _policy_checks:
		_policy_checks[kind].toggled.connect(_toggle_policy.bind(kind))
	for kind in _policy_sliders:
		_policy_sliders[kind].value_changed.connect(_change_threshold.bind(kind))


func _add_hour(row: Control, kind: int, title: String) -> void:
	var label := Label.new()
	label.text = title
	row.add_child(label)
	var hour := OptionButton.new()
	row.add_child(hour)
	for i in 24:
		hour.add_item("%02d:00" % i)
	_hours[kind] = hour
	hour.item_selected.connect(func(value: int) -> void: _send_policy(kind, true, value))


func _routine_toggle(content: Control, kind: int, title: String) -> void:
	var check := CheckBox.new()
	check.text = title
	check.add_theme_font_size_override("font_size", 14)
	content.add_child(check)
	_routine_rows[kind] = check
	_policy_checks[kind] = check


func _refresh_unlocks(player: PlayerData) -> void:
	for kind: int in PersonalPolicyCommand.UNLOCKS:
		_routine_rows[kind].visible = player.has_automation(PersonalPolicyCommand.UNLOCKS[kind])


func _task_row(kind: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	_task_controls[kind] = row
	_work_rows.add_child(row)
	var index := Label.new()
	index.custom_minimum_size.x = 16
	row.add_child(index)
	for direction: int in [-1, 1]:
		var button := Button.new()
		button.text = "↑" if direction < 0 else "↓"
		button.custom_minimum_size.x = 26
		button.pressed.connect(_move_priority.bind(kind, direction))
		row.add_child(button)
	return row


func _move_priority(kind: int, direction: int) -> void:
	var position := _work_order.find(kind)
	var next := position + direction
	if next < 0 or next >= _work_order.size():
		return
	_work_order[position] = _work_order[next]
	_work_order[next] = kind
	_refresh_order()
	_send_policy(PersonalPolicyCommand.PRIORITIES, false, -1, _work_order)


func _refresh_order() -> void:
	for i in _work_order.size():
		var row := _task_controls[_work_order[i]]
		_work_rows.move_child(row, i)
		(row.get_child(0) as Label).text = str(i + 1)
		(row.get_child(1) as Button).disabled = i == 0
		(row.get_child(2) as Button).disabled = i == _work_order.size() - 1


func _policy_heading(content: VBoxContainer, key: String) -> void:
	var label := Label.new()
	label.text = key
	label.add_theme_color_override("font_color", Color("#ecca87"))
	content.add_child(label)


func _add_policy_row(content: VBoxContainer, kind: int, title: String, format: String) -> void:
	var stock := kind < 0
	if PersonalPolicyCommand.STOCK_RESOURCES.has(kind):
		var group := VBoxContainer.new()
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation", 0)
		_task_row(kind).add_child(group)
		content = group
	var row := HBoxContainer.new()
	content.add_child(row)
	if not stock:
		var check := CheckBox.new()
		check.text = title
		check.add_theme_font_size_override("font_size", 14)
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(check)
		_policy_checks[kind] = check
	var description := Label.new()
	description.add_theme_font_size_override("font_size", 14)
	row.add_child(description)
	var slider := HSlider.new()
	slider.min_value = 0 if stock else PersonalPolicyCommand.MIN_DEFICIT
	slider.max_value = PersonalPolicyCommand.MAX_PLANT_STOCK if stock else PersonalPolicyCommand.MAX_DEFICIT
	slider.step = 1
	content.add_child(slider)
	_policy_sliders[kind] = slider
	var refresh := func() -> void:
		var value := int(slider.value)
		if stock:
			var template := tr("stock.off") if value == 0 else tr("stock.target")
			description.text = template.format({"resource": tr(title), "amount": value})
		else:
			description.text = tr(format).format({"percent": value})
	slider.value_changed.connect(func(_value: float) -> void:
		refresh.call()
	)
	_policy_labels.append(refresh)
	refresh.call()


func _send_policy(kind: int, enabled: bool, value := -1, order: Array[int] = []) -> void:
	var actor := player_manager.get_controlled_character(player_id)
	if actor != null:
		_simulation.enqueue_command(PersonalPolicyCommand.new(player_id, actor.id, kind, enabled, value, order))


func _toggle_policy(enabled: bool, kind: int) -> void:
	_send_policy(kind, enabled, int(enabled) if kind < 0 else -1)


func _change_threshold(value: float, kind: int) -> void:
	_send_policy(kind, false, int(value) if kind < 0 else 100 - int(value))


func _apply_policy_dialog() -> void:
	_policy_dialog.hide()


func _open_policy_dialog() -> void:
	load_policy_controls()
	var height := mini(670, int(get_viewport().get_visible_rect().size.y) - 64)
	_policy_dialog.popup_centered(Vector2i(362, height))


func load_policy_controls() -> void:
	var player := player_manager.get_player(player_id)
	if player == null:
		return
	_work_order.assign(player.work_order)
	_refresh_order()
	for kind in _policy_checks:
		if kind < 0:
			_policy_checks[kind].set_pressed_no_signal(player.routines.get(kind, 0) > 0)
			continue
		_policy_checks[kind].set_pressed_no_signal((player.personal_policy & (1 << kind)) != 0)
		if not _policy_sliders.has(kind):
			continue
		var deficit := player.policy_deficits[kind - CharacterAction.ActionType.EAT]
		_policy_sliders[kind].set_value_no_signal(100 - deficit)
	for kind: int in PersonalPolicyCommand.STOCK_RESOURCES:
		_policy_sliders[kind].set_value_no_signal(player.stock_targets[PersonalPolicyCommand.STOCK_RESOURCES[kind]])
	for kind in _hours:
		_hours[kind].select(player.routines.get(kind, PersonalPolicyCommand.DEFAULTS[kind]))
	for kind: int in [PersonalPolicyCommand.BUNDLES, PersonalPolicyCommand.TIMBER]:
		_policy_sliders[kind].set_value_no_signal(player.routines.get(kind, 0))
	for refresh in _policy_labels:
		refresh.call()
	_refresh_unlocks(player)


func attach_policy_controls(parent: Control) -> void:
	load_policy_controls()
	policy_content.reparent(parent, false)


func release_policy_controls() -> void:
	_apply_policy_dialog()
	policy_content.reparent(_policy_scroll, false)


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
	action_queue.rest_completed.connect(_on_rest_completed)
	simulation.command_resolved.connect(_on_command_resolved)

	_refresh()


func _on_action_failed(character_id: int, reason: String) -> void:
	var hero := player_manager.get_controlled_character(player_id)
	if hero != null and hero.id == character_id:
		_last_action_error = reason
		_last_failure_tick = _simulation.get_current_tick()
		if reason.begins_with(Construction.NEED_MORE_BUNDLES):
			guide.needs_bundles = true


func _on_command_resolved(_sequence: int, issuer: int, accepted: bool, reason: String, tick: int) -> void:
	if issuer != player_id:
		return
	if not accepted:
		_last_action_error = reason
		if reason == Construction.NEED_FIRST_BUNDLE:
			guide.needs_bundles = true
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
	_show_guide(character)
	if policy_content.is_visible_in_tree() and player_manager.get_player(player_id) != null:
		_refresh_unlocks(player_manager.get_player(player_id))

	if character == null:
		_policy_button.disabled = true

		_name_label.text = (
			"Нет живого управляемого персонажа"
		)

		_health_bar.value = 0.0
		_food_bar.value = 0.0
		_water_bar.value = 0.0
		_energy_bar.value = 0.0
		_hint_label.text = ""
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
	_rest_button.disabled = false
	_policy_button.disabled = false
	var activity: String = action_queue.get_activity_text(character.id)
	if activity.is_empty():
		activity = "Движение" if character.activity == CharacterData.Activity.MOVING else "Ожидание"
	_hint_label.text = activity if _last_action_error.is_empty() else (
		activity + " · " + _last_action_error
	)
