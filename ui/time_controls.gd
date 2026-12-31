class_name TimeControls
extends CanvasLayer

const WorldClock = preload("res://simulation/world_clock.gd")
const PHASE_NAMES: Array[String] = ["Утро", "День", "Вечер", "Ночь"]
const PHASE_COLORS: Array[Color] = [Color("#ffd18c"), Color("#ffe67e"), Color("#ffaf82"), Color("#abcbff")]

const HEADER_BOTTOM: float = 56.0
const SPEED_KEYS: Dictionary[int, int] = {KEY_1: 1, KEY_2: 2, KEY_3: 5}

var _simulation: SimulationRunner
var _panel: PanelContainer
var _time_label: Label
var _phase_icon: Control
var _phase: int = -1
var _status: Label
var _pause_button: Button
var _speed_buttons: Dictionary[int, Button] = {}
var _shown_seconds: int = -1
var _shown_speed: float = -1.0
var _shown_paused: bool = true
var _shown_behind: bool = false


func setup(simulation: SimulationRunner) -> void:
	_simulation = simulation
	layer = 21
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -8
	_panel.offset_right = -8
	_panel.offset_top = 8
	_panel.add_theme_stylebox_override("panel", _style(Color("#142620f5")))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_top", 1)
	margin.add_theme_constant_override("margin_bottom", 1)
	_panel.add_child(margin)

	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	margin.add_child(content)
	var readout := HBoxContainer.new()
	readout.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(readout)
	_phase_icon = Control.new()
	_phase_icon.custom_minimum_size = Vector2(20, 20)
	_phase_icon.draw.connect(_draw_phase)
	readout.add_child(_phase_icon)
	_time_label = Label.new()
	_time_label.tooltip_text = "Время мира. Ночь с 22:00 до 06:00. Клавиша 3 ускоряет время до ×5."
	_time_label.add_theme_font_size_override("font_size", 14)
	_time_label.add_theme_color_override("font_color", Color("#f0e5c7"))
	readout.add_child(_time_label)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	readout.add_child(_status)

	var controls := HBoxContainer.new()
	content.add_child(controls)
	_pause_button = _add_button(controls, "Пауза", _toggle_pause)
	_pause_button.custom_minimum_size.x = 26.0
	_pause_button.tooltip_text = "Пауза и продолжение (пробел)"
	var key_number: int = 1
	for speed: int in SPEED_KEYS.values():
		var button := _add_button(controls, "×%d" % speed, _select_speed.bind(speed))
		button.toggle_mode = true
		button.custom_minimum_size.x = 28.0
		button.tooltip_text = "Скорость ×%d (клавиша %d)" % [speed, key_number]
		_speed_buttons[speed] = button
		key_number += 1
	_refresh()


func _style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(6)
	style.set_content_margin_all(4)
	return style


func _add_button(row: HBoxContainer, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("normal", _style(Color("#294239")))
	button.add_theme_stylebox_override("hover", _style(Color("#425747")))
	button.add_theme_stylebox_override("pressed", _style(Color("#73582f")))
	button.add_theme_color_override("font_color", Color("#f0e5c7"))
	button.add_theme_color_override("font_pressed_color", Color("#fff1d2"))
	button.custom_minimum_size.y = 25.0
	button.pressed.connect(on_press)
	row.add_child(button)
	return button


func _input(event: InputEvent) -> void:
	if (_simulation == null or not event is InputEventKey or not event.pressed
		or PlayerController.keyboard_is_blocked(get_viewport())):
		return
	var key: int = PlayerController.keyboard_position(event)
	if key != KEY_SPACE and not SPEED_KEYS.has(key):
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	if key == KEY_SPACE:
		_toggle_pause()
	else:
		_select_speed(SPEED_KEYS[key])


func _process(_delta: float) -> void:
	if _simulation != null:
		_refresh()


func _toggle_pause() -> void:
	_simulation.set_paused(not _simulation.is_paused())
	_refresh()


func _select_speed(speed: int) -> void:
	_simulation.set_speed(speed)
	_speed_buttons[speed].set_pressed_no_signal(true)
	_refresh()


func _refresh() -> void:
	var tick := _simulation.get_current_tick()
	var seconds: int = floori(_simulation.get_simulation_time())
	if seconds != _shown_seconds:
		_shown_seconds = seconds
		_phase = WorldClock.phase(tick)
		_phase_icon.queue_redraw()
		_time_label.text = "День %d · %s" % [WorldClock.day(tick), WorldClock.formatted_time(tick)]
		_phase_icon.tooltip_text = tr(PHASE_NAMES[_phase])

	var paused: bool = _simulation.is_paused()
	var speed: float = _simulation.get_speed()
	var behind: bool = _simulation.is_falling_behind()
	if paused == _shown_paused and speed == _shown_speed and behind == _shown_behind:
		return
	_shown_paused = paused
	_shown_speed = speed
	_shown_behind = behind
	_pause_button.text = "▶" if paused else "Ⅱ"
	_pause_button.modulate = Color("#eed08b") if paused else Color.WHITE
	_status.visible = paused or behind
	_status.text = "На паузе" if paused else "Отставание"
	_status.modulate = Color("#ffd54f") if paused or behind else Color.WHITE
	for option: int in _speed_buttons:
		_speed_buttons[option].set_pressed_no_signal(is_equal_approx(speed, float(option)))


func _draw_phase() -> void:
	var center := _phase_icon.size * 0.5
	var color := PHASE_COLORS[_phase]
	if _phase == WorldClock.Phase.NIGHT:
		_phase_icon.draw_arc(center + Vector2(1, -1), 6.0, 0.4, 4.3, 24, color, 3.0, true)
		return
	var noon := _phase == WorldClock.Phase.DAY
	if not noon:
		center.y += 3
		_phase_icon.draw_line(center - Vector2(9, 0), center + Vector2(9, 0), color, 1.5, true)
	_phase_icon.draw_arc(center, 3.0, PI, TAU if not noon else 3.0 * PI, 24, color, 4.0, true)
	for ray in range(8 if noon else 3):
		var direction := Vector2.UP.rotated((ray - 1) * PI / 4)
		_phase_icon.draw_line(center + direction * 7, center + direction * 9, color, 1.5, true)
