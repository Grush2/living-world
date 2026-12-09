extends Node2D

const Builder = preload("res://tools/prepare_body_alignment.gd")
const DIFF_SHADER: Shader = preload("res://tests/body_silhouette_diff.gdshader")
const GRASS: Texture2D = preload("res://assets/terrain/grass_01_512.png")
const TITLES: Array[String] = ["Одетый кадр", "FLUX", "ChatGPT", "Все три рядом", "Одетый + FLUX",
	"Одетый + ChatGPT", "FLUX + ChatGPT"]
const PAIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)]
const COLORS: Array[Color] = [Color.GOLD, Color.CORAL, Color.CYAN]

var data: Dictionary = {}
var masters: Array[Texture2D] = []
var reduced: Array[Texture2D] = []
var corrections: Array[float] = [1.0, 1.0, 1.0]
var shifts: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var mode: int = 3
var resolution: int = 0
var background: int = 1
var opacity: float = 0.5
var show_points: bool = false
var show_diff: bool = false
var show_anchor: bool = true
var mirrored: bool = false
var alternate: int = -1
var initialized: bool = false
var capture: bool = false
var controls: CanvasLayer
var panel: PanelContainer
var guides: Node2D
var diff: ColorRect
var diff_material: ShaderMaterial
var edit_controls: Array[SpinBox] = []
var mode_control: OptionButton
var pair_label: Label
var pair_buttons: Array[Button] = []
var opacity_slider: HSlider
var opacity_field: SpinBox
var diff_toggle: CheckButton
var bounds_label: Label


func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(Builder.OUTPUT + "alignment.json"))
	if not parsed is Dictionary:
		push_error("Нет манифеста выравнивания")
		return
	data = parsed
	for name: String in Builder.NAMES:
		var row: Dictionary = data["images"][name]
		masters.append(load(Builder.OUTPUT + str(row["master"])) as Texture2D)
		reduced.append(load(Builder.OUTPUT + str(row["reduced"])) as Texture2D)
		if masters[-1] == null or reduced[-1] == null:
			return
	diff = ColorRect.new()
	diff.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_material = ShaderMaterial.new()
	diff_material.shader = DIFF_SHADER
	diff.material = diff_material
	add_child(diff)
	guides = Node2D.new()
	add_child(guides)
	guides.draw.connect(_draw_guides)
	_make_controls()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	initialized = true
	get_viewport().size_changed.connect(refresh)
	refresh()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--report":
		_report.call_deferred(args[1])


func select_mode(value: int) -> void:
	mode = clampi(value, 0, TITLES.size() - 1)
	mode_control.select(mode)
	alternate = -1
	refresh()


func flip_comparison() -> void:
	if mode >= 4:
		alternate = 0 if alternate != 0 else 1
		refresh()


func _input(event: InputEvent) -> void:
	if mode < 4 or not event is InputEventKey or event.physical_keycode != KEY_SPACE:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if mode_control.get_popup().visible:
		return
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo:
		flip_comparison()


func reset_alignment() -> void:
	for index in [1, 2]:
		corrections[index] = 1.0
		shifts[index] = Vector2.ZERO
	for index in range(edit_controls.size()):
		edit_controls[index].set_value_no_signal(100 if index % 3 == 0 else 0)
	refresh()


func _view() -> Rect2:
	var size: Vector2 = get_viewport_rect().size
	var left: float = 12.0 if capture else panel.position.x + panel.size.x + 12.0
	return Rect2(left, 42, maxf(size.x - left - 12.0, 1.0), maxf(size.y - 72.0, 1.0))


func view_scale() -> float:
	match resolution:
		1: return 1.0
		2: return float(data["low_factor"])
		3: return 1.25 * WorldRenderer.TILE_SIZE / float(data["reference_height"])
		_: return minf(1.0, minf(_view().size.y / float(data["canvas"][3]), _view().size.x / (3.0 * float(data["canvas"][2]))))


func aligned_offset(index: int, master_point: Vector2) -> Vector2:
	var anchor: Vector2 = Builder.point(data["anchor"])
	return (master_point - anchor) * corrections[index] + shifts[index]


func _project(offset: Vector2, foot: Vector2) -> Vector2:
	return foot + Vector2(-offset.x if mirrored else offset.x, offset.y) * view_scale()


func _foot(column: int, total: int) -> Vector2:
	var area: Rect2 = _view()
	var origin: float = (float(data["anchor"][1]) - float(data["canvas"][1])) * view_scale()
	return Vector2(area.position.x + area.size.x * (column + 0.5) / total, area.position.y + origin)


func _image_rect(index: int, foot: Vector2) -> Rect2:
	var first: Vector2 = texture_to_screen(index, Vector2.ZERO, foot)
	var last: Vector2 = texture_to_screen(index, _texture(index).get_size(), foot)
	return Rect2(first, last - first).abs()


func texture_to_screen(index: int, pixel: Vector2, foot: Vector2) -> Vector2:
	var row: Dictionary = data["images"][Builder.NAMES[index]]
	var native: bool = resolution < 2
	var offset: Vector2 = Builder.point(row["offset"]) if native else Builder.point(data["canvas"])
	var factor: float = float(row["scale"]) if native else 1.0 / float(data["low_factor"])
	return _project(aligned_offset(index, offset + pixel * factor), foot)


func _texture(index: int) -> Texture2D:
	return masters[index] if resolution < 2 else reduced[index]


func refresh() -> void:
	if not initialized:
		return
	var size: Vector2 = get_viewport_rect().size
	panel.size = Vector2(clampf(size.x * 0.43, 150.0, 315.0), maxf(size.y - 16.0, 100.0))
	var paired: bool = mode >= 4
	for index in range(pair_buttons.size()):
		pair_buttons[index].disabled = not paired or (index == 1 and alternate < 0) or (index >= 2 and alternate >= 0)
	opacity_slider.editable = paired and alternate < 0
	opacity_field.editable = opacity_slider.editable
	diff_toggle.disabled = not opacity_slider.editable
	var active := Vector2i(-1, -1) if not paired else PAIRS[mode - 4]
	pair_label.text = "%s + %s" % [TITLES[active.x], TITLES[active.y]] if paired else "Выберите парный режим для наложения."
	bounds_label.text = "Оранжевый — только %s; голубой — только %s" % [TITLES[active.x], TITLES[active.y]] if paired else "Различия силуэтов доступны в паре."
	for index in range(edit_controls.size()):
		var candidate: int = 1 if index < 3 else 2
		edit_controls[index].editable = mode == candidate or mode == 3 or candidate in [active.x, active.y]
	diff.visible = paired and alternate < 0
	if diff.visible:
		var pair: Vector2i = PAIRS[mode - 4]
		var area: Rect2 = _view()
		diff.position = area.position
		diff.size = area.size
		var foot: Vector2 = _foot(0, 1)
		for slot in range(2):
			var index: int = pair[slot]
			var prefix: String = "first" if slot == 0 else "second"
			var rect: Rect2 = _image_rect(index, foot)
			var offset: Vector2 = (rect.position - area.position) / area.size
			var scale_value: Vector2 = rect.size / area.size
			diff_material.set_shader_parameter(prefix + "_texture", _texture(index))
			diff_material.set_shader_parameter(prefix + "_rect", Vector4(offset.x, offset.y, scale_value.x, scale_value.y))
		diff_material.set_shader_parameter("mirrored", mirrored)
		diff_material.set_shader_parameter("second_weight", opacity)
		diff_material.set_shader_parameter("silhouette", show_diff)
	queue_redraw()
	guides.queue_redraw()


func _draw() -> void:
	if not initialized:
		return
	var window := Rect2(Vector2.ZERO, get_viewport_rect().size)
	var color: Color = Color("#192129") if background == 0 else Color.WHITE
	draw_rect(window, [Color("#eeeddf"), Color("#252e37"), Color("#51663c")][background])
	if background == 2:
		draw_texture_rect(GRASS, window, true)
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(_view().position.x, 23), TITLES[mode], HORIZONTAL_ALIGNMENT_LEFT, _view().size.x, 20, color)
	if mode == 3:
		for index in range(3):
			var foot: Vector2 = _foot(index, 3)
			_image(index, foot, 1.0)
			draw_string(font, foot + Vector2(-50, 23), TITLES[index], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	elif mode >= 4:
		var pair: Vector2i = PAIRS[mode - 4]
		if alternate >= 0:
			_image(pair[alternate], _foot(0, 1), 1.0)
		if show_diff and alternate < 0:
			draw_string(font, Vector2(_view().position.x, window.size.y - 8), "Оранжевый — только первый силуэт · голубой — только второй",
				HORIZONTAL_ALIGNMENT_LEFT, _view().size.x, 14, color)
	else:
		_image(mode, _foot(0, 1), 1.0)


func _image(index: int, foot: Vector2, alpha: float) -> void:
	var rect: Rect2 = _image_rect(index, foot)
	if mirrored:
		draw_set_transform(rect.position + Vector2(rect.size.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(_texture(index), Rect2(Vector2.ZERO, rect.size), false, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture_rect(_texture(index), rect, false, Color(1, 1, 1, alpha))


func _draw_guides() -> void:
	if not initialized:
		return
	if mode == 3:
		for index in range(3):
			_marks(index, _foot(index, 3))
	elif mode >= 4:
		var pair: Vector2i = PAIRS[mode - 4]
		if alternate >= 0:
			_marks(pair[alternate], _foot(0, 1))
		else:
			if opacity < 1.0:
				_marks(pair.x, _foot(0, 1))
			if opacity > 0.0:
				_marks(pair.y, _foot(0, 1))
	else:
		_marks(mode, _foot(0, 1))


func _marks(index: int, foot: Vector2) -> void:
	if show_points:
		var pts: Dictionary = data["images"][Builder.NAMES[index]]["points"]
		for point_index in range(data["points"].size()):
			var mark: Dictionary = data["points"][point_index]
			if not pts.has(mark["id"]):
				continue
			var location: Vector2 = _project(aligned_offset(index, Builder.point(pts[mark["id"]])), foot)
			var shade: Color = COLORS[index]
			var visible_mark: bool = mark["kind"] == "visible"
			guides.draw_circle(location, 3.0, shade, visible_mark, -1.0 if visible_mark else 1.0, true)
			if resolution < 2:
				guides.draw_string(ThemeDB.fallback_font, location + Vector2(5, -2), str(point_index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, shade)
	if show_anchor:
		guides.draw_line(foot - Vector2(10, 0), foot + Vector2(10, 0), Color.WHITE, 1.5)
		guides.draw_line(foot - Vector2(0, 10), foot + Vector2(0, 10), Color.WHITE, 1.5)


func config_text() -> String:
	var result: Dictionary = {"mode": mode, "reference_anchor": data["anchor"], "opacity": opacity}
	for index in [1, 2]:
		var row: Dictionary = data["images"][Builder.NAMES[index]]
		var anchor: Vector2 = Builder.point(data["anchor"])
		var offset: Vector2 = (Builder.point(row["offset"]) - anchor) * corrections[index] + anchor + shifts[index]
		result[Builder.NAMES[index]] = {"scale": float(row["scale"]) * corrections[index], "offset": [offset.x, offset.y]}
	return JSON.stringify(result, "\t")


func _make_controls() -> void:
	controls = CanvasLayer.new()
	add_child(controls)
	panel = PanelContainer.new()
	panel.position = Vector2(8, 8)
	controls.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	mode_control = _option(column, TITLES, 3, select_mode)
	pair_label = _label(column, "")
	_label(column, "Одиночный режим показывает источник. В паре сравнивайте совпадение контуров и точек.")
	_option(column, ["Полный мастер · по окну", "Полный мастер · 1:1", "Версия 128 px · 1:1", "Игровой B · ×1"], 0,
		func(value: int) -> void:
			resolution = value
			refresh())
	_option(column, ["Светлый фон", "Тёмный фон", "Игровая трава"], 1, func(value: int) -> void:
		background = value
		refresh())
	pair_buttons.append(_button(column, "Сменить · Пробел", flip_comparison))
	pair_buttons.append(_button(column, "Вернуть наложение", func() -> void: select_mode(mode)))
	var opacity_controls := VBoxContainer.new()
	column.add_child(opacity_controls)
	_label(opacity_controls, "Прозрачность второго изображения")
	opacity_slider = HSlider.new()
	opacity_slider.max_value = 100
	opacity_slider.step = 0.1
	opacity_slider.value = 50
	opacity_slider.tooltip_text = "0% — видно второе изображение, 100% — видно первое."
	opacity_controls.add_child(opacity_slider)
	opacity_slider.value_changed.connect(set_transparency)
	opacity_field = _num(opacity_controls, "%", 0, 100, 50, set_transparency)
	var quick := HBoxContainer.new()
	opacity_controls.add_child(quick)
	for value in [0, 50, 100]:
		var shortcut: Button = _button(quick, "%d%%" % value, func() -> void: set_transparency(value))
		shortcut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair_buttons.append(shortcut)
	_toggle(column, "Контрольные точки", false, func(value: bool) -> void:
		show_points = value
		refresh())
	diff_toggle = _toggle(column, "Различия силуэтов", false, func(value: bool) -> void:
		show_diff = value
		refresh())
	bounds_label = _label(column, "")
	_toggle(column, "Общая опора", true, func(value: bool) -> void:
		show_anchor = value
		refresh())
	_toggle(column, "Зеркально", false, func(value: bool) -> void:
		mirrored = value
		refresh())
	for index in [1, 2]:
		edit_controls.append(_num(column, TITLES[index] + " · масштаб, %", 60, 160, 100, func(value: float) -> void:
			corrections[index] = value / 100.0
			refresh()))
		for axis in range(2):
			edit_controls.append(_num(column, TITLES[index] + (" · X" if axis == 0 else " · Y"), -150, 150, 0, func(value: float) -> void:
				shifts[index][axis] = value
				refresh()))
	_button(column, "Сбросить выравнивание", reset_alignment)
	_button(column, "Копировать параметры", func() -> void: DisplayServer.clipboard_set(config_text()))


func set_transparency(value: float) -> void:
	opacity = 1.0 - clampf(value, 0.0, 100.0) / 100.0
	opacity_slider.set_value_no_signal(value)
	opacity_field.set_value_no_signal(value)
	refresh()


func _label(parent: Control, title: String) -> Label:
	var label := Label.new()
	label.text = title
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _option(column: VBoxContainer, labels: Array[String], initial: int, action: Callable) -> OptionButton:
	var element := OptionButton.new()
	for label: String in labels:
		element.add_item(label)
	element.select(initial)
	element.fit_to_longest_item = false
	element.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	element.item_selected.connect(action)
	column.add_child(element)
	return element


func _button(column: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	column.add_child(button)
	return button


func _toggle(column: VBoxContainer, title: String, initial: bool, action: Callable) -> CheckButton:
	var checkbox := CheckButton.new()
	checkbox.text = title
	checkbox.button_pressed = initial
	checkbox.toggled.connect(action)
	column.add_child(checkbox)
	return checkbox


func _num(column: VBoxContainer, title: String, low: float, high: float, value: float, action: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = 0.1
	spin.set_value_no_signal(value)
	spin.value_changed.connect(action)
	row.add_child(spin)
	column.add_child(row)
	return spin


func _report(folder: String) -> void:
	capture = true
	controls.hide()
	get_window().size = Vector2i(1100, 800)
	var failed: bool = false
	var modes: Array[int] = [3, 4, 5, 4, 5, 3, 3, 4]
	for index in range(modes.size()):
		resolution = 2 if index == 5 else (3 if index == 6 else 0)
		show_points = index == 7
		show_diff = index == 3 or index == 4
		if index == 7:
			capture = false
			controls.show()
		select_mode(modes[index])
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		failed = get_viewport().get_texture().get_image().save_png(folder.path_join("alignment-%d.png" % index)) != OK or failed
	get_tree().quit(1 if failed else 0)
