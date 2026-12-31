class_name WorldCameraController
extends Node

const ZOOM_STEP: float = 1.2
const MAX_SCALE: float = 5.0
const PAN_SPEED: float = 500.0
const FOCUS_SCALE: float = 1.0

var world_renderer: WorldRenderer
var character_renderer: CharacterRenderer
var player_controller: PlayerController
var player_manager: PlayerManager

var player_id: int = -1

var _world_size: Vector2 = Vector2.ZERO
var _viewport_size: Vector2 = Vector2.ZERO

var _fit_scale: float = 1.0

var _dragging: bool = false
var _following: bool = false:
	set(value):
		_following = value
		if is_instance_valid(player_controller):
			player_controller.follow_controls = value


func setup(
	new_world_renderer: WorldRenderer,
	new_character_renderer: CharacterRenderer,
	new_player_controller: PlayerController,
	new_player_manager: PlayerManager,
	new_player_id: int,
	new_world_size: Vector2
) -> void:
	world_renderer = new_world_renderer
	character_renderer = new_character_renderer
	player_controller = new_player_controller
	player_manager = new_player_manager

	player_id = new_player_id
	_world_size = new_world_size

	_viewport_size = get_viewport().get_visible_rect().size

	_fit_scale = calculate_fit_scale(
		_world_size,
		_viewport_size
	)

	get_viewport().size_changed.connect(
		_on_viewport_resized
	)

	reset_view()

	print("Контроллер камеры подключён")


func _unhandled_input(event: InputEvent) -> void:
	if world_renderer == null:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed

			if _dragging:
				_following = false

			get_viewport().set_input_as_handled()
			return

		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_at(
					event.position,
					ZOOM_STEP
				)

				get_viewport().set_input_as_handled()

			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at(
					event.position,
					1.0 / ZOOM_STEP
				)

				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		if _dragging:
			_apply_view(
				world_renderer.scale.x,
				world_renderer.position + event.relative
			)

			get_viewport().set_input_as_handled()

	elif event is InputEventKey:
		if not event.pressed or event.echo or PlayerController.keyboard_is_blocked(get_viewport()):
			return

		match PlayerController.keyboard_position(event):
			KEY_F2:
				_following = false
				focus_player()

				get_viewport().set_input_as_handled()

			KEY_F3:
				toggle_follow()

				get_viewport().set_input_as_handled()

			KEY_HOME:
				reset_view()

				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if world_renderer == null:
		return

	# Защита от ситуации, когда кнопка мыши
	# была отпущена над элементом интерфейса.
	if _dragging:
		if not Input.is_mouse_button_pressed(
			MOUSE_BUTTON_MIDDLE
		):
			_dragging = false

	var direction := Vector2.ZERO

	if Input.is_physical_key_pressed(KEY_LEFT):
		direction.x -= 1.0

	if Input.is_physical_key_pressed(KEY_RIGHT):
		direction.x += 1.0

	if Input.is_physical_key_pressed(KEY_UP):
		direction.y -= 1.0

	if Input.is_physical_key_pressed(KEY_DOWN):
		direction.y += 1.0

	if direction != Vector2.ZERO and get_window().has_focus() and not PlayerController.keyboard_is_blocked(get_viewport()):
		_following = false

		var movement: Vector2 = (
			direction.normalized()
			* PAN_SPEED
			* delta
		)

		_apply_view(
			world_renderer.scale.x,
			world_renderer.position - movement
		)

	elif _following:
		_update_follow()


# Масштабирование относительно курсора мыши.
func _zoom_at(
	anchor: Vector2,
	factor: float
) -> void:
	var old_scale: float = world_renderer.scale.x

	var new_scale: float = clamp_zoom(
		old_scale * factor,
		_fit_scale
	)

	if is_equal_approx(old_scale, new_scale):
		return

	if _following:
		var character := player_manager.get_controlled_character(player_id)
		if character != null and character.is_alive:
			_apply_view(new_scale, calculate_center_offset(_follow_position(character), _viewport_size, new_scale))
			return
	var new_offset: Vector2 = calculate_zoom_offset(
		world_renderer.position,
		anchor,
		old_scale,
		new_scale
	)

	_apply_view(
		new_scale,
		new_offset
	)


# Возвращаемся к обзору всего мира.
func reset_view() -> void:
	_following = false
	_dragging = false

	var centered_offset: Vector2 = (
		_viewport_size - _world_size * _fit_scale
	) / 2.0

	_apply_view(
		_fit_scale,
		centered_offset
	)

	print("Камера: глобальный обзор")


# Центрируем камеру на главном персонаже.
func focus_player() -> void:
	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null or not character.is_alive:
		return

	var new_scale: float = clamp_zoom(
		maxf(
			world_renderer.scale.x,
			FOCUS_SCALE
		),
		_fit_scale
	)

	var new_offset: Vector2 = calculate_center_offset(
		character.position,
		_viewport_size,
		new_scale
	)

	_apply_view(
		new_scale,
		new_offset
	)


# Включаем или отключаем слежение.
func toggle_follow() -> void:
	if _following:
		_following = false
		print("Камера: слежение отключено")
		return

	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null or not character.is_alive:
		return

	_following = true

	focus_player()

	print("Камера: слежение включено")


func _update_follow() -> void:
	var character: CharacterData = player_manager.get_controlled_character(
		player_id
	)

	if character == null or not character.is_alive:
		_following = false
		return

	var new_offset: Vector2 = calculate_center_offset(
		_follow_position(character),
		_viewport_size,
		world_renderer.scale.x
	)

	_apply_view(
		world_renderer.scale.x,
		new_offset
	)


func _follow_position(character: CharacterData) -> Vector2:
	if is_instance_valid(character_renderer):
		return character_renderer.visual_position(character)
	return character.position


# Обрабатываем изменение размера окна.
func _on_viewport_resized() -> void:
	if world_renderer == null:
		return

	var old_scale: float = world_renderer.scale.x

	var world_center: Vector2 = (
		_viewport_size / 2.0
		- world_renderer.position
	) / old_scale

	var was_full_view: bool = is_equal_approx(
		old_scale,
		_fit_scale
	)

	_viewport_size = get_viewport().get_visible_rect().size

	_fit_scale = calculate_fit_scale(
		_world_size,
		_viewport_size
	)

	if was_full_view:
		reset_view()
		return

	var new_scale: float = clamp_zoom(
		old_scale,
		_fit_scale
	)

	var new_offset: Vector2 = calculate_center_offset(
		world_center,
		_viewport_size,
		new_scale
	)

	_apply_view(
		new_scale,
		new_offset
	)


# Применяем положение и масштаб камеры.
func _apply_view(
	new_scale: float,
	new_offset: Vector2
) -> void:
	var safe_scale: float = clamp_zoom(
		new_scale,
		_fit_scale
	)

	var safe_offset: Vector2 = constrain_offset(
		new_offset,
		_world_size,
		_viewport_size,
		safe_scale
	)

	var scale_changed: bool = not is_equal_approx(
		world_renderer.scale.x,
		safe_scale
	)

	if scale_changed:
		world_renderer.scale = (
			Vector2.ONE * safe_scale
		)

		# Обновляем экранные маркеры
		# после изменения масштаба.
		if character_renderer != null:
			character_renderer.queue_redraw()

		if player_controller != null:
			player_controller.queue_redraw()

	if not world_renderer.position.is_equal_approx(
		safe_offset
	):
		world_renderer.position = safe_offset


# Рассчитываем масштаб, при котором
# весь мир помещается в игровое окно.
static func calculate_fit_scale(
	world_size: Vector2,
	viewport_size: Vector2
) -> float:
	if world_size.x <= 0.0 or world_size.y <= 0.0:
		return 1.0

	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return 1.0

	return minf(
		viewport_size.x / world_size.x,
		viewport_size.y / world_size.y
	)


static func clamp_zoom(
	requested_scale: float,
	minimum_scale: float
) -> float:
	return clampf(
		requested_scale,
		minimum_scale,
		maxf(MAX_SCALE, minimum_scale)
	)


# Не позволяем камере уйти за границы мира.
static func constrain_offset(
	offset: Vector2,
	world_size: Vector2,
	viewport_size: Vector2,
	view_scale: float
) -> Vector2:
	var scaled_size: Vector2 = world_size * view_scale

	return Vector2(
		_constrain_axis(
			offset.x,
			scaled_size.x,
			viewport_size.x
		),
		_constrain_axis(
			offset.y,
			scaled_size.y,
			viewport_size.y
		)
	)


static func _constrain_axis(
	offset: float,
	content_size: float,
	viewport_size: float
) -> float:
	if content_size <= viewport_size:
		return (
			viewport_size - content_size
		) / 2.0

	return clampf(
		offset,
		viewport_size - content_size,
		0.0
	)


# Сохраняем мировую точку под курсором
# при изменении масштаба.
static func calculate_zoom_offset(
	old_offset: Vector2,
	anchor: Vector2,
	old_scale: float,
	new_scale: float
) -> Vector2:
	if old_scale <= 0.0:
		return old_offset

	var world_point: Vector2 = (
		anchor - old_offset
	) / old_scale

	return anchor - world_point * new_scale


# Рассчитываем положение камеры для
# центрирования на заданной точке.
static func calculate_center_offset(
	world_position: Vector2,
	viewport_size: Vector2,
	view_scale: float
) -> Vector2:
	return (
		viewport_size / 2.0
		- world_position * view_scale
	)
