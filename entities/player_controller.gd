class_name PlayerController
extends Node2D

signal cell_actions_opened(missing_bundles: bool)

var placing_hut := false
var _placement_kind := -1
var _hover_point := Vector2.INF
var _next_hover := 0.0
const NO_SITE := ActionQueueSystem.ConstructionSystem.NO_SITE
var recommended: Array[Vector2i] = []
var _ghost := Vector2i(-1, -1)
var _ghost_error := ""
var _show_ghost := false
var _suggest := false
var _origin := Vector2i(-1, -1)

var player_manager: PlayerManager
var tutorial_panel: Control
var survival_panel: Control
var simulation: SimulationRunner
var action_queue: ActionQueueSystem
var movement_system: MovementSystem
var character_renderer: CharacterRenderer

var player_id: int = -1
const ContextInputTrace = preload("res://entities/context_input_trace.gd")
var context_trace: ContextInputTrace
var _cell_menu: PopupMenu
var _transfer_target_id: int = -1
var _choosing_transfer_item: bool = false
var item_system: CommandProcessor.ItemSystem
var _menu_cell: Vector2i
var _menu_tree := Vector2i(-1, -1)
var _tree_atlas: Texture2D
var _tree_mask := BitMap.new()
var _menu_append: bool
var _menu_anchor: Vector2
var _selection_shift: bool
var _pointer := Vector2(-1, -1)
var _pointer_shift: bool
var _context_hint: Label
var _hover_cell := Vector2i(-1, -1)
var _hover_action: String
const MENU_MOVE: int = 100
const MENU_DRINK: int = 101
const MENU_PLACE_HUT: int = 102
const MENU_WORK_HUT: int = 103
const MENU_REMOVE_HUT: int = 104
const MENU_REST_HUT: int = 105
const Order = preload("res://simulation/commands/survival_command.gd")
const MENU_SURVIVAL := 110
const SURVIVAL_OPTIONS := {
	Order.CUT: "Срубить сухой сук", Order.FEED: "Подбросить ветку · 1 мин огня",
	Order.LOG: "Подложить сук · 4 мин огня", Order.COOK: "Запечь ягоды · 1 порция",
	Order.LIGHT: "Разжечь снова",
}
var _remove_dialog: ConfirmationDialog
var _remove_cell: Vector2i
var _remove_site: ActionQueueSystem.ConstructionSystem.Site
signal play_mode_changed(active: bool)

var follow_controls: bool = false:
	set(value):
		var changed := follow_controls != value
		follow_controls = value
		if changed:
			cancel_placement()
			play_mode_changed.emit(value)
		if is_instance_valid(character_renderer):
			character_renderer.use_playtest_mouse_controls = value
		_invalidate_pointer()
var _last_context_action: int = -1


func setup(
	new_player_manager: PlayerManager,
	new_simulation: SimulationRunner,
	new_action_queue: ActionQueueSystem,
	new_movement_system: MovementSystem,
	new_character_renderer: CharacterRenderer,
	new_player_id: int
) -> void:
	player_manager = new_player_manager
	simulation = new_simulation
	action_queue = new_action_queue
	movement_system = new_movement_system
	character_renderer = new_character_renderer
	player_id = new_player_id

	movement_system.movement_started.connect(_on_movement_changed)
	movement_system.movement_finished.connect(_on_movement_changed)
	movement_system.movement_blocked.connect(_on_movement_blocked)
	movement_system.position_changed.connect(_on_position_changed)

	action_queue.queue_changed.connect(_on_movement_changed)
	simulation.command_resolved.connect(_on_command_resolved)
	var hints := CanvasLayer.new()
	hints.layer = 10
	add_child(hints)
	# Держим меню в экранном слое, чтобы масштаб карты не менял размер пунктов.
	_cell_menu = PopupMenu.new()
	hints.add_child(_cell_menu)
	_remove_dialog = ConfirmationDialog.new()
	_remove_dialog.title = "Удалить постройку?"
	_remove_dialog.get_ok_button().text = "Удалить"
	_remove_dialog.get_cancel_button().text = "Отмена"
	_remove_dialog.confirmed.connect(_confirm_build_removal)
	hints.add_child(_remove_dialog)
	_cell_menu.id_pressed.connect(_on_menu_selected)
	_cell_menu.window_input.connect(_on_menu_input)
	_cell_menu.popup_hide.connect(_invalidate_pointer)
	if context_trace != null:
		_cell_menu.about_to_popup.connect(_trace_popup.bind("POPUP_ABOUT_TO_OPEN"))
		_cell_menu.visibility_changed.connect(_trace_popup.bind("POPUP_VISIBILITY"))
		_cell_menu.size_changed.connect(_trace_popup.bind("POPUP_SIZE_CHANGED"))
		_cell_menu.popup_hide.connect(_trace_popup.bind("POPUP_HIDE"))
		_trace_popup("CONTROLLER_READY")
	_cell_menu.size_changed.connect(_place_menu)
	get_viewport().size_changed.connect(_place_menu)
	get_window().mouse_exited.connect(_invalidate_pointer)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.hide()
	hints.add_child(panel)
	_context_hint = Label.new()
	_context_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_context_hint)

	print("Контроллер игрока подключён")


func _input(event: InputEvent) -> void:
	if context_trace != null and event is InputEventKey:
		_trace_key("_input", event)
	if _cell_menu == null:
		return
	if event is InputEventMouse:
		_pointer = event.position
	if (_cell_menu != null and _cell_menu.visible and event is InputEventMouseButton and event.pressed
		and not Rect2(Vector2(_cell_menu.position), Vector2(_cell_menu.size)).has_point(
			_menu_transform() * event.position)):
		if context_trace != null:
			context_trace.record("POPUP_CLOSE_REQUEST", {"reason": "outside_click_in_root", "point": str(event.position)})
		get_viewport().set_input_as_handled()
		_cell_menu.hide()
		return
	if event is InputEventWithModifiers:
		_pointer_shift = event.shift_pressed
		if event is InputEventKey and keyboard_position(event) == KEY_SHIFT:
			_pointer_shift = event.pressed
	if (not event is InputEventKey or _cell_menu.visible or keyboard_is_blocked(get_viewport())
		or event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		if context_trace != null and event is InputEventKey:
			var reason: String = "popup_already_visible" if _cell_menu.visible else (
				"text_or_modal_focus" if keyboard_is_blocked(get_viewport()) else "ctrl_alt_or_meta")
			context_trace.record("KEY_DECISION", {"result": reason})
		return
	if placing_hut and event.pressed and keyboard_position(event) == KEY_ESCAPE:
		cancel_placement()
		get_viewport().set_input_as_handled()
		return
	if is_keyboard_action_pressed(event, &"world_context_menu"):
		cancel_placement()
		var point: Vector2 = _pointer_position()
		if get_viewport().get_visible_rect().has_point(point) and not _pointer_over_ui(point):
			if context_trace != null:
				context_trace.record("KEY_DECISION", {"result": "open_menu"})
			get_viewport().set_input_as_handled()
			_open_cell_menu(point, event.shift_pressed)
		elif context_trace != null:
			context_trace.record("KEY_DECISION", {"result": "outside_viewport" if not get_viewport().get_visible_rect().has_point(point) else "pointer_over_ui"})
	elif is_keyboard_action_pressed(event, &"world_stop"):
		if context_trace != null:
			context_trace.record("KEY_DECISION", {"result": "stop"})
		get_viewport().set_input_as_handled()
		_stop_movement()
	elif context_trace != null:
		context_trace.record("KEY_DECISION", {"result": "released" if not event.pressed else ("echo" if event.echo else "no_matching_action")})


func _unhandled_input(event: InputEvent) -> void:
	if context_trace != null and event is InputEventKey:
		_trace_key("_unhandled_input", event)
	if player_manager == null:
		return
	if _cell_menu.visible:
		return
	if placing_hut and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_placement()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var target_cell := _to_cell(make_canvas_position_local(event.position))
			var builder := player_manager.get_controlled_character(player_id)
			if builder != null and _placement_error(builder, target_cell).is_empty():
				var option := MENU_PLACE_HUT if _placement_kind < 0 else MENU_SURVIVAL + _placement_kind
				cancel_placement()
				_request_action(option, target_cell, false)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var cell := _building_cell_at(make_canvas_position_local(event.position))
		if cell != ActionQueueSystem.ConstructionSystem.NO_SITE:
			_open_cell_menu(event.position, event.shift_pressed, cell)
			get_viewport().set_input_as_handled()
			return
		if _open_character_menu(event.position):
			get_viewport().set_input_as_handled()
			return
	if follow_controls and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_request_primary(make_canvas_position_local(event.position), event.shift_pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_open_cell_menu(event.position, event.shift_pressed)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"world_context_primary"):
		var point: Vector2 = event.position if event is InputEventMouse else _pointer_position()
		var target: Vector2 = make_canvas_position_local(point)
		if event is InputEventWithModifiers and event.ctrl_pressed:
			_open_cell_menu(point, event.shift_pressed)
		else:
			_request_primary(target, _pointer_shift)
	else:
		return
	get_viewport().set_input_as_handled()


func _pointer_position() -> Vector2:
	return get_viewport().get_mouse_position() if _pointer.x < 0.0 else _pointer


func _invalidate_pointer() -> void:
	_pointer = Vector2(-1, -1)


func _pointer_over_ui(point: Vector2) -> bool:
	var control: Control = get_viewport().gui_get_hovered_control()
	while control != null:
		var local_point: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * point
		if control.is_visible_in_tree() and Rect2(Vector2.ZERO, control.size).has_point(local_point):
			return true
		control = control.get_parent_control()
	return false


static func keyboard_is_blocked(viewport: Viewport) -> bool:
	var control: Control = viewport.gui_get_focus_owner()
	if control is LineEdit or control is TextEdit:
		return true
	for window: Window in viewport.get_tree().get_nodes_in_group(&"gameplay_input_modal"):
		if window.visible and window.get_parent_viewport() == viewport:
			return true
	return false


static func is_keyboard_action_pressed(event: InputEventKey, action: StringName) -> bool:
	if not event.pressed or event.echo:
		return false
	if event.is_action_pressed(action):
		return true
	if not keyboard_has_logical_only_code(event) or event.keycode == KEY_NONE:
		return false
	# Некоторые источники Windows передают виртуальную клавишу без скан-кода.
	for binding in InputMap.action_get_events(action):
		if binding is InputEventKey and binding.physical_keycode != KEY_NONE:
			var physical: Key = binding.physical_keycode
			if event.keycode == physical or event.keycode == DisplayServer.keyboard_get_keycode_from_physical(physical):
				return true
	return false


static func keyboard_has_logical_only_code(event: InputEventKey) -> bool:
	# В Windows виртуальное нажатие без скан-кода может прийти как физическая Pause.
	return (event.physical_keycode == KEY_NONE
		or (event.physical_keycode == KEY_PAUSE and event.keycode != KEY_PAUSE))


static func keyboard_position(event: InputEventKey) -> Key:
	return event.keycode if keyboard_has_logical_only_code(event) else event.physical_keycode


func _to_cell(target: Vector2) -> Vector2i:
	return Vector2i((target / MovementSystem.TILE_SIZE).floor())


static func quantity(value: float) -> String:
	return str(floori(value))


func _default_action(cell: Vector2i) -> int:
	if action_queue.drinking != null and action_queue.drinking.world.get_water_type(cell) != WorldData.WaterType.NONE:
		return MENU_DRINK
	return MENU_MOVE


func _request_primary(target: Vector2, append: bool) -> void:
	var hit := _ground_target(target) if follow_controls else Vector3i(_to_cell(target).x, _to_cell(target).y, -1)
	var cell := Vector2i(hit.x, hit.y)
	var option := hit.z if hit.z >= 0 else _primary_action(cell)
	if option >= 0:
		_request_action(option, cell, append)


func _primary_action(cell: Vector2i) -> int:
	var fallback := _default_action(cell)
	if not follow_controls:
		return fallback
	if action_queue.construction.sites.has(cell):
		var work := MENU_REST_HUT if action_queue.construction.sites[cell].is_complete() else MENU_WORK_HUT
		if _preview_error(work, cell).is_empty():
			return work
	if action_queue.survival != null:
		if action_queue.survival.hearths.has(cell) and not action_queue.survival.fires.has(cell):
			if _preview_error(MENU_SURVIVAL + Order.LIGHT, cell).is_empty():
				return MENU_SURVIVAL + Order.LIGHT
		if action_queue.survival.fires.has(cell):
			for kind: int in [_last_context_action - MENU_SURVIVAL, Order.FEED, Order.LOG, Order.COOK]:
				if kind in [Order.FEED, Order.LOG, Order.COOK] and _preview_error(MENU_SURVIVAL + kind, cell).is_empty():
					return MENU_SURVIVAL + kind
	var available: Array[int] = []
	if _preview_error(MENU_MOVE, cell).is_empty():
		available.append(MENU_MOVE)
	if fallback == MENU_DRINK and _preview_error(MENU_DRINK, cell).is_empty():
		available.append(MENU_DRINK)
	for resource_type: int in GatherSystem.ACTION_NAMES:
		if action_queue.gathering != null and _preview_error(resource_type, cell).is_empty():
			available.append(resource_type)
	if _last_context_action == MENU_SURVIVAL + Order.CUT and _preview_error(_last_context_action, cell).is_empty():
		return _last_context_action
	if available.has(_last_context_action):
		return _last_context_action
	if character_renderer != null:
		for kind: int in GatherSystem.ACTION_NAMES:
			if available.has(kind):
				return kind
	if available.has(fallback):
		return fallback
	return available.front() if not available.is_empty() else -1


func _preview_error(option: int, cell: Vector2i) -> String:
	if option >= MENU_SURVIVAL:
		var actor := player_manager.get_controlled_character(player_id)
		return action_queue.survival.reason(actor, option - MENU_SURVIVAL, cell)
	var center: Vector2 = GatherSystem.cell_center(cell)
	if option == MENU_MOVE:
		return "" if movement_system.is_position_walkable(center) else "Непроходимая клетка"
	if option == MENU_PLACE_HUT:
		return action_queue.construction.placement_error(cell)
	if option == MENU_REMOVE_HUT:
		var actor := player_manager.get_controlled_character(player_id)
		return action_queue.construction.removal_error(actor.id, cell) if actor != null else "Нет управляемого персонажа"
	if option == MENU_REST_HUT:
		var actor := player_manager.get_controlled_character(player_id)
		if actor == null:
			return "Нет управляемого персонажа"
		var reason := action_queue.construction.hut_rest_error(actor.id, cell)
		if not reason.is_empty():
			return reason
		return "Бодрость уже полная" if actor.needs.get_value(CharacterNeeds.Need.ENERGY) >= 100.0 else ""
	if option == MENU_WORK_HUT:
		var site: ActionQueueSystem.ConstructionSystem.Site = action_queue.construction.sites.get(cell)
		if site == null or site.is_complete():
			return "Нет незавершённой стройплощадки"
		var actor := player_manager.get_controlled_character(player_id)
		if (site.bundles < ActionQueueSystem.ConstructionSystem.BUNDLES_REQUIRED
			and (actor == null or not actor.inventory.has_amount(InventoryData.PREPARED_BRANCHES, 1.0))):
			return "Нужны связки"
		return ""
	if option == MENU_DRINK:
		var drinking: DrinkSystem = action_queue.drinking
		var reason: String = drinking.source_error(cell)
		if not reason.is_empty():
			return reason
		for offset in WaterMap.DIRECTIONS:
			if drinking.valid_shore(cell, cell + offset):
				return ""
		return "Нет проходимой клетки у берега"
	return action_queue.gathering.validate(cell, option)


func start_fire_placement(recommend: bool = false, permanent: bool = false) -> void:
	begin_placement(recommend)
	if placing_hut:
		_placement_kind = Order.HEARTH if permanent else Order.LIGHT


func _placement_error(actor: CharacterData, cell: Vector2i) -> String:
	if _placement_kind >= 0:
		return action_queue.survival.reason(actor, _placement_kind, cell)
	return action_queue.construction.route_error(actor, cell)


func begin_placement(suggest: bool) -> void:
	if not follow_controls:
		return
	recommended.clear()
	_placement_kind = -1
	placing_hut = true
	_suggest = suggest
	_origin = Vector2i(-1, -1)
	_show_ghost = false
	if not action_queue.construction.site_changed.is_connected(_site_changed):
		action_queue.construction.site_changed.connect(_site_changed)


func _site_changed(_cell: Vector2i) -> void:
	_origin = Vector2i(-1, -1)


func cancel_placement() -> void:
	if not placing_hut:
		return
	_placement_kind = -1
	placing_hut = false
	recommended.clear()
	_show_ghost = false
	queue_redraw()


func _placement_hint(cell: Vector2i) -> String:
	var actor := player_manager.get_controlled_character(player_id)
	if actor == null:
		cancel_placement()
		return ""
	var origin := actor.get_cell(MovementSystem.TILE_SIZE)
	if origin != _origin:
		_origin = origin
		_show_ghost = false
		if _suggest and _placement_kind >= 0:
			recommended = action_queue.survival.recommend_fires(actor, _placement_kind)
		elif _suggest:
			recommended = action_queue.construction.recommend_huts(actor, action_queue.gathering.resources, action_queue.drinking)
	if not _show_ghost or cell != _ghost:
		_ghost = cell
		_show_ghost = true
		_ghost_error = _placement_error(actor, cell)
		queue_redraw()
	var label := "Разметить шалаш"
	if _placement_kind >= 0:
		label = "Построить очаг" if _placement_kind == Order.HEARTH else "Развести костёр"
	return (label if _ghost_error.is_empty() else _ghost_error) + "\nEsc — отменить"


func _draw_placement() -> void:
	if not placing_hut:
		return
	for cell in recommended:
		var rect := Rect2(GatherSystem.cell_center(cell) - Vector2(15, 15), Vector2(30, 30))
		draw_rect(rect, Color("#55ef6380"))
		draw_rect(rect, Color("#abff88"), false, 2.0)
	if _show_ghost:
		var foot := GatherSystem.cell_center(_ghost)
		var color := Color("#ffe4a3") if _ghost_error.is_empty() else Color("#ff5146")
		if _placement_kind >= 0:
			var coals := preload("res://assets/characters/survival/coals.png")
			var flame := preload("res://assets/characters/survival/flame_a.png")
			draw_texture_rect(coals, Rect2(foot - Vector2(12, 6), Vector2(24, 13)), false, Color(color, 0.74))
			draw_texture_rect(flame, Rect2(foot - Vector2(9, 20), Vector2(18, 20)), false, Color(color, 0.8))
			return
		var roof := foot + Vector2(0, -20)
		var left := foot + Vector2(-13, 6)
		var right := foot + Vector2(13, 6)
		draw_colored_polygon(PackedVector2Array([left, roof, right]), Color(color, 0.56))
		draw_polyline(PackedVector2Array([left, roof, right, left]), color, 1.6)
		draw_polyline(PackedVector2Array([foot + Vector2(-5, 6), foot + Vector2(0, -10), foot + Vector2(5, 6)]), color, 1.2)


func _process(_delta: float) -> void:
	if _context_hint == null:
		return
	var panel: Control = _context_hint.get_parent()
	var point: Vector2 = _pointer_position()
	var viewport: Viewport = get_viewport()
	if (_cell_menu.visible or _pointer_over_ui(point)
		or not viewport.get_visible_rect().has_point(point)):
		if _show_ghost:
			_show_ghost = false
			queue_redraw()
		panel.hide()
		return
	var local := make_canvas_position_local(point)
	var label: String
	if placing_hut:
		label = _placement_hint(_to_cell(local))
	else:
		_next_hover -= _delta
		if _next_hover <= 0.0 or local.distance_squared_to(_hover_point) > 0.25 or _hover_action.is_empty():
			_next_hover = 0.12
			_hover_point = local
			var hit := _ground_target(local) if follow_controls else Vector3i(_to_cell(local).x, _to_cell(local).y, -1)
			_hover_cell = Vector2i(hit.x, hit.y)
			var option := hit.z if hit.z >= 0 else _primary_action(_hover_cell)
			_hover_action = "Недоступно"
			if option >= 0 and _preview_error(option, _hover_cell).is_empty():
				match option:
					MENU_MOVE: _hover_action = "Переместиться"
					MENU_DRINK: _hover_action = "Попить воды"
					MENU_WORK_HUT: _hover_action = "Строить"
					MENU_REST_HUT: _hover_action = "Отдохнуть в шалаше"
					_: _hover_action = SURVIVAL_OPTIONS[option - MENU_SURVIVAL] if option >= MENU_SURVIVAL else GatherSystem.ACTION_NAMES[option]
			var actor := _visible_actor_at(local)
			if actor != null:
				_hover_action = "%s · %s · Ур. %d\n%s" % [actor.get_full_name(), actor.profession_title(), actor.total_level(), _hover_action]
		label = _hover_hint_text(_hover_cell)
	if _context_hint.text != label:
		_context_hint.text = label
		panel.reset_size()
	var end: Vector2 = viewport.get_visible_rect().end - panel.get_combined_minimum_size()
	panel.position = (point + Vector2(16, 20)).clamp(Vector2.ZERO, end.max(Vector2.ZERO))
	if placing_hut:
		panel.position = Vector2(end.x - 12, end.y - 86)
		if panel.get_global_rect().grow(28).has_point(point):
			panel.position.y = TimeControls.HEADER_BOTTOM
	var hint_bounds := Rect2(panel.position, panel.get_combined_minimum_size())
	for overlay: Control in [tutorial_panel, survival_panel]:
		if is_instance_valid(overlay) and overlay.is_visible_in_tree() and hint_bounds.intersects(overlay.get_global_rect()):
			panel.hide()
			return
	panel.show()


func _visible_actor_at(local: Vector2) -> CharacterData:
	if character_renderer == null or not character_renderer.is_visible_in_tree():
		return null
	var best: CharacterData
	var depth := -INF
	for actor in character_renderer._visible_actors:
		var foot := character_renderer.visual_position(actor)
		if foot.y <= depth or action_queue.is_inside_hut(actor.id):
			continue
		var height := 1.25 * MovementSystem.TILE_SIZE if character_renderer.illustrated else 1.75 * MovementSystem.TILE_SIZE
		if Rect2(foot - Vector2(height * 0.2, height), Vector2(height * 0.4, height + 3)).has_point(local):
			best = actor
			depth = foot.y
	return best


func _hover_hint_text(cell: Vector2i) -> String:
	var label: String = _hover_action
	if _pointer_shift:
		label += " · в очередь"
	var site := action_queue.construction.describe(cell)
	if not site.is_empty():
		label += "\n" + site
	var gathering: GatherSystem = action_queue.gathering if action_queue != null else null
	if gathering != null and gathering.resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WILD_FOOD) >= 1.0:
		label += "\nЕсть спелые ягоды"
	if action_queue.survival != null and action_queue.survival.fires.has(cell):
		label += "\n" + _fire_title(cell)
	elif action_queue.survival != null and action_queue.survival.hearths.has(cell):
		label += "\nОстывший очаг"
	return label


func _request_action(option: int, cell: Vector2i, append: bool) -> void:
	var character: CharacterData = player_manager.get_controlled_character(player_id)
	if character == null:
		return
	if option >= MENU_SURVIVAL:
		simulation.enqueue_command(Order.new(player_id, character.id, option - MENU_SURVIVAL, cell))
		return
	var command: SimulationCommand
	match option:
		MENU_MOVE:
			command = MovementCommand.new(player_id, character.id, GatherSystem.cell_center(cell), MovementCommand.CommandType.MOVE, append)
		MENU_DRINK:
			command = DrinkCommand.new(player_id, character.id, cell, append)
		MENU_PLACE_HUT, MENU_WORK_HUT:
			var kind := CommandProcessor.BuildCommand.Action.PLACE if option == MENU_PLACE_HUT else CommandProcessor.BuildCommand.Action.WORK
			command = CommandProcessor.BuildCommand.new(player_id, character.id, kind, cell)
		MENU_REST_HUT:
			command = CommandProcessor.BuildCommand.new(player_id, character.id, CommandProcessor.BuildCommand.Action.REST, cell)
		_:
			if not GatherSystem.ACTION_NAMES.has(option):
				return
			# A manual click above the stock target orders one extra unit, never an endless loop.
			var limit: int = player_manager.get_player(player_id).stock_targets.get(option, 0)
			var repeat := not append and (limit <= 0 or character.inventory.get_amount(option) < limit)
			command = GatherCommand.new(player_id, character.id, cell, option, append, repeat)
	var sequence: int = simulation.enqueue_command(command)
	print("Команда №%d поставлена в очередь обработки" % sequence)


func _building_cell_at(world_position: Vector2) -> Vector2i:
	var cell := _to_cell(world_position)
	var sites := action_queue.construction.sites
	if action_queue.survival != null and (action_queue.survival.fires.has(cell) or action_queue.survival.hearths.has(cell)):
		return cell
	if sites.has(cell):
		return cell
	# Верх крыши выступает в клетку выше входа.
	var below := cell + Vector2i.DOWN
	if sites.has(below) and sites[below].is_complete():
		var offset := world_position - GatherSystem.cell_center(below)
		if offset.y >= -27.0 and absf(offset.x) <= (offset.y + 27.0) * 0.6:
			return below
	return ActionQueueSystem.ConstructionSystem.NO_SITE


# A bush can extend into a neighbouring tile. Resolve the visible opaque pixel
# and the owning stock cell before choosing either mouse button's command.
func _ground_target(point: Vector2) -> Vector3i:
	var cell := _building_cell_at(point)
	if cell != NO_SITE:
		return Vector3i(cell.x, cell.y, -1)
	cell = _to_cell(point)
	if character_renderer == null or not character_renderer.is_visible_in_tree() or action_queue.gathering == null:
		return Vector3i(cell.x, cell.y, -1)
	var nature := character_renderer.nature
	if nature == null or nature.catalog == null:
		return Vector3i(cell.x, cell.y, -1)
	var visible := nature.visible_trees(Rect2(point - Vector2.ONE, Vector2.ONE * 3), character_renderer.get_screen_scale())
	visible.reverse()
	for foot: Vector2 in visible:
		var style: int = nature.styles[foot]
		var kind := CharacterRenderer.NatureSprites._resource_kind(CharacterRenderer.NatureSprites.TreeCatalog.species_for(style))
		if kind < 0:
			continue
		var owner_cell := _to_cell(foot)
		if not action_queue.gathering.validate(owner_cell, kind).is_empty() or action_queue.construction.sites.has(owner_cell):
			continue
		if _opaque_at(point, foot, style):
			return Vector3i(owner_cell.x, owner_cell.y, kind)
	return Vector3i(cell.x, cell.y, -1)


func _opaque_at(point: Vector2, foot: Vector2, style: int) -> bool:
	var catalog := character_renderer.nature.catalog
	var species := CharacterRenderer.NatureSprites.TreeCatalog.species_for(style)
	point = foot + (point - foot).rotated(-character_renderer.nature.wind_angle(foot, species))
	var rect: Rect2 = catalog.rects[style]
	rect.position += foot
	if not rect.has_point(point):
		return false
	var uv := (point - rect.position) / rect.size
	if style % 2 == 1:
		uv.x = 1.0 - uv.x
	var region: Rect2 = catalog.regions[species]
	var pixel := Vector2i(region.position + uv * region.size).min(Vector2i(region.end) - Vector2i.ONE)
	if _tree_atlas != catalog.atlas:
		_tree_atlas = catalog.atlas
		_tree_mask.create_from_image_alpha(_tree_atlas.get_image(), 0.3)
	return _tree_mask.get_bitv(pixel)


func _tree_at(point: Vector2) -> Vector2i:
	const Catalog = preload("res://presentation/world/tree_catalog.gd")
	var none := ActionQueueSystem.ConstructionSystem.NO_SITE
	if character_renderer == null or not character_renderer.is_visible_in_tree():
		return none
	var nature := character_renderer.nature
	if nature == null or nature.catalog == null:
		return none
	# Только при вызове меню. Ищем спереди назад, учитывая сдвиг ствола и отражение кроны.
	var trees := nature.visible_trees(Rect2(point - 2 * Vector2.ONE, Vector2.ONE * 5), character_renderer.get_screen_scale())
	trees.reverse()
	for foot in trees:
		var style: int = nature.styles[foot]
		var species := Catalog.species_for(style)
		if _opaque_at(point, foot, style):
			return _to_cell(foot) if species < Catalog.Plant.TEMPERATE_SHRUB else none
	return none


func _fire_title(cell: Vector2i) -> String:
	var seconds := ceili(action_queue.survival.fires[cell] * SimulationCore.TICK_INTERVAL)
	return "Костёр · %d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _open_cell_menu(screen_position: Vector2, append: bool, selected_cell: Vector2i = ActionQueueSystem.ConstructionSystem.NO_SITE) -> void:
	_transfer_target_id = -1
	_choosing_transfer_item = false
	_cell_menu.hide_on_item_selection = true
	var gathering: GatherSystem = action_queue.gathering
	_menu_cell = selected_cell
	if _menu_cell == NO_SITE:
		var hit := _ground_target(make_canvas_position_local(screen_position))
		_menu_cell = Vector2i(hit.x, hit.y)
	_menu_tree = _menu_cell
	if context_trace != null:
		context_trace.record("OPEN_MENU_CALLED", {"point": str(screen_position), "cell": str(_menu_cell), "append": append})
	if gathering == null or not gathering.resources.is_inside(_menu_cell.x, _menu_cell.y):
		if context_trace != null:
			context_trace.record("OPEN_MENU_REJECTED", {"reason": "no_gathering_system" if gathering == null else "cell_outside_map"})
		return
	_menu_append = append
	_selection_shift = false
	_cell_menu.clear()
	_cell_menu.add_separator("В очередь" if append else "Действия клетки")
	_add_option("Переместиться", MENU_MOVE)
	if _default_action(_menu_cell) == MENU_DRINK:
		_cell_menu.add_separator(action_queue.drinking.world.get_water_name(_menu_cell))
		_add_option("Попить воды", MENU_DRINK)
	for resource_type: int in GatherSystem.ACTION_NAMES:
		if gathering.resources.get_capacity(_menu_cell.x, _menu_cell.y, resource_type) <= 0.0:
			continue
		var amount: float = gathering.resources.get_amount(_menu_cell.x, _menu_cell.y, resource_type)
		_add_option("%s · запас %s" % [
			GatherSystem.ACTION_NAMES[resource_type], quantity(amount)
		], resource_type)
	if not append and action_queue.survival != null:
		var survival := action_queue.survival
		if selected_cell == ActionQueueSystem.ConstructionSystem.NO_SITE and not survival.fires.has(_menu_cell) and not action_queue.construction.sites.has(_menu_cell):
			var picked := _tree_at(make_canvas_position_local(screen_position))
			if picked != ActionQueueSystem.ConstructionSystem.NO_SITE:
				_menu_tree = picked
		if ResourceGenerator.has_tree(movement_system.world, _menu_tree):
			_cell_menu.add_separator("Дерево · сухих сучьев: %d" % survival.timber_left(_menu_tree))
			_add_option(SURVIVAL_OPTIONS[Order.CUT], MENU_SURVIVAL + Order.CUT)
		if survival.hearths.has(_menu_cell) and not survival.fires.has(_menu_cell):
			_cell_menu.add_separator("Остывший очаг")
			_add_option(SURVIVAL_OPTIONS[Order.LIGHT], MENU_SURVIVAL + Order.LIGHT)
		if survival.fires.has(_menu_cell):
			_cell_menu.add_separator(_fire_title(_menu_cell))
			for kind: int in [Order.FEED, Order.LOG, Order.COOK]:
				_add_option(SURVIVAL_OPTIONS[kind], MENU_SURVIVAL + kind)
	if not append and action_queue.construction.is_buildable(_menu_cell):
		var site := action_queue.construction.describe(_menu_cell)
		if site.is_empty():
			_add_option("Разметить шалаш · %d связки" % ActionQueueSystem.ConstructionSystem.BUNDLES_REQUIRED, MENU_PLACE_HUT)
		else:
			_cell_menu.add_separator(site)
			var owner := action_queue.construction.owner_name(_menu_cell)
			if not owner.is_empty():
				_cell_menu.add_separator("Владелец: " + owner)
			var planned: ActionQueueSystem.ConstructionSystem.Site = action_queue.construction.sites[_menu_cell]
			if not planned.is_complete():
				var work := "Продолжить строительство" if planned.bundles >= ActionQueueSystem.ConstructionSystem.BUNDLES_REQUIRED else "Принести связки и строить"
				_add_option(work, MENU_WORK_HUT)
			else:
				_add_option("Отдохнуть в шалаше", MENU_REST_HUT)
			_add_option("Удалить постройку", MENU_REMOVE_HUT)
	_cell_menu.add_separator("Маршрут проверится после выбора")
	_show_context_menu(screen_position)
	var build_index := _cell_menu.get_item_index(MENU_WORK_HUT)
	cell_actions_opened.emit(build_index >= 0 and _cell_menu.is_item_disabled(build_index))


func _open_character_menu(screen_position: Vector2) -> bool:
	if item_system == null or character_renderer == null:
		return false
	var target := character_renderer.find_character_at(character_renderer.make_canvas_position_local(screen_position))
	var actor := player_manager.get_controlled_character(player_id)
	if actor == null or target == null or actor.id == target.id:
		return false
	_transfer_target_id = target.id
	_choosing_transfer_item = false
	_cell_menu.hide_on_item_selection = false
	_cell_menu.clear()
	_cell_menu.add_separator(target.get_full_name())
	var label := "Передать"
	if item_system.item_ids(actor.id).is_empty() and actor.inventory.is_empty():
		label += " · нет предметов"
	_cell_menu.add_item(label)
	_cell_menu.set_item_disabled(_cell_menu.item_count - 1, label != "Передать")
	_show_context_menu(screen_position)
	return true


func _open_transfer_items(target_id: int) -> void:
	var actor := player_manager.get_controlled_character(player_id)
	var target := player_manager.registry.get_character(target_id)
	if _transfer_target_id != target_id or actor == null or target == null or not target.is_alive:
		return
	_choosing_transfer_item = true
	_cell_menu.clear()
	_cell_menu.add_separator("Передать · " + target.get_full_name())
	for id: int in item_system.item_ids(actor.id):
		var item := item_system.get_item(id)
		_cell_menu.add_item("Рубило №%d · кач. %d%% · сост. %d%%" % [id, item.quality, item.condition])
		_cell_menu.set_item_metadata(_cell_menu.item_count - 1, id)
	var contents := actor.inventory.get_contents()
	var resources := contents.keys()
	resources.sort()
	for resource: int in resources:
		var amount := floorf(contents[resource])
		if amount < 1:
			continue
		if amount > 1.0:
			_add_resource_transfer(resource, 1.0, "1 ед.")
		_add_resource_transfer(resource, amount, "%s ед. · весь запас" % quantity(amount))
	if _cell_menu.item_count == 1:
		_cell_menu.add_separator("Нет предметов")
	_cell_menu.reset_size()
	_place_menu()


func _add_resource_transfer(resource: int, amount: float, description: String) -> void:
	_cell_menu.add_item(InventoryData.kind_name(resource) + " · " + description)
	_cell_menu.set_item_metadata(_cell_menu.item_count - 1, [resource, amount])


func _show_context_menu(screen_position: Vector2) -> void:
	_menu_anchor = screen_position
	_cell_menu.reset_size()
	_cell_menu.position = _clamped_menu_position()
	_cell_menu.popup()
	_place_menu()
	if context_trace != null:
		_trace_popup("POPUP_AFTER_CALL")
		get_tree().process_frame.connect(_trace_popup.bind("POPUP_NEXT_FRAME"), CONNECT_ONE_SHOT)


func _trace_key(stage: String, event: InputEventKey) -> void:
	var point: Vector2 = _pointer_position()
	var hovered: Control = get_viewport().gui_get_hovered_control()
	context_trace.key(stage, event, get_viewport(), {
		"pointer": str(point), "viewport_mouse": str(get_viewport().get_mouse_position()),
		"world_point": str(make_canvas_position_local(point)),
		"target_cell": str(_to_cell(make_canvas_position_local(point))),
		"hint_cell": str(_hover_cell), "hint_text": _context_hint.text if _context_hint != null else "",
		"hovered": str(hovered.get_path()) if hovered != null else "",
		"pointer_over_ui": _pointer_over_ui(point), "keyboard_blocked": keyboard_is_blocked(get_viewport()),
		"fallback_candidate": keyboard_has_logical_only_code(event),
		"resolved_menu": is_keyboard_action_pressed(event, &"world_context_menu"),
		"resolved_stop": is_keyboard_action_pressed(event, &"world_stop"),
	})


func _trace_popup(stage: String) -> void:
	var available: int = 0
	for index in range(_cell_menu.item_count):
		if not _cell_menu.is_item_separator(index) and not _cell_menu.is_item_disabled(index):
			available += 1
	var bounds: Rect2 = _menu_bounds()
	var rect := Rect2(Vector2(_cell_menu.position), Vector2(_cell_menu.size))
	context_trace.record(stage, {"visible": _cell_menu.visible, "item_count": _cell_menu.item_count,
		"available_items": available, "position": str(_cell_menu.position), "size": str(_cell_menu.size),
		"viewport_bounds": str(bounds), "inside_viewport": bounds.encloses(rect),
		"embedded": _cell_menu.is_embedded()})


func _clamped_menu_position() -> Vector2i:
	var bounds: Rect2 = _menu_bounds()
	var point: Vector2 = _menu_transform() * _menu_anchor + Vector2(8, 8)
	var corner: Vector2 = (bounds.end - Vector2(_cell_menu.size)).max(bounds.position)
	return Vector2i(point.clamp(bounds.position, corner))


func _menu_transform() -> Transform2D:
	# Встроенное окно уже принимает координаты родительского Viewport.
	return Transform2D.IDENTITY if _cell_menu.is_embedded() else get_viewport().get_screen_transform()


func _menu_bounds() -> Rect2:
	return _menu_transform() * get_viewport().get_visible_rect()


func _place_menu() -> void:
	if _cell_menu.visible:
		_cell_menu.position = _clamped_menu_position()


func _add_option(label: String, option: int) -> void:
	var reason: String = _preview_error(option, _menu_tree if option == MENU_SURVIVAL + Order.CUT else _menu_cell)
	_cell_menu.add_item(label if reason.is_empty() else label + " · " + reason, option)
	_cell_menu.set_item_disabled(_cell_menu.item_count - 1, not reason.is_empty())


func _on_menu_input(event: InputEvent) -> void:
	if context_trace != null and event is InputEventKey:
		context_trace.key("POPUP_WINDOW", event, _cell_menu)
	if (event is InputEventMouseButton and event.pressed
		and not Rect2(Vector2.ZERO, Vector2(_cell_menu.size)).has_point(event.position)):
		if context_trace != null:
			context_trace.record("POPUP_CLOSE_REQUEST", {"reason": "outside_click_in_popup", "point": str(event.position)})
		_cell_menu.set_input_as_handled()
		_cell_menu.hide()
		return
	if event is InputEventWithModifiers:
		_selection_shift = event.shift_pressed
	if event is InputEventKey and keyboard_position(event) == KEY_SHIFT:
		_selection_shift = event.pressed
	if event is InputEventKey and is_keyboard_action_pressed(event, &"world_stop"):
		_cell_menu.set_input_as_handled()
		_cell_menu.hide()
		_stop_movement()


func _on_menu_selected(option: int) -> void:
	if _transfer_target_id >= 0:
		if not _choosing_transfer_item:
			_open_transfer_items.call_deferred(_transfer_target_id)
		else:
			var actor := player_manager.get_controlled_character(player_id)
			var index := _cell_menu.get_item_index(option)
			if actor != null and index > 0:
				var choice: Variant = _cell_menu.get_item_metadata(index)
				var command := CommandProcessor.ItemCommand.new(player_id, actor.id,
					-1 if choice is Array else int(choice), CommandProcessor.ItemSystem.Action.TRANSFER, _transfer_target_id)
				if choice is Array:
					command.resource_type = choice[0]
					command.amount = choice[1]
				simulation.enqueue_command(command)
			_cell_menu.hide()
		return
	if option == MENU_REMOVE_HUT:
		_open_build_removal.call_deferred(_menu_cell)
		return
	if option == MENU_SURVIVAL + Order.CUT:
		_menu_cell = _menu_tree
	var append: bool = _menu_append or _selection_shift or Input.is_physical_key_pressed(KEY_SHIFT)
	if option != MENU_PLACE_HUT and option != MENU_WORK_HUT and option != MENU_REST_HUT and _preview_error(option, _menu_cell).is_empty():
		_last_context_action = option
		_invalidate_pointer()
	_request_action(option, _menu_cell, append)


func _open_build_removal(cell: Vector2i) -> void:
	if not _preview_error(MENU_REMOVE_HUT, cell).is_empty():
		return
	_remove_cell = cell
	_remove_site = action_queue.construction.sites.get(cell)
	if _remove_site == null:
		return
	_remove_dialog.dialog_text = "Освободить клетку %d, %d? Вложенные связки и труд пропадут." % [cell.x, cell.y]
	_remove_dialog.popup_centered()
	_remove_dialog.get_cancel_button().grab_focus()


func _confirm_build_removal() -> void:
	var actor := player_manager.get_controlled_character(player_id)
	if actor != null and _remove_site != null and action_queue.construction.sites.get(_remove_cell) == _remove_site:
		simulation.enqueue_command(CommandProcessor.BuildCommand.new(
			player_id, actor.id, CommandProcessor.BuildCommand.Action.REMOVE, _remove_cell
		))
	_remove_site = null


func _stop_movement() -> void:
	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null:
		return

	var command := MovementCommand.new(
		player_id,
		character.id,
		character.position,
		MovementCommand.CommandType.STOP
	)

	var sequence: int = simulation.enqueue_command(command)
	print("Команда остановки №%d поставлена в очередь обработки" % sequence)


func _on_command_resolved(
	sequence: int, issuer_id: int, accepted: bool, reason: String, tick: int
) -> void:
	if issuer_id != player_id:
		return
	if accepted:
		print("Команда №%d принята на тике %d" % [sequence, tick])
	else:
		print("Команда №%d отклонена на тике %d. %s" % [sequence, tick, reason])


func _on_movement_changed(_character_id: int) -> void:
	queue_redraw()


func _on_position_changed(_character_id: int) -> void:
	if character_renderer != null:
		character_renderer.queue_redraw()

	queue_redraw()


func _on_movement_blocked(character_id: int) -> void:
	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character != null and character.id == character_id:
		print("Маршрут заблокирован. Очередь отменена.")

	queue_redraw()


func _draw() -> void:
	_draw_placement()
	if player_manager == null or action_queue == null:
		return

	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null or not character.is_alive:
		return

	var targets: PackedVector2Array = action_queue.get_queued_targets(
		character.id
	)

	if targets.is_empty():
		return

	var world_scale: float = maxf(
		get_global_transform().get_scale().x,
		0.001
	)

	var radius: float = 7.0 / world_scale
	var line_width: float = 1.5 / world_scale
	var dash_length: float = 5.0 / world_scale

	var font_size: int = maxi(
		1,
		roundi(11.0 / world_scale)
	)

	var active_color := Color(
		1.0,
		0.8,
		0.2,
		1.0
	)

	var pending_color := Color(
		0.9,
		0.9,
		0.9,
		0.65
	)

	var active_path := PackedVector2Array()

	# Получаем фактический маршрут A*.
	if movement_system is PathMovementSystem:
		var path_movement: PathMovementSystem = movement_system as PathMovementSystem

		active_path = path_movement.get_remaining_path(
			character.id
		)

	# Совместимость со старой системой движения.
	if active_path.is_empty():
		active_path.append(targets[0])

	var previous_position: Vector2 = character.position

	# Отображаем фактический активный маршрут.
	for point in active_path:
		draw_dashed_line(
			previous_position,
			point,
			active_color,
			line_width,
			dash_length
		)

		previous_position = point

	# Будущие команды отображаем белыми линиями.
	# Их путь пока не рассчитывается.
	for index in range(1, targets.size()):
		draw_dashed_line(
 			targets[index - 1],
			targets[index],
			pending_color,
			line_width,
			dash_length
		)

	# Отображаем номера конечных целей.
	var font: Font = ThemeDB.fallback_font

	for index in range(targets.size()):
		var target: Vector2 = targets[index]

		var marker_color: Color = pending_color

		if index == 0:
			marker_color = active_color

		draw_circle(
			target,
			radius,
			Color(0.08, 0.1, 0.12, 0.9)
		)

		draw_arc(
			target,
			radius,
			0.0,
			TAU,
			24,
			marker_color,
			line_width,
			true
		)

		draw_string(
			font,
			target + Vector2(
				-radius,
				font_size * 0.35
			),
			str(index + 1),
			HORIZONTAL_ALIGNMENT_CENTER,
			radius * 2.0,
			font_size,
			marker_color
		)
