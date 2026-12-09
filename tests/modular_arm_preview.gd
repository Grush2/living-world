extends Node2D

const ROOT := "res://assets/characters/arm_experiment/"
const NAMES: Array[String] = ["Shoulder", "UpperArm", "Elbow", "Forearm", "Wrist", "Hand"]
const LABELS: Array[String] = ["Плечо с рукавом", "Предплечье", "Кисть"]
const MODES: Array[String] = ["Отдельные модули", "Собранная рука", "Рука со скелетом", "Автоматическая анимация", "Игровой масштаб"]
const PRESETS: Array[Vector3] = [
	Vector3.ZERO, Vector3(0, 30, 0), Vector3(0, 60, 0), Vector3(0, 90, 0),
	Vector3(0, 120, 0), Vector3(90, 5, 0), Vector3(170, 10, 0),
]
const CALIBRATION_LENGTHS: Array[float] = [118.0, 110.0, 45.0]
const REFERENCE_HEIGHT := 650.0
const GAME_HEIGHT := 40.0

var skeleton: Skeleton2D
var bones: Array[Bone2D] = []
var sprites: Array[Sprite2D] = []
var pivots: Array[Vector2] = []
var default_pivots: Array[Vector2] = []
var endpoints: Array[Vector2] = []
var scales: Array[float] = []
var default_scales: Array[float] = []
var widths: Array[Vector2] = []
var pose := Vector3.ZERO
var mode: int = 0
var overlap: int = 0
var cycle: int = 0
var phase: float = 0.0
var show_bones: bool = false
var show_pivots: bool = false
var show_bounds: bool = false
var overlay: Node2D
var controls: CanvasLayer
var calibration: TextEdit
var joint_sliders: Array[HSlider] = []
var calibration_sliders: Array[HSlider] = []
var order_option: OptionButton
var mode_option: OptionButton
var initialized: bool = false
var _capture_active: bool = false


func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "arm.json"))
	if not parsed is Dictionary:
		push_error("Манифест руки отсутствует")
		return
	skeleton = Skeleton2D.new()
	add_child(skeleton)
	var parent: Node2D = skeleton
	for label: String in NAMES:
		var bone := Bone2D.new()
		bone.name = label
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(16.0)
		parent.add_child(bone)
		bones.append(bone)
		parent = bone
	for index in range(3):
		var part: Dictionary = parsed["parts"][index]
		var sprite := Sprite2D.new()
		sprite.texture = load(ROOT + str(part["texture"])) as Texture2D
		if sprite.texture == null:
			return
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bones[index * 2 + 1].add_child(sprite)
		sprites.append(sprite)
		pivots.append(_point(part["pivot"]))
		endpoints.append(_point(part["end"]))
		widths.append(_point(part["size"]))
		scales.append(CALIBRATION_LENGTHS[index] / pivots[index].distance_to(endpoints[index]))
	default_pivots = pivots.duplicate()
	default_scales = scales.duplicate()
	overlay = Node2D.new()
	overlay.z_index = 20
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	_make_interface()
	initialized = true
	set_mode(0)
	get_viewport().size_changed.connect(_refresh)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--report":
		_capture_active = true
		_report.call_deferred(args[1])


func set_mode(index: int) -> void:
	mode = clampi(index, 0, MODES.size() - 1)
	mode_option.select(mode)
	set_process(mode == 3)
	_refresh()


func set_pose(value: Vector3) -> void:
	pose = value
	for index in range(joint_sliders.size()):
		joint_sliders[index].set_value_no_signal(pose[index])
	_refresh()


func reset_calibration() -> void:
	pivots = default_pivots.duplicate()
	scales = default_scales.duplicate()
	overlap = 0
	order_option.select(0)
	for index in range(3):
		calibration_sliders[index * 3].set_value_no_signal(pivots[index].x)
		calibration_sliders[index * 3 + 1].set_value_no_signal(pivots[index].y)
		calibration_sliders[index * 3 + 2].set_value_no_signal(scales[index])
	_manual_pose(Vector3.ZERO)
	_update_calibration()


func _manual_pose(value: Vector3) -> void:
	if mode == 3:
		set_mode(1)
	set_pose(value)


func _refresh() -> void:
	if not initialized:
		return
	skeleton.position = _center()
	skeleton.scale = Vector2.ONE * (GAME_HEIGHT / REFERENCE_HEIGHT if mode == 4 else 1.0)
	skeleton.visible = mode != 0
	for index in range(3):
		var joint: Bone2D = bones[index * 2]
		var sprite: Sprite2D = sprites[index]
		var axis: Vector2 = endpoints[index] - pivots[index]
		joint.rotation = -deg_to_rad(pose[index])
		sprite.offset = -pivots[index]
		sprite.scale = Vector2.ONE * scales[index]
		sprite.rotation = Vector2.DOWN.angle() - axis.angle()
		sprite.z_index = index if overlap == 0 else (2 - index if overlap == 1 else [2, 0, 1][index])
		if index < 2:
			bones[index * 2 + 2].position = Vector2.DOWN * axis.length() * scales[index]
	for bone: Bone2D in bones:
		bone.rest = Transform2D(0.0, bone.position)
	queue_redraw()
	overlay.queue_redraw()


func _center() -> Vector2:
	var size: Vector2 = get_viewport_rect().size
	var left: float = 0.0 if _capture_active else 330.0
	return Vector2((left + size.x) * 0.5, size.y * 0.52)


func _draw() -> void:
	var size: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color("#29333c"))
	if not initialized:
		return
	var font: Font = ThemeDB.fallback_font
	var left: float = 24.0 if _capture_active else 350.0
	draw_string(font, Vector2(left, 31), MODES[mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
	draw_string(font, Vector2(left, 55), "Плечо %d°  ·  Локоть %d°  ·  Кисть %d°" % [pose.x, pose.y, pose.z])
	if mode == 0:
		var available: float = size.x - left - 12.0
		for index in range(3):
			var texture: Texture2D = sprites[index].texture
			var factor: float = minf((available / 3.0 - 20.0) / texture.get_width(), (size.y - 140.0) / texture.get_height())
			var extent: Vector2 = texture.get_size() * factor
			var origin := Vector2(left + (index + 0.5) * available / 3.0 - extent.x * 0.5, (size.y - extent.y) * 0.5)
			draw_texture_rect(texture, Rect2(origin, extent), false)
			draw_string(font, origin + Vector2(0, -12), LABELS[index])
	if mode == 4:
		var anchor: Vector2 = skeleton.position + Vector2(-43, -9)
		draw_line(anchor, anchor + Vector2(0, GAME_HEIGHT), Color.WHITE)
		draw_string(font, anchor + Vector2(-122, 18), "Высота B · 40 px")


func _draw_overlay() -> void:
	if not initialized or mode == 0:
		return
	for index in range(3):
		var sprite: Sprite2D = sprites[index]
		var start: Vector2 = sprite.to_global(Vector2.ZERO)
		if show_bounds:
			var corners := PackedVector2Array()
			for corner: Vector2 in [Vector2.ZERO, Vector2(widths[index].x, 0), widths[index], Vector2(0, widths[index].y), Vector2.ZERO]:
				corners.append(sprite.to_global(corner - pivots[index]))
			overlay.draw_polyline(corners, Color.GOLD, 1.0)
		if show_bones or mode == 2:
			overlay.draw_line(start, sprite.to_global(endpoints[index] - pivots[index]), Color.CYAN, 2.0, true)
		if show_pivots or mode == 2:
			overlay.draw_circle(start, 4.0, Color.ORANGE_RED)


func sample_cycle(index: int, t: float) -> Vector3:
	var wave: float = sin(t * TAU)
	var lift: float = 0.5 - 0.5 * cos(t * TAU)
	match index:
		0: return Vector3(wave * 27.0, 14.0 + wave * 10.0, wave * 6.0)
		1: return Vector3(8.0 + lift * 48.0, 15.0 + lift * 102.0, -lift * 19.0)
		_: return Vector3(-20.0 + lift * 155.0, 15.0 + (1.0 - lift) * 65.0, wave * 23.0)


func _process(delta: float) -> void:
	if _capture_active:
		return
	phase = fposmod(phase + delta * 0.5, 1.0)
	set_pose(sample_cycle(cycle, phase))


func _make_interface() -> void:
	controls = CanvasLayer.new()
	controls.layer = 30
	add_child(controls)
	var panel := PanelContainer.new()
	controls.add_child(panel)
	panel.position = Vector2(8, 8)
	panel.custom_minimum_size = Vector2(310, 590)
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var title := Label.new()
	title.text = "Экспериментальная рука"
	column.add_child(title)
	mode_option = _option(column, MODES, set_mode)
	_option(column, ["Опущена", "Локоть 30°", "Локоть 60°", "Локоть 90°", "Локоть 120°", "Вперёд", "Вверх"],
		func(value: int) -> void: _manual_pose(PRESETS[value]))
	_option(column, ["Ходьба", "Кисть ко рту", "Замах"], func(value: int) -> void:
		cycle = value
		phase = 0.0
		set_mode(3))
	_button(column, "Нейтральная поза", func() -> void: _manual_pose(Vector3.ZERO))
	for index in range(3):
		joint_sliders.append(_slider(column, ["Поворот плеча", "Сгиб локтя", "Поворот кисти"][index],
			-180.0 if index == 0 else (-90.0 if index == 2 else 0.0),
			180.0 if index == 0 else (90.0 if index == 2 else 120.0), 0.0, 1.0,
			func(value: float) -> void:
				var edited: Vector3 = pose
				edited[index] = value
				_manual_pose(edited)))
	_toggle(column, "Кости", func(value: bool) -> void: show_bones = value; overlay.queue_redraw())
	_toggle(column, "Точки вращения", func(value: bool) -> void: show_pivots = value; overlay.queue_redraw())
	_toggle(column, "Границы текстур", func(value: bool) -> void: show_bounds = value; overlay.queue_redraw())
	order_option = _option(column, ["Кисть сверху", "Плечо сверху", "Предплечье снизу"], func(value: int) -> void:
		overlap = value
		_refresh()
		_update_calibration())
	for index in range(3):
		for axis in range(2):
			calibration_sliders.append(_slider(column, LABELS[index] + (" · X" if axis == 0 else " · Y"),
				0.0, widths[index][axis] - 1.0, pivots[index][axis], 1.0, func(value: float) -> void:
					var edited: Vector2 = pivots[index]
					edited[axis] = value
					if edited == endpoints[index]:
						calibration_sliders[index * 3 + axis].set_value_no_signal(pivots[index][axis])
						return
					pivots[index] = edited
					_refresh()
					_update_calibration()))
		calibration_sliders.append(_slider(column, LABELS[index] + " · масштаб", 0.05, 0.8, scales[index], 0.001,
			func(value: float) -> void:
				scales[index] = value
				_refresh()
				_update_calibration()))
	_button(column, "Сбросить калибровку", reset_calibration)
	calibration = TextEdit.new()
	calibration.editable = false
	calibration.custom_minimum_size.y = 95.0
	column.add_child(calibration)
	_button(column, "Копировать калибровку", func() -> void: DisplayServer.clipboard_set(calibration.text))
	_update_calibration()


func _update_calibration() -> void:
	var parts: Array[Dictionary] = []
	for index in range(3):
		parts.append({"id": ["upper_arm", "forearm", "hand"][index],
			"pivot": [pivots[index].x, pivots[index].y], "uniform_scale": scales[index]})
	calibration.text = JSON.stringify({"parts": parts, "overlap": overlap}, "\t")


func _option(column: VBoxContainer, items: Array[String], action: Callable) -> OptionButton:
	var option := OptionButton.new()
	column.add_child(option)
	for item: String in items:
		option.add_item(item)
	option.item_selected.connect(action)
	return option


func _slider(column: VBoxContainer, label: String, low: float, high: float, initial: float,
	step: float, action: Callable) -> HSlider:
	var caption := Label.new()
	caption.text = label
	column.add_child(caption)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.set_value_no_signal(initial)
	slider.tooltip_text = label
	column.add_child(slider)
	slider.value_changed.connect(action)
	return slider


func _button(column: VBoxContainer, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	column.add_child(button)
	button.pressed.connect(action)


func _toggle(column: VBoxContainer, title: String, action: Callable) -> void:
	var button := CheckButton.new()
	button.text = title
	column.add_child(button)
	button.toggled.connect(action)


func _point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


func _report(folder: String) -> void:
	get_window().size = Vector2i(1050, 680)
	controls.hide()
	var failed: bool = false
	for index in range(14):
		if index == 0:
			set_mode(0)
		elif index <= 7:
			set_mode(1)
			set_pose(PRESETS[index - 1])
		elif index <= 10:
			set_mode(3)
			set_pose(sample_cycle(index - 8, 0.5 if index != 8 else 0.25))
		elif index == 11:
			set_mode(2)
			set_pose(PRESETS[4])
		elif index == 12:
			set_mode(4)
			set_pose(PRESETS[4])
		else:
			_capture_active = false
			controls.show()
			set_mode(2)
			set_pose(PRESETS[3])
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		failed = get_viewport().get_texture().get_image().save_png(folder.path_join("arm-%02d.png" % index)) != OK or failed
	get_tree().quit(1 if failed else 0)
