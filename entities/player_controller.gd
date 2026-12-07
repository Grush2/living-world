class_name PlayerController
extends Node2D

var player_manager: PlayerManager
var simulation: SimulationRunner
var action_queue: ActionQueueSystem
var movement_system: MovementSystem
var character_renderer: CharacterRenderer

var player_id: int = -1
var _cell_menu: PopupMenu
var _menu_cell: Vector2i
var _menu_append: bool
const MENU_MOVE: int = 100
const MENU_DRINK: int = 101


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
	_cell_menu = PopupMenu.new()
	add_child(_cell_menu)
	_cell_menu.id_pressed.connect(_on_menu_selected)

	print("Контроллер игрока подключён")


func _unhandled_input(event: InputEvent) -> void:
	if player_manager == null:
		return

	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if _cell_menu.visible:
				get_viewport().set_input_as_handled()
				return
			var target: Vector2 = make_canvas_position_local(event.position)
			if event.ctrl_pressed:
				_open_cell_menu(target, event.position, event.shift_pressed)
			else:
				_move_to(target, event.shift_pressed)
			get_viewport().set_input_as_handled()

	elif event is InputEventKey:
		if event.pressed and not event.echo:
			if event.physical_keycode == KEY_S:
				_stop_movement()
				get_viewport().set_input_as_handled()


func _move_to(target: Vector2, append_to_queue: bool) -> void:
	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null:
		return

	var command := MovementCommand.new(
		player_id,
		character.id,
		target,
		MovementCommand.CommandType.MOVE,
		append_to_queue
	)

	var sequence: int = simulation.enqueue_command(command)
	print("Команда №%d поставлена в очередь обработки" % sequence)


func _open_cell_menu(target: Vector2, screen_position: Vector2, append: bool) -> void:
	var gathering: GatherSystem = action_queue.gathering
	_menu_cell = Vector2i((target / MovementSystem.TILE_SIZE).floor())
	if gathering == null or not gathering.resources.is_inside(_menu_cell.x, _menu_cell.y):
		return
	_menu_append = append
	_cell_menu.clear()
	_cell_menu.add_item("Переместиться", MENU_MOVE)
	var cell_center: Vector2 = GatherSystem.cell_center(_menu_cell)
	_cell_menu.set_item_disabled(0, not movement_system.is_position_walkable(cell_center))
	if action_queue.drinking != null:
		var water_world: WorldData = action_queue.drinking.world
		var water_name: String = water_world.get_water_name(_menu_cell)
		if not water_name.is_empty():
			_cell_menu.add_separator(water_name)
			_cell_menu.add_item("Попить воды", MENU_DRINK)
			if water_world.get_water_type(_menu_cell) == WorldData.WaterType.SALT:
				_cell_menu.set_item_text(_cell_menu.item_count - 1, "Попить воды · нужна пресная вода")
				_cell_menu.set_item_disabled(_cell_menu.item_count - 1, true)
	for resource_type: int in GatherSystem.ACTION_NAMES:
		if not gathering.validate(_menu_cell, resource_type).is_empty():
			continue
		var amount: float = gathering.resources.get_amount(_menu_cell.x, _menu_cell.y, resource_type)
		_cell_menu.add_item("%s · запас %s" % [
			GatherSystem.ACTION_NAMES[resource_type], String.num_scientific(amount)
		], resource_type)
	_cell_menu.reset_size()
	_cell_menu.position = Vector2i(screen_position)
	_cell_menu.popup()


func _on_menu_selected(option: int) -> void:
	if option == MENU_MOVE:
		_move_to(GatherSystem.cell_center(_menu_cell), _menu_append)
		return
	var character: CharacterData = player_manager.get_controlled_character(player_id)
	if character == null:
		return
	if option == MENU_DRINK:
		var drink_sequence: int = simulation.enqueue_command(
			DrinkCommand.new(player_id, character.id, _menu_cell, _menu_append))
		print("Команда питья №%d поставлена в очередь обработки" % drink_sequence)
		return
	var sequence: int = simulation.enqueue_command(
		GatherCommand.new(player_id, character.id, _menu_cell, option, _menu_append)
	)
	print("Команда сбора №%d поставлена в очередь обработки" % sequence)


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
