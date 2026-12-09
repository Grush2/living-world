extends SceneTree

const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")
const Builder = preload("res://tools/prepare_body_alignment.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 820)
	var scene: Preview = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var layout_ok: bool = true
	for extent: Vector2i in [Vector2i(500, 360), Vector2i(960, 540), Vector2i(1280, 820)]:
		root.size = extent
		await process_frame
		await process_frame
		layout_ok = layout_ok and scene._view().position.x > scene.panel.get_global_rect().end.x
		layout_ok = layout_ok and scene.panel.get_global_rect().end.y <= root.get_visible_rect().end.y
	_check(layout_ok, "Заголовок и предпросмотр помещаются за прокручиваемой панелью при трёх размерах окна")
	var consistent: bool = true
	var transforms: bool = true
	var mask: bool = true
	var anchor_ok: bool = true
	var foot := Vector2(510, 610)
	var anchor: Vector2 = Builder.point(scene.data["anchor"])
	for res in range(4):
		scene.resolution = res
		scene.select_mode(3)
		var before: Array[Vector2] = []
		for part in range(3):
			before.append(scene._image_rect(part, foot).size)
		for mode in [0, 1, 2, 4, 5, 6]:
			scene.select_mode(mode)
			for part in range(3):
				consistent = consistent and scene._image_rect(part, foot).size.is_equal_approx(before[part])
			if mode >= 4:
				var pair: Vector2i = Preview.PAIRS[mode - 4]
				var screen: Rect2 = scene._view()
				for slot in range(2):
					var part: int = pair[slot]
					var sprite: Rect2 = scene._image_rect(part, scene._foot(0, 1))
					var parameter: Vector4 = scene.diff_material.get_shader_parameter("first_rect" if slot == 0 else "second_rect")
					var from_mask := Rect2(screen.position + Vector2(parameter.x, parameter.y) * screen.size,
						Vector2(parameter.z, parameter.w) * screen.size)
					mask = mask and sprite.position.distance_to(from_mask.position) < 0.001 and sprite.size.distance_to(from_mask.size) < 0.001
				await process_frame
				await RenderingServer.frame_post_draw
		for part in range(3):
			var source: Dictionary = scene.data["images"][Builder.NAMES[part]]
			var point: Vector2 = Builder.point(source["points"]["eye"])
			var sample: Vector2 = (point - Builder.point(source["offset"])) / float(source["scale"]) if res < 2 else (
				(point - Builder.point(scene.data["canvas"])) * float(scene.data["low_factor"]))
			var guide: Vector2 = scene._project(scene.aligned_offset(part, point), foot)
			transforms = transforms and guide.distance_to(scene.texture_to_screen(part, sample, foot)) < 0.001
			anchor_ok = anchor_ok and scene._project(scene.aligned_offset(part, anchor), foot) == foot
	_check(consistent, "Одиночный, парный и тройной режимы дают один масштаб")
	_check(transforms, "Разметка совпадает с мастером, 128 px и B")
	_check(mask, "Границы разностной маски совпадают с геометрией наложения для всех пар")
	_check(anchor_ok, "Общая опора стабильна")
	scene.select_mode(4)
	scene.resolution = 0
	scene.refresh()
	var original: Vector2 = scene.texture_to_screen(1, Vector2(200, 200), foot)
	scene.mirrored = true
	var mirrored: Vector2 = scene.texture_to_screen(1, Vector2(200, 200), foot)
	_check(is_equal_approx(original.x + mirrored.x, 2.0 * foot.x) and is_equal_approx(original.y, mirrored.y),
		"Зеркало отражает только X относительно опоры")
	scene.mirrored = false
	scene.mode_control.grab_focus()
	await process_frame
	_key(true)
	_key(true, true)
	_key(false)
	await process_frame
	_check(scene.alternate == 0 and not scene.mode_control.get_popup().visible,
		"Пробел, повтор и отпускание дают одно переключение без открытия сфокусированного списка")
	var switch: Button = scene.pair_buttons[0]
	_click(switch)
	await process_frame
	_check(scene.alternate == 1, "Реальный щелчок по кнопке переключает пару")
	scene.select_mode(4)
	scene.opacity_slider.value = 25.0
	var slider_ok: bool = scene.opacity_field.value == 25.0 and is_equal_approx(scene.opacity, 0.75)
	scene.opacity_field.value = 65.0
	slider_ok = slider_ok and scene.opacity_slider.value == 65.0 and is_equal_approx(scene.opacity, 0.35)
	scene.pair_buttons[3].pressed.emit()
	var shader_weight: float = scene.diff_material.get_shader_parameter("second_weight")
	_check(slider_ok and scene.opacity_field.value == 50.0 and is_equal_approx(shader_weight, 0.5),
		"Ползунок, поле и быстрый выбор синхронизируют прозрачность до вывода")
	scene.select_mode(0)
	_check(scene.pair_buttons[0].disabled and not scene.opacity_slider.editable and scene.diff_toggle.disabled,
		"Парные элементы недоступны в одиночном режиме")
	print("Body alignment GUI: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _key(pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.physical_keycode = KEY_SPACE
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)


func _click(button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		root.push_input(event, true)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		push_error(label)
