extends Node2D

const Pipeline = preload("res://tools/prepare_human_male_base_v02.gd")
const Edges = preload("res://tools/prepare_character_edges.gd")
const MODES: Array[String] = ["Исходное изображение", "Прозрачный мастер", "256 px", "128 px",
	"64 px", "Игровой масштаб B", "Рядом с прежним Composite"]
const MODES_HEIGHT: Array[int] = [0, 0, 256, 128, 64, 128, 0]
const BACKGROUNDS: Array[Color] = [Color("#eeede4"), Color("#242d37"), Color("#27889f"), Color("#d7d9de")]
const REGIONS: Array[Vector2] = [Vector2.ZERO, Vector2(488, 100), Vector2(548, 144), Vector2(495, 752), Vector2(503, 1400)]
var manifest: Dictionary
var textures: Dictionary[int, Texture2D] = {}
var original: ImageTexture
var composite: ImageTexture
var contact: Vector2
var crop_origin: Vector2
var mode: int = 1
var background: int = 0
var detail: int = 0
var mirrored: bool = false
var landmarks: bool = false
var ground: bool = true
var grid: bool = false
var shadow: bool = true
var source_is_local: bool
var detail_control: OptionButton
var options: Array[OptionButton] = []
var switches: Array[CheckButton] = []


func _ready() -> void:
	manifest = JSON.parse_string(FileAccess.get_file_as_string(Pipeline.OUTPUT + "reference.json"))
	contact = Pipeline.Alignment.point(manifest["contact"])
	crop_origin = Pipeline.Alignment.point(manifest["crop"])
	var source: Image = Pipeline.InputImage.read_png(Pipeline.SOURCE) if FileAccess.file_exists(Pipeline.SOURCE) else null
	source_is_local = source != null
	for height: int in [0, 256, 128, 64]:
		var filename: String = "master.png" if height == 0 else "%d.png" % height
		var image: Image = Pipeline.InputImage.read_png(Pipeline.OUTPUT + filename)
		textures[height] = ImageTexture.create_from_image(image)
	original = ImageTexture.create_from_image(source) if source_is_local else textures[0]
	composite = ImageTexture.create_from_image(Pipeline.InputImage.read_png(Edges.OUTPUT + "composite_master.png"))
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_make_controls()
	get_window().min_size = Vector2i(640, 450)
	get_viewport().size_changed.connect(queue_redraw)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--reference-report":
		_capture.call_deferred(args[1])


func _area() -> Rect2:
	var size: Vector2 = get_viewport_rect().size
	return Rect2(304, 34, maxf(1, size.x - 316), maxf(1, size.y - 78))


func _make_controls() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 8
	panel.offset_right = 294
	panel.offset_top = 8
	panel.offset_bottom = -8
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var heading := Label.new()
	heading.text = "Эталон персонажа v02"
	column.add_child(heading)
	_option(column, MODES, mode, func(value: int) -> void:
		mode = value
		detail_control.disabled = mode == 6
		queue_redraw())
	_option(column, ["Светлый фон", "Тёмный фон", "Контрастный фон", "Шахматный фон"], background, func(value: int) -> void:
		background = value
		queue_redraw())
	detail_control = _option(column, ["Весь персонаж", "Волосы", "Лицо", "Кисть", "Обувь"], 0, func(value: int) -> void:
		detail = value
		queue_redraw())
	_toggle(column, "Зеркально", false, func(value: bool) -> void: mirrored = value)
	_toggle(column, "Контрольные точки", false, func(value: bool) -> void: landmarks = value)
	_toggle(column, "Общая опора", true, func(value: bool) -> void: ground = value)
	_toggle(column, "Игровая сетка", false, func(value: bool) -> void: grid = value)
	_toggle(column, "Контактная тень", true, func(value: bool) -> void: shadow = value)
	var legend := Label.new()
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.text = "Точка — видимый ориентир, кольцо — оценка. Скрытые точки без координат пропущены. В режиме «рядом» позы сравниваются при общей опоре и одинаковой высоте."
	legend.custom_minimum_size.x = 244
	column.add_child(legend)


func _option(column: VBoxContainer, labels: Array[String], initial: int, change: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.fit_to_longest_item = false
	for label: String in labels:
		option.add_item(label)
	option.select(initial)
	option.item_selected.connect(change)
	column.add_child(option)
	options.append(option)
	return option


func _toggle(column: VBoxContainer, label: String, initial: bool, action: Callable) -> void:
	var button := CheckButton.new()
	button.text = label
	button.button_pressed = initial
	button.toggled.connect(func(value: bool) -> void:
		action.call(value)
		queue_redraw())
	column.add_child(button)
	switches.append(button)


func _draw() -> void:
	if textures.is_empty():
		return
	var area: Rect2 = _area()
	draw_rect(get_viewport_rect(), BACKGROUNDS[background])
	if background == 3:
		for x in range(ceili(area.size.x / 16.0)):
			for y in range(ceili(area.size.y / 16.0)):
				if (x + y) % 2 == 0:
					draw_rect(Rect2(area.position + Vector2(x, y) * 16.0, Vector2(16, 16)).intersection(area), Color("#f0f1f3"))
	var height: float = float(manifest["reference_height"])
	var compare: bool = mode == 6
	var close: bool = detail > 0 and not compare
	var height_on_screen: float = minf(area.size.y - 35.0, area.size.x * (0.9 if compare else 1.65))
	if MODES_HEIGHT[mode] > 0:
		height_on_screen = float(MODES_HEIGHT[mode]) * height / float(manifest["crop"][3])
	if mode == 5:
		height_on_screen = WorldRenderer.TILE_SIZE * 1.25
	if close:
		height_on_screen = height * minf(area.size.x / 300.0, area.size.y / 310.0)
	height_on_screen = maxf(1.0, height_on_screen)
	var scale_value: float = height_on_screen / height
	var foot := Vector2(area.position.x + area.size.x * (0.28 if compare else 0.5), area.end.y - 28.0)
	if close:
		var offset: Vector2 = (REGIONS[detail] - contact) * scale_value
		foot = area.get_center() - Vector2(-offset.x if mirrored else offset.x, offset.y)
	var heading: String = MODES[mode]
	if mode == 0 and not source_is_local:
		heading += " · копия мастера, локальный исходник отсутствует"
	if grid and not close:
		_draw_grid(area, foot, height_on_screen / 1.25)
	if shadow and not close and mode != 0:
		_draw_shadow(foot, height_on_screen)
	var height_id: int = 0 if close else MODES_HEIGHT[mode]
	var texture: Texture2D = original if mode == 0 else textures[height_id]
	var factor: float = 1.0 if height_id == 0 else float(manifest["variants"][str(height_id)]["factor"])
	var anchor: Vector2 = contact if height_id == 0 else (contact - crop_origin) * factor
	_draw_texture(texture, foot, anchor, scale_value / factor, area)
	if landmarks:
		_draw_points(foot, scale_value, area)
	if ground:
		_draw_anchor(foot, area)
	var ink: Color = Color("#171e27") if background in [0, 3] else Color.WHITE
	var font: Font = ThemeDB.fallback_font
	if compare:
		var previous_foot := Vector2(area.position.x + area.size.x * 0.75, foot.y)
		if shadow:
			_draw_shadow(previous_foot, height_on_screen)
		_draw_texture(composite, previous_foot, Vector2(98.5, 607.013), height_on_screen / 596.0, area)
		if ground:
			_draw_anchor(previous_foot, area)
		draw_string(font, foot + Vector2(-42, 22), "Эталон v02", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		draw_string(font, previous_foot + Vector2(-70, 22), "Прежний Composite", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	draw_string(font, Vector2(area.position.x, 23), heading, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 18, ink)


func _draw_texture(texture: Texture2D, foot: Vector2, anchor: Vector2, scale_value: float, clip: Rect2) -> void:
	var size: Vector2 = texture.get_size() * scale_value
	var left: float = anchor.x * scale_value
	var position: Vector2 = foot - Vector2(size.x - left if mirrored else left, anchor.y * scale_value)
	var rect := Rect2(position, size)
	var clipped: Rect2 = rect.intersection(clip)
	if not clipped.has_area():
		return
	var source := Rect2((clipped.position - rect.position) / scale_value, clipped.size / scale_value)
	if mirrored:
		source.position.x = texture.get_width() - source.end.x
		draw_set_transform(Vector2(clipped.end.x, clipped.position.y), 0.0, Vector2(-1, 1))
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, clipped.size), source)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture_rect_region(texture, clipped, source)


func _draw_points(foot: Vector2, scale_value: float, area: Rect2) -> void:
	for index in range(manifest["landmarks"].size()):
		var mark: Array = manifest["landmarks"][index]
		if mark[2] == null:
			continue
		var offset: Vector2 = (Pipeline.Alignment.point(mark[2]) - contact) * scale_value
		var point: Vector2 = foot + Vector2(-offset.x if mirrored else offset.x, offset.y)
		if not area.has_point(point):
			continue
		var visible_point: bool = mark[1] == "visible"
		var tint := Color("#61e9ff") if visible_point else Color("#ffb05b")
		draw_circle(point, 3.2, Color("#162431"), false, 2.5, true)
		draw_circle(point, 3.2, tint, visible_point, -1.0 if visible_point else 1.4, true)
		if scale_value >= 0.12:
			draw_string(ThemeDB.fallback_font, point + Vector2(6, -2), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)


func _draw_grid(area: Rect2, foot: Vector2, step: float) -> void:
	var tint := Color(0.45, 0.51, 0.59, 0.34)
	if step < 4.0:
		return
	var origin: Vector2 = foot - Vector2.ONE * (step * 0.5)
	for x in range(floori((area.position.x - origin.x) / step), ceili((area.end.x - origin.x) / step)):
		var position: float = origin.x + x * step
		if position >= area.position.x:
			draw_line(Vector2(position, area.position.y), Vector2(position, area.end.y), tint, 1.0)
	for y in range(floori((area.position.y - origin.y) / step), ceili((area.end.y - origin.y) / step)):
		var position: float = origin.y + y * step
		if position >= area.position.y:
			draw_line(Vector2(area.position.x, position), Vector2(area.end.x, position), tint, 1.0)


func _draw_shadow(foot: Vector2, height: float) -> void:
	draw_set_transform(foot, 0.0, Vector2(1.0, 0.25))
	for step in range(5, 0, -1):
		draw_circle(Vector2.ZERO, height * 0.09 * step / 5.0, Color(0.04, 0.05, 0.06, 0.035), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_anchor(foot: Vector2, area: Rect2) -> void:
	if area.has_point(foot):
		var tint := Color("#39bf90")
		draw_line(foot - Vector2(54, 0), foot + Vector2(54, 0), tint, 1.0)
		draw_line(foot - Vector2(0, 12), foot + Vector2(0, 12), tint, 1.0)


func _capture(folder: String) -> void:
	for index in range(10):
		mode = [6, 1, 1, 1, 1, 2, 3, 4, 5, 5][index]
		background = index % 4
		detail = index if index in [1, 2, 3, 4] else 0
		mirrored = index == 9
		grid = index >= 8
		landmarks = index == 0
		options[0].select(mode)
		options[1].select(background)
		options[2].select(detail)
		detail_control.disabled = mode == 6
		switches[0].set_pressed_no_signal(mirrored)
		switches[1].set_pressed_no_signal(landmarks)
		switches[3].set_pressed_no_signal(grid)
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if get_viewport().get_texture().get_image().save_png(folder.path_join("reference-v02-%02d.png" % index)) != OK:
			get_tree().quit(1)
			return
	get_tree().quit()
