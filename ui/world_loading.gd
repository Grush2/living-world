extends CanvasLayer

# Each completed unit represents a real stage, not a time estimate.
var bar := ProgressBar.new()
var detail := Label.new()
var _units := 0
var _tests := 0


func setup(title: String, from_title: bool, restoring: bool) -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var background := ColorRect.new()
	background.color = Color("#101d19")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	background.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	center.add_child(stack)
	stack.custom_minimum_size.x = 375
	stack.add_theme_constant_override("separation", 13)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("#ebc781"))
	label.add_theme_font_size_override("font_size", 26)
	stack.add_child(label)
	bar.custom_minimum_size.y = 7
	bar.show_percentage = false
	for key in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#d9b677") if key == "fill" else Color("#385347")
		style.set_corner_radius_all(3)
		bar.add_theme_stylebox_override(key, style)
	stack.add_child(bar)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_color_override("font_color", Color("#c1d9ca"))
	detail.add_theme_font_size_override("font_size", 15)
	stack.add_child(detail)
	# Entry, tests (debug), landscape, population, view and optional restore.
	_units = 1 + (3 if from_title else 0) + (2 if restoring else 0)
	bar.max_value = _units
	detail.text = "Подготовка…"


func before_suite(index: int, total: int) -> void:
	_tests = total
	bar.max_value = _units + total
	bar.value = index + 1
	detail.text = "Проверка мира · %d из %d" % [index + 1, total]
	await get_tree().process_frame


func stage(completed: int, caption: String) -> void:
	bar.value = _tests + completed
	detail.text = caption
	await get_tree().process_frame


func finish() -> void:
	bar.value = bar.max_value
	detail.text = "Готово"
	await get_tree().process_frame
	queue_free()

