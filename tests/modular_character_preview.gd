extends Node2D

const ROOT := "res://assets/characters/modular/"
const MODES: Array[String] = [
	"Одетый оригинал", "Базовый оригинал", "Модули тела", "Модули одежды",
	"Собранное тело", "Собранный костюм", "Опоры и границы", "Сравнение с оригиналами",
]
const JOINTS: Array[String] = ["upper_arm_left", "forearm_left", "thigh_left", "shin_left"]
const LABELS: Array[String] = ["Плечо", "Локоть", "Бедро", "Колено"]
const QUALITY_COLORS: Dictionary = {"A": Color.PALE_GREEN, "B": Color.GOLD, "C": Color.ORANGE, "D": Color.SALMON}

var manifest: Dictionary = {}
var textures: Dictionary[String, Texture2D] = {}
var originals: Dictionary[String, Texture2D] = {}
var parents: Dictionary = {}
var mode: int = 0
var show_body: bool = true
var show_outfit: bool = true
var initialized: bool = false
var angles: Dictionary[String, float] = {}


func _ready() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "modules.json"))
	if not parsed is Dictionary:
		push_error("Манифест экспериментальных модулей недоступен")
		return
	manifest = parsed
	for row: Dictionary in manifest["modules"]:
		parents[row["bone"]] = row["parent_bone"]
		if row["texture"] != null and not _load_texture(row["texture"]):
			return
	for category: String in manifest["sources"]:
		var source: Dictionary = manifest["sources"][category]
		if not _load_texture(source["texture"]):
			return
		var path: String = "res://" + str(source["path"])
		if FileAccess.file_exists(path):
			var image := Image.new()
			if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				originals[category] = ImageTexture.create_from_image(image)
	manifest["modules"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["order"] < b["order"] if a["order"] != b["order"] else a["id"] < b["id"])
	_make_controls()
	get_viewport().size_changed.connect(queue_redraw)
	initialized = true
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--report":
		_report.call_deferred(args[1])


func _load_texture(filename: String) -> bool:
	var texture: Texture2D = load(ROOT + filename) as Texture2D
	if texture == null:
		push_error("Недоступен модуль: " + filename)
		return false
	textures[filename] = texture
	return true


func _make_controls() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bar := HFlowContainer.new()
	layer.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12.0
	bar.offset_top = 8.0
	var select := OptionButton.new()
	for label: String in MODES:
		select.add_item(label)
	bar.add_child(select)
	select.item_selected.connect(func(index: int) -> void:
		mode = index
		queue_redraw())
	for label: String in ["Тело", "Одежда"]:
		var toggle := CheckButton.new()
		toggle.text = label
		toggle.button_pressed = true
		bar.add_child(toggle)
		toggle.toggled.connect(func(enabled: bool) -> void:
			if label == "Тело":
				show_body = enabled
			else:
				show_outfit = enabled
			queue_redraw())
	for index in range(JOINTS.size()):
		var box := VBoxContainer.new()
		bar.add_child(box)
		var caption := Label.new()
		caption.text = LABELS[index] + " · 0°"
		box.add_child(caption)
		var slider := HSlider.new()
		slider.custom_minimum_size.x = 94.0
		slider.min_value = -30.0 if index % 2 == 0 else 0.0
		slider.max_value = 30.0 if index % 2 == 0 else 90.0
		box.add_child(slider)
		slider.set_value_no_signal(0)
		slider.value_changed.connect(func(value: float) -> void:
			angles[JOINTS[index]] = deg_to_rad(value * (-1.0 if index == 1 else 1.0))
			caption.text = "%s · %d°" % [LABELS[index], value]
			queue_redraw())


func _draw() -> void:
	if not initialized:
		return
	var viewport: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport), Color("#1b2029"))
	var font: Font = ThemeDB.fallback_font
	draw_string(font, Vector2(18, 83), MODES[mode] + "   |   A — пригоден   B — восстановлен   C — пробный   D — отсутствует")
	var ground: float = viewport.y - 36.0
	var height: float = minf(ground - 108.0, 620.0)
	draw_line(Vector2(15, ground), Vector2(viewport.x - 15.0, ground), Color("#556070"))
	match mode:
		0, 1:
			var category: String = "outfit" if mode == 0 else "body"
			if originals.has(category):
				var texture: Texture2D = originals[category]
				var extent: Vector2 = texture.get_size() * height / texture.get_height()
				draw_texture_rect(texture, Rect2(Vector2((viewport.x - extent.x) * 0.5, ground - height), extent), false)
			else:
				_reference(category, Vector2(viewport.x * 0.5, ground), height)
		2, 3:
			_sheet("body" if mode == 2 else "outfit", viewport)
		4, 5, 6:
			_assembly(Vector2(viewport.x * 0.5, ground), height, mode != 4, mode == 6)
		7:
			_reference("body", Vector2(viewport.x * 0.20, ground), height)
			_assembly(Vector2(viewport.x * 0.5, ground), height, true, false)
			_reference("outfit", Vector2(viewport.x * 0.80, ground), height)
			draw_string(font, Vector2(viewport.x * 0.13, 108), "Базовый оригинал")
			draw_string(font, Vector2(viewport.x * 0.44, 108), "Пробная сборка")
			draw_string(font, Vector2(viewport.x * 0.72, 108), "Одетый оригинал")


func _reference(category: String, ground: Vector2, height: float) -> void:
	var entry: Dictionary = manifest["sources"][category]
	var texture: Texture2D = textures[entry["texture"]]
	var bounds: Array = entry["bounds"]
	var anchor: Vector2 = _point(entry["ground"]) - Vector2(float(bounds[0]), float(bounds[1]))
	var factor: float = height / float(entry["height"])
	draw_texture_rect(texture, Rect2(ground - anchor * factor, texture.get_size() * factor), false)


func _sheet(category: String, viewport: Vector2) -> void:
	var index: int = 0
	var width: float = (viewport.x - 32.0) / 5.0
	var height: float = (viewport.y - 128.0) / 4.0
	var font: Font = ThemeDB.fallback_font
	for row: Dictionary in manifest["modules"]:
		if row["category"] != category:
			continue
		@warning_ignore("integer_division")
		var origin := Vector2(16.0 + (index % 5) * width, 105.0 + (index / 5) * height)
		var border: Color = QUALITY_COLORS[row["quality"]]
		draw_rect(Rect2(origin, Vector2(width - 6, height - 4)), Color("#596370"), false)
		draw_string(font, origin + Vector2(6, 18), "%s · %s" % [row["quality"], row["id"]], HORIZONTAL_ALIGNMENT_LEFT, width - 12, 12, border)
		if row["texture"] != null:
			var texture: Texture2D = textures[row["texture"]]
			var factor: float = minf((width - 20) / texture.get_width(), (height - 29) / texture.get_height())
			var extent: Vector2 = texture.get_size() * factor
			draw_texture_rect(texture, Rect2(origin + Vector2((width - extent.x) * 0.5, 23), extent), false)
		index += 1


func _assembly(ground: Vector2, height: float, outfit: bool, debug: bool) -> void:
	for row: Dictionary in manifest["modules"]:
		var category: String = row["category"]
		if row["texture"] == null or (category == "body" and not show_body) or (category == "outfit" and (not outfit or not show_outfit)):
			continue
		var source: Dictionary = manifest["sources"][category]
		var factor: float = height / float(source["height"])
		var transform: Transform2D = _bone(row["bone"], source["pivots"])
		var position: Vector2 = ground + transform.origin * factor
		draw_set_transform(position, transform.get_rotation(), Vector2.ONE * factor)
		var texture: Texture2D = textures[row["texture"]]
		var rect := Rect2(-_point(row["pivot_px"]), texture.get_size())
		draw_texture_rect(texture, rect, false)
		if debug:
			var color: Color = QUALITY_COLORS[row["quality"]]
			draw_rect(rect, color, false, 1.0 / factor)
			draw_circle(Vector2.ZERO, 3.0 / factor, color)
	draw_set_transform(Vector2.ZERO)


func _bone(name: String, pivots: Dictionary) -> Transform2D:
	if name == "root":
		return Transform2D.IDENTITY
	var parent_name: String = parents[name]
	var offset: Vector2 = _point(pivots[name]) - _point(pivots[parent_name])
	return _bone(parent_name, pivots) * Transform2D(angles.get(name, 0.0), offset)


func _point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


func _report(folder: String) -> void:
	get_window().size = Vector2i(1280, 820)
	var bar: Node = get_child(0)
	bar.hide()
	var failed: bool = false
	for index in range(MODES.size() + 1):
		mode = mini(index, MODES.size() - 1)
		if index == MODES.size():
			mode = 6
			angles.assign({"upper_arm_left": 0.52, "forearm_left": -1.57, "thigh_left": -0.52, "shin_left": 1.57})
		queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		failed = image.save_png(folder.path_join("module-%d.png" % index)) != OK or failed
	get_tree().quit(1 if failed else 0)
