extends SceneTree

const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")
const MODES: Array[int] = [Preview.OUTFIT_BARE, Preview.OUTFIT_PEASANT, Preview.OUTFIT_SIDE_BY_SIDE, Preview.OUTFIT_OVERLAY]
var passed: int
var failed: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 820)
	var preview: Preview = Scene.instantiate()
	root.add_child(preview)
	await process_frame
	await process_frame
	preview.show_anchor = false
	var resolutions: Array[int] = [1, 2, 3]
	for mode: int in MODES:
		var mode_ok: bool = true
		preview.select_mode(mode)
		for resolution: int in resolutions:
			preview.resolution = resolution
			for mirror: bool in [false, true]:
				preview.mirrored = mirror
				var off: Image = await _render(preview, false)
				var on: Image = await _render(preview, true)
				for index: int in _shown_indices(mode):
					var foot: Vector2 = _foot(preview, index)
					var point: Vector2 = _screen_point(preview, index, "eye", foot)
					var tint: Color = _outfit_color(index)
					var estimate: Vector2 = _screen_point(preview, index, "pelvis", foot)
					var eye_ok: bool = _pressed_marker(preview, on, off, point, tint)
					var estimate_ok: bool = _pressed_marker(preview, on, off, estimate, tint)
					if not eye_ok or not estimate_ok:
						print("mode=%d resolution=%d mirror=%s index=%d eye=%s %s estimate=%s %s view=%s image=%s" %
							[mode, resolution, mirror, index, point, eye_ok, estimate, estimate_ok, preview.get_viewport_rect(), on.get_size()])
					mode_ok = mode_ok and eye_ok and estimate_ok
		_check(mode_ok, "Rendered visible and estimate colors in mode %d, master/128/B, normal/mirrored" % mode)

	preview.resolution = 1
	preview.mirrored = false
	preview.select_mode(Preview.OUTFIT_PEASANT)
	var foot: Vector2 = preview._foot(0, 1)
	var point: Vector2 = _screen_point(preview, 4, "wrist", foot)
	var original_anchor: Vector2 = Preview.Builder.point(preview.data["anchor"])
	var uncorrected: Vector2 = point + Preview.OUTFIT_CONTACTS[4] - original_anchor
	var corrected_on: Image = await _render(preview, true)
	preview.outfit_alignment_enabled = false
	var uncorrected_on: Image = await _render(preview, true)
	var corrected_pixel: Vector2i = _framebuffer_point(preview, corrected_on, point)
	var uncorrected_pixel: Vector2i = _framebuffer_point(preview, corrected_on, uncorrected)
	_check(_close_color(corrected_on, corrected_pixel, Preview.OUTFIT_PEASANT_LANDMARK)
		and not _close_color(corrected_on, uncorrected_pixel, Preview.OUTFIT_PEASANT_LANDMARK)
		and _close_color(uncorrected_on, uncorrected_pixel, Preview.OUTFIT_PEASANT_LANDMARK),
		"Actual wrist pixels follow the contact correction and legacy comparison")
	preview.outfit_alignment_enabled = true

	preview.select_mode(13)
	preview.flip_comparison()
	var legacy_off: Image = await _render(preview, false)
	var legacy_on: Image = await _render(preview, true)
	var legacy_foot: Vector2 = preview._foot(0, 1)
	var legacy_eye: Vector2 = legacy_foot + Vector2(127, 59) - original_anchor
	_check(_pressed_marker(preview, legacy_on, legacy_off, legacy_eye, Preview.COLORS[0]),
		"Prior edge comparison still draws its original landmarks")

	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		preview.resolution = 0
		preview.show_anchor = true
		for step in range(MODES.size()):
			preview.select_mode(MODES[step])
			var snapshot: Image = await _render(preview, true)
			if snapshot.save_png(args[0].path_join("landmarks-%d.png" % step)) != OK:
				quit(2)
				return
	print("Outfit landmarks: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _shown_indices(mode: int) -> Array[int]:
	if mode == Preview.OUTFIT_BARE:
		return [5]
	if mode == Preview.OUTFIT_PEASANT:
		return [4]
	return [5, 4]


func _foot(preview: Preview, index: int) -> Vector2:
	if preview.mode == Preview.OUTFIT_SIDE_BY_SIDE:
		return preview._foot(0 if index == 5 else 1, 2)
	return preview._foot(0, 1)


func _screen_point(preview: Preview, index: int, id: String, foot: Vector2) -> Vector2:
	var master_point: Vector2 = Preview.Builder.point(preview.data["images"][Preview.NAMES[index]]["points"][id])
	var offset: Vector2 = master_point - Preview.OUTFIT_CONTACTS[index]
	if preview.mirrored:
		offset.x = -offset.x
	return foot + offset * preview.view_scale()


func _outfit_color(index: int) -> Color:
	return Preview.OUTFIT_COMPOSITE_LANDMARK if index == 5 else Preview.OUTFIT_PEASANT_LANDMARK


func _render(preview: Preview, enabled: bool) -> Image:
	preview.landmark_toggle.button_pressed = enabled
	preview.refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _framebuffer_point(preview: Preview, image: Image, point: Vector2) -> Vector2i:
	return Vector2i((point * Vector2(image.get_size()) / preview.get_viewport_rect().size).round())


func _pressed_marker(preview: Preview, on: Image, off: Image, center: Vector2, tint: Color) -> bool:
	var pixel: Vector2i = _framebuffer_point(preview, on, center)
	for y in range(-5, 6):
		for x in range(-5, 6):
			var point: Vector2i = pixel + Vector2i(x, y)
			if _close_color(on, point, tint) and not _close_color(off, point, tint):
				return true
	return false


func _close_color(image: Image, point: Vector2i, tint: Color) -> bool:
	var color: Color = image.get_pixelv(point)
	return Vector3(color.r - tint.r, color.g - tint.g, color.b - tint.b).length() < 0.18


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		printerr("[FAIL] ", label)
