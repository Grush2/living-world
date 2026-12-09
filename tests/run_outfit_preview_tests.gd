extends SceneTree

const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")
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
	preview.select_mode(Preview.OUTFIT_BARE)
	_check(preview._single_index() == 5 and not preview.pair_buttons[0].disabled
		and preview._texture(5) == preview.masters[5], "Bare outfit uses cleaned Composite")
	preview.mode_control.grab_focus()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key)
	var echo: InputEventKey = key.duplicate()
	echo.echo = true
	root.push_input(echo)
	var release: InputEventKey = key.duplicate()
	release.pressed = false
	root.push_input(release)
	await process_frame
	_check(preview.mode == Preview.OUTFIT_PEASANT and preview._single_index() == 4
		and not preview.mode_control.get_popup().visible, "Space switches exactly once to cleaned peasant set")
	var button: Button = preview.pair_buttons[0]
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		root.push_input(click, true)
	await process_frame
	_check(preview.mode == Preview.OUTFIT_BARE, "Visible switch button returns to bare state")
	var same_scale: bool = true
	var same_anchor: bool = true
	var mirror_ok: bool = true
	var anchor: Vector2 = Preview.Builder.point(preview.data["anchor"])
	# Keep the original canvas-anchor assertions for the uncorrected diagnostic view.
	# The corrected view also has separate image-contact regression checks.
	preview.outfit_alignment_enabled = false
	for resolution in range(4):
		preview.resolution = resolution
		preview.select_mode(Preview.OUTFIT_BARE)
		var scale_value: float = preview.view_scale()
		var foot: Vector2 = preview._foot(0, 1)
		var factor: float = float(preview.data["low_factor"])
		var origin: Vector2 = Preview.Builder.point(preview.data["canvas"])
		var pixel: Vector2 = anchor if resolution < 2 else (anchor - origin) * factor
		for mode in [Preview.OUTFIT_BARE, Preview.OUTFIT_PEASANT, Preview.OUTFIT_OVERLAY, Preview.OUTFIT_SIDE_BY_SIDE]:
			preview.select_mode(mode)
			same_scale = same_scale and is_equal_approx(preview.view_scale(), scale_value)
			if mode != Preview.OUTFIT_SIDE_BY_SIDE:
				same_anchor = same_anchor and preview._foot(0, 1).is_equal_approx(foot)
			for index in [4, 5]:
				preview.mirrored = false
				var normal: Vector2 = preview.texture_to_screen(index, pixel + Vector2(10, -5), foot)
				same_anchor = same_anchor and preview.texture_to_screen(index, pixel, foot).is_equal_approx(foot)
				preview.mirrored = true
				var reflected: Vector2 = preview.texture_to_screen(index, pixel + Vector2(10, -5), foot)
				mirror_ok = mirror_ok and is_equal_approx(normal.x + reflected.x, foot.x * 2.0) \
					and is_equal_approx(normal.y, reflected.y)
			preview.mirrored = false
	_check(same_scale, "Same scale in all outfit views and resolutions")
	_check(same_anchor, "Same character position and anchor during outfit switches")
	_check(mirror_ok, "Both outfits mirror around the shared foot anchor")
	preview.outfit_alignment_enabled = true
	preview.select_mode(Preview.OUTFIT_SIDE_BY_SIDE)
	_check(not preview.diff.visible and preview._foot(0, 2).x < preview._foot(1, 2).x, "Side-by-side view separates both states")
	preview.select_mode(Preview.OUTFIT_OVERLAY)
	preview.opacity_slider.value = 25.0
	preview.mirrored = true
	preview.refresh()
	_check(preview.diff.visible and preview.opacity_slider.editable \
		and is_equal_approx(preview.diff_material.get_shader_parameter("second_weight"), 0.75) \
		and preview.diff_material.get_shader_parameter("first_texture") == preview._texture(5) \
		and preview.diff_material.get_shader_parameter("second_texture") == preview._texture(4) \
		and preview.diff_material.get_shader_parameter("mirrored"), "Overlay uses both cleaned textures and the live slider")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		preview.capture = true
		preview.controls.hide()
		preview.show_anchor = true
		for index in range(4):
			preview.resolution = [0, 1, 2, 3][index]
			preview.background = index % 2
			preview.mirrored = index == 2
			preview.select_mode(Preview.OUTFIT_OVERLAY if index == 1 else Preview.OUTFIT_SIDE_BY_SIDE)
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(args[0].path_join("outfits-%d.png" % index)) != OK:
				quit(2)
				return
	print("Outfit preview: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		printerr("[FAIL] ", label)
