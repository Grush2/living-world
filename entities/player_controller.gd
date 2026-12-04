
class_name PlayerController
extends Node2D

var player_manager: PlayerManager
var command_processor: CommandProcessor
var movement_system: MovementSystem
var character_renderer: CharacterRenderer

var player_id: int = -1

const TARGET_COLOR: Color = Color("#ffd54f")


# Подключение систем
func setup(
	new_player_manager: PlayerManager,
	new_command_processor: CommandProcessor,
	new_movement_system: MovementSystem,
	new_character_renderer: CharacterRenderer,
	new_player_id: int
) -> void:

	player_manager = new_player_manager

	command_processor = new_command_processor

	movement_system = new_movement_system

	character_renderer = new_character_renderer

	player_id = new_player_id

	movement_system.movement_started.connect(
		_on_movement_started
	)

	movement_system.movement_finished.connect(
		_on_movement_finished
	)

	movement_system.movement_blocked.connect(
		_on_movement_blocked
	)

	movement_system.position_changed.connect(
		_on_position_changed
	)

	set_process_unhandled_input(true)


# Обработка команд игрока
func _unhandled_input(event: InputEvent) -> void:

	if player_manager == null:

		return

	# Правая кнопка мыши — движение
	if event is InputEventMouseButton:

		if (
			event.button_index == MOUSE_BUTTON_RIGHT
			and event.pressed
		):

			_move_to_mouse()

			get_viewport().set_input_as_handled()

		return

	# S — остановка
	if event is InputEventKey:

		if (
			event.pressed
			and not event.echo
			and event.physical_keycode == KEY_S
		):

			_stop_movement()

			get_viewport().set_input_as_handled()


# Перемещение к курсору
func _move_to_mouse() -> void:

	var character: CharacterData = (
		player_manager.get_controlled_character(
			player_id
		)
	)

	if character == null:

		return

	var target: Vector2 = (
		get_local_mouse_position()
	)

	var command := MovementCommand.new(
		player_id,
		character.id,
		target
	)

	if not command_processor.execute(command):

		print(
			"Команда отклонена: ",
			command_processor.last_error
		)

		return

	print(
		"Назначена цель движения: ",
		target
	)

	queue_redraw()


# Остановка движения
func _stop_movement() -> void:

	var character: CharacterData = (
		player_manager.get_controlled_character(
			player_id
		)
	)

	if character == null:

		return

	var command := MovementCommand.new(
		player_id,
		character.id,
		character.position,
		MovementCommand.CommandType.STOP
	)

	if command_processor.execute(command):

		print("Движение остановлено")

	queue_redraw()


# Начало движения
func _on_movement_started(
	character_id: int
) -> void:

	if _is_local_character(character_id):

		queue_redraw()


# Завершение движения
func _on_movement_finished(
	character_id: int
) -> void:

	character_renderer.queue_redraw()

	if _is_local_character(character_id):

		queue_redraw()


# Столкновение с препятствием
func _on_movement_blocked(
	character_id: int
) -> void:

	if _is_local_character(character_id):

		print(
			"Движение остановлено: препятствие"
		)

		queue_redraw()


# Изменение координат
func _on_position_changed(
	character_id: int
) -> void:

	character_renderer.queue_redraw()

	if _is_local_character(character_id):

		queue_redraw()


# Проверка принадлежности персонажа
func _is_local_character(
	character_id: int
) -> bool:

	return (
		player_manager.get_character_owner(
			character_id
		) == player_id
	)


# Отображение цели движения
func _draw() -> void:

	if player_manager == null:

		return

	var character: CharacterData = (
		player_manager.get_controlled_character(
			player_id
		)
	)

	if character == null:

		return

	if not movement_system.is_moving(
		character.id
	):

		return

	var target: Vector2 = (
		movement_system.get_target(
			character.id
		)
	)

	var screen_scale: float = maxf(
		get_global_transform_with_canvas().x.length(),
		0.001
	)

	var marker_radius: float = (
		8.0 / screen_scale
	)

	var line_width: float = (
		1.5 / screen_scale
	)

	# Линия от персонажа до цели
	draw_dashed_line(
		character.position,
		target,
		Color(1.0, 0.85, 0.3, 0.65),
		line_width,
		6.0 / screen_scale
	)

	# Круг в точке назначения
	draw_arc(
		target,
		marker_radius,
		0.0,
		TAU,
		32,
		TARGET_COLOR,
		line_width,
		true
	)

	# Перекрестие цели
	draw_line(
		target - Vector2(marker_radius, 0),
		target + Vector2(marker_radius, 0),
		TARGET_COLOR,
		line_width,
		true
	)

	draw_line(
		target - Vector2(0, marker_radius),
		target + Vector2(0, marker_radius),
		TARGET_COLOR,
		line_width,
		true
	)
