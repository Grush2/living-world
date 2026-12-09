extends Node2D

const Pipeline = preload("res://tools/video_sprite_pipeline.gd")
const Visual = preload("res://presentation/characters/human_visual.gd")
const ROOT := "res://assets/characters/video_experiment/"
const TERRAIN: Texture2D = preload("res://assets/terrain/grass_01_512.png")
const HEIGHTS: Array[int] = [64, 128, 256]
const COUNTS: Array[int] = [8, 12, 0]
const ZOOMS: Array[float] = [0.16, 0.55, 1.0, 2.0, 4.0]
const WORLD_HEIGHT: float = 1.25 * WorldRenderer.TILE_SIZE
const SAMPLE_CELL := Vector2i(64, 64)

var metadata: Dictionary = {}
var textures: Dictionary[int, Texture2D] = {}
var order: Array[int] = []
var start: int = 0
var end: int = 0
var current: int = 0
var height: int = 128
var count: int = 0
var fps: float = 16.0
var zoom: float = 2.0
var background: int = 2
var mirrored: bool = false
var show_guides: bool = false
var show_bounds: bool = false
var show_grid: bool = false
var compare: bool = true
var moving: bool = false
var move_speed: float = 18.0
var travel: float = 0.0
var elapsed: float = 0.0
var initialized: bool = false
var controls: CanvasLayer
var display: Label
var play: Button
var fps_control: SpinBox
var grid_toggle: CheckButton
var bounds_toggle: CheckButton
var capture: bool = false
var static_visual := Visual.new()


func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "animation.json"))
	if not parsed is Dictionary:
		push_error("Манифест видеоанимации отсутствует")
		set_process(false)
		return
	metadata = parsed
	for version: int in HEIGHTS:
		var entry: Dictionary = metadata["atlases"][str(version)]
		var texture: Texture2D = load(ROOT + str(entry["texture"])) as Texture2D
		if texture == null:
			set_process(false)
			return
		textures[version] = texture
	start = int(metadata["start"])
	end = int(metadata["end_exclusive"]) - 1
	_make_controls()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	get_viewport().size_changed.connect(queue_redraw)
	initialized = true
	refresh_cycle()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--report":
		capture = true
		set_process(false)
		_report.call_deferred(args[1])


func refresh_cycle() -> void:
	order = Pipeline.frame_order(start, end + 1, count)
	current = 0
	elapsed = 0.0
	travel = 0.0
	fps = order.size() * float(metadata["source_fps"]) * float(metadata["speed"]) / (end - start + 1)
	fps_control.set_value_no_signal(fps)
	_refresh_frame()


func advance(step: int) -> void:
	if order.is_empty():
		return
	current = posmod(current + step, order.size())
	_refresh_frame()


func _process(delta: float) -> void:
	if not initialized or not play.button_pressed or capture:
		return
	elapsed += delta
	var step: int = floori(elapsed * fps)
	if step > 0:
		elapsed -= step / fps
		advance(step)
	if moving:
		travel += delta * move_speed
		queue_redraw()


func world_position() -> Vector2:
	return GatherSystem.cell_center(SAMPLE_CELL) + Vector2(travel if moving else 0.0, 0.0)


func cell_at(world: Vector2) -> Vector2i:
	return Vector2i((world / WorldRenderer.TILE_SIZE).floor())


func animated_rect() -> Rect2:
	var entry: Dictionary = metadata["atlases"][str(height)]
	var raw: Array = entry["rectangles"][order[current]]
	var anchor: Array = entry["anchor"]
	return Rect2(-Vector2(float(anchor[0]), float(anchor[1])), Vector2(float(raw[2]), float(raw[3])))


func animated_anchor(world: Vector2) -> Vector2:
	var anchor: Array = metadata["atlases"][str(height)]["anchor"]
	return _frame_transform(world, WORLD_HEIGHT / height) * (animated_rect().position + Vector2(float(anchor[0]), float(anchor[1])))


func static_anchor(world: Vector2) -> Vector2:
	var rect: Rect2 = static_visual.sprite_rect(world)
	return rect.position + static_visual.foot_anchor_pixels() * rect.size / static_visual.texture.get_size()


func _refresh_frame() -> void:
	display.text = "Кадр источника %d · %d / %d" % [order[current], current + 1, order.size()]
	queue_redraw()


func _draw() -> void:
	if not initialized:
		return
	var size: Vector2 = get_viewport_rect().size
	# Образец игровой поверхности из утверждённого ресурса ландшафта.
	var ground: Color = [Color("#e2e4de"), Color("#242a32"), Color("#506739")][background]
	draw_rect(Rect2(Vector2.ZERO, size), ground)
	if background == 2:
		draw_texture_rect(TERRAIN, Rect2(Vector2.ZERO, size), true)
	var left: float = 0.0 if capture else 352.0
	var width: float = maxf(size.x - left, 1.0)
	var floor_y: float = size.y * 0.72
	var color: Color = Color("#171a20") if background == 0 else Color.WHITE
	var font: Font = ThemeDB.fallback_font
	var world: Vector2 = world_position()
	var center: Vector2 = GatherSystem.cell_center(cell_at(world))
	var track: float = width * 0.55
	var camera_shift: float = (floorf(travel * zoom / track) * track + track * 0.5) if moving else 0.0
	var origin := Vector2(left + width * (0.65 if compare else 0.50) - camera_shift, floor_y)
	origin -= GatherSystem.cell_center(SAMPLE_CELL) * zoom
	var foot: Vector2 = origin + world * zoom
	var reference_world: Vector2 = GatherSystem.cell_center(cell_at((Vector2(left + width * 0.24, floor_y) - origin) / zoom))
	var reference: Vector2 = origin + reference_world * zoom
	if show_grid:
		_draw_grid(origin, left, size, Color(color, 0.30))
	else:
		draw_line(Vector2(left, floor_y), Vector2(size.x, floor_y), Color(color, 0.38))
	if compare:
		draw_set_transform(reference, 0.0, Vector2.ONE * zoom)
		static_visual.draw_body(self, Vector2.ZERO, 1.0)
		draw_set_transform(Vector2.ZERO)
		draw_string(font, reference + Vector2(-60, 28), "Статичный", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	_draw_frame(foot)
	if show_grid:
		var delta: Vector2 = animated_anchor(world) - world
		var static_delta: Vector2 = static_anchor(world) - world
		var center_screen: Vector2 = origin + center * zoom
		draw_circle(center_screen, 9.0, Color.GOLD, false, 1.0, true)
		draw_rect(Rect2(foot - Vector2.ONE * 5.0, Vector2.ONE * 10.0), Color.WHITE, false)
		_cross(origin + animated_anchor(world) * zoom, Color.CYAN)
		if compare:
			_cross(origin + static_anchor(reference_world) * zoom, Color.LIGHT_GREEN)
		draw_string(font, Vector2(left + 15, 79), "Клетка %s · центр (%.2f, %.2f) · мир (%.2f, %.2f)" %
			[cell_at(world), center.x, center.y, world.x, world.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
		draw_string(font, Vector2(left + 15, 104), "Опора (%.2f, %.2f) · Δ аним. (%.3f, %.3f) · Δ стат. (%.3f, %.3f)" %
			[world.x + delta.x, world.y + delta.y, delta.x, delta.y, static_delta.x, static_delta.y],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
		draw_string(font, Vector2(left + 15, 129), "Кольцо — центр · квадрат — позиция · крест — опора",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	draw_string(font, Vector2(left + 15, 29), display.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
	draw_string(font, Vector2(left + 15, 53), "%d px · %.2f кадр/с · камера ×%.2f" % [height, fps, zoom],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)


func frame_scale() -> Vector2:
	var scale_value: float = WORLD_HEIGHT * zoom / height
	return Vector2(-scale_value if mirrored else scale_value, scale_value)


func _frame_transform(foot: Vector2, factor: float) -> Transform2D:
	return Transform2D(0.0, Vector2(-factor if mirrored else factor, factor), 0.0, foot)


func _draw_grid(origin: Vector2, left: float, size: Vector2, color: Color) -> void:
	var stride: float = WorldRenderer.TILE_SIZE * zoom
	var x: float = left + fposmod(origin.x - left, stride)
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), color)
		x += stride
	var y: float = fposmod(origin.y, stride)
	while y < size.y:
		draw_line(Vector2(left, y), Vector2(size.x, y), color)
		y += stride


func _cross(point: Vector2, color: Color) -> void:
	draw_line(point - Vector2(6, 0), point + Vector2(6, 0), color)
	draw_line(point - Vector2(0, 6), point + Vector2(0, 6), color)


func _draw_frame(foot: Vector2) -> void:
	var entry: Dictionary = metadata["atlases"][str(height)]
	var raw: Array = entry["rectangles"][order[current]]
	var region := Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))
	var rect: Rect2 = animated_rect()
	draw_set_transform_matrix(_frame_transform(foot, WORLD_HEIGHT * zoom / height))
	draw_texture_rect_region(textures[height], rect, region, Color.WHITE, false, false)
	if show_bounds:
		draw_rect(rect, Color.GOLD, false, 1.0 / absf(frame_scale().x))
	draw_set_transform(Vector2.ZERO)
	if show_guides:
		draw_line(foot - Vector2(8, 0), foot + Vector2(8, 0), Color.CYAN, 1.0)
		draw_line(foot - Vector2(0, 8), foot + Vector2(0, 8), Color.CYAN, 1.0)


func _make_controls() -> void:
	controls = CanvasLayer.new()
	add_child(controls)
	var panel := PanelContainer.new()
	controls.add_child(panel)
	panel.position = Vector2(8, 8)
	panel.custom_minimum_size = Vector2(327, 608)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	display = Label.new()
	column.add_child(display)
	play = CheckButton.new()
	play.text = "Воспроизведение"
	column.add_child(play)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_button(buttons, "← Кадр", func() -> void:
		play.button_pressed = false
		advance(-1))
	_button(buttons, "Кадр →", func() -> void:
		play.button_pressed = false
		advance(1))
	fps_control = _number(column, "FPS", 0.1, 120.0, 0.01, fps, func(value: float) -> void:
		fps = value
		queue_redraw())
	var last: int = int(metadata["source_count"]) - 1
	var cycle_start := SpinBox.new()
	var cycle_end := SpinBox.new()
	_number_config(column, cycle_start, "Начало цикла", 0, last - 1, 1, start)
	_number_config(column, cycle_end, "Конец цикла включительно", 1, last, 1, end)
	cycle_start.value_changed.connect(func(value: float) -> void:
		start = mini(int(value), end - 1)
		cycle_start.set_value_no_signal(start)
		refresh_cycle())
	cycle_end.value_changed.connect(func(value: float) -> void:
		end = maxi(int(value), start + 1)
		cycle_end.set_value_no_signal(end)
		refresh_cycle())
	_options(column, ["8 кадров", "12 кадров", "Все кадры диапазона"], 2, func(index: int) -> void:
		count = COUNTS[index]
		refresh_cycle())
	_options(column, ["64 px", "128 px", "256 px"], 1, func(index: int) -> void:
		height = HEIGHTS[index]
		queue_redraw())
	_options(column, ["Светлый фон", "Тёмный фон", "Игровая трава"], 2, func(index: int) -> void:
		background = index
		queue_redraw())
	_options(column, ["Обзор ×0,16", "Средний ×0,55", "Камера ×1", "Максимум ×2", "Диагностика ×4"], 3,
		func(index: int) -> void:
			zoom = ZOOMS[index]
			queue_redraw())
	_toggle(column, "Зеркально", false, func(value: bool) -> void:
		mirrored = value
		queue_redraw())
	_toggle(column, "Точка опоры", false, func(value: bool) -> void:
		show_guides = value
		queue_redraw())
	grid_toggle = _toggle(column, "Сетка и координаты опор", false, func(value: bool) -> void:
		show_grid = value
		queue_redraw())
	bounds_toggle = _toggle(column, "Границы кадра", false, func(value: bool) -> void:
		show_bounds = value
		queue_redraw())
	_toggle(column, "Сравнение со статичным", true, func(value: bool) -> void:
		compare = value
		queue_redraw())
	_toggle(column, "Движение по поверхности", false, func(value: bool) -> void:
		moving = value
		travel = 0.0
		queue_redraw())
	_number(column, "Скорость, мировые px/с", 0.0, 120.0, 0.5, move_speed,
		func(value: float) -> void: move_speed = value)
	_button(column, "Копировать параметры", func() -> void: DisplayServer.clipboard_set(parameters()))


func parameters() -> String:
	return JSON.stringify({"start": start, "end_exclusive": end + 1, "fps": fps, "order": order,
		"height": height, "zoom": zoom, "mirrored": mirrored, "world_speed": move_speed if moving else 0.0})


func _number(parent: VBoxContainer, title: String, low: float, high: float, step: float, value: float, changed: Callable) -> SpinBox:
	var input := SpinBox.new()
	_number_config(parent, input, title, low, high, step, value)
	input.value_changed.connect(changed)
	return input


func _number_config(parent: VBoxContainer, input: SpinBox, title: String, low: float, high: float, step: float, value: float) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	input.min_value = low
	input.max_value = high
	input.step = step
	input.set_value_no_signal(value)
	row.add_child(input)


func _options(parent: VBoxContainer, labels: Array[String], initial: int, changed: Callable) -> void:
	var control := OptionButton.new()
	for label: String in labels:
		control.add_item(label)
	control.select(initial)
	control.item_selected.connect(changed)
	parent.add_child(control)


func _button(parent: Control, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)


func _toggle(parent: VBoxContainer, label: String, initial: bool, action: Callable) -> CheckButton:
	var button := CheckButton.new()
	button.text = label
	button.button_pressed = initial
	button.toggled.connect(action)
	parent.add_child(button)
	return button


func _report(folder: String) -> void:
	get_window().size = Vector2i(1050, 680)
	var failed: bool = false
	for index in range(5):
		background = index % 3
		height = HEIGHTS[index % 3]
		zoom = ZOOMS[index] if index < 4 else 2.0
		mirrored = index == 1
		show_guides = true
		show_bounds = index == 0
		if index == 4:
			capture = false
			background = 2
			show_guides = false
			controls.show()
		else:
			controls.hide()
		advance(index + 1)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		failed = get_viewport().get_texture().get_image().save_png(folder.path_join("walk-preview-%d.png" % index)) != OK or failed
	grid_toggle.button_pressed = true
	bounds_toggle.button_pressed = true
	advance(0)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	failed = get_viewport().get_texture().get_image().save_png(folder.path_join("walk-anchor.png")) != OK or failed
	get_tree().quit(1 if failed else 0)
