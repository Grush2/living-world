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
	var contacts: Vector2i = Preview.OUTFIT_IMAGES
	var canvas_anchor: Vector2 = Preview.Builder.point(preview.data["anchor"])
	var raster_contact: Dictionary[int, Vector2] = {}
	var valid_contact: bool = true
	for index in [contacts.x, contacts.y]:
		var master: Image = preview.masters[index].get_image()
		var contact: Vector2 = Preview.OUTFIT_CONTACTS[index]
		# Find the half-alpha crossing in the manually identified forefoot column,
		# sampling pixel centers. The raised foot is outside this column.
		var x: int = floori(contact.x)
		var y: int = floori(contact.y - 0.5)
		var above: float = master.get_pixel(x, y).a
		var below: float = master.get_pixel(x, y + 1).a
		valid_contact = valid_contact and above > 0.5 and below < 0.5
		raster_contact[index] = Vector2(x + 0.5, y + 0.5 + inverse_lerp(above, below, 0.5))
		print("Contact ", index, ": ", raster_contact[index], " bounds ", master.get_used_rect())
	_check(valid_contact, "Both support landmarks cross the real forefoot/sole alpha edge")
	preview.select_mode(Preview.OUTFIT_BARE)
	preview.resolution = 1
	preview.outfit_alignment_enabled = false
	var foot: Vector2 = preview._foot(0, 1)
	var bare: Vector2 = preview.texture_to_screen(contacts.x, raster_contact[contacts.x], foot)
	var dressed: Vector2 = preview.texture_to_screen(contacts.y, raster_contact[contacts.y], foot)
	var before: Vector2 = dressed - bare
	print("Measured legacy displacement (master px): ", before)
	_check(before.distance_to(Vector2(4, 1)) < 0.1 and foot == preview._foot(0, 1),
		"Legacy render reproduces the relative foot jump with a stationary marker")
	preview.outfit_alignment_enabled = true
	var contact_ok: bool = true
	var mirror_ok: bool = true
	var proportions: bool = true
	for resolution in range(4):
		preview.resolution = resolution
		var scale_value: float = preview.view_scale()
		var low_factor: float = float(preview.data["low_factor"])
		var canvas_origin: Vector2 = Preview.Builder.point(preview.data["canvas"])
		for mirror in [false, true]:
			preview.mirrored = mirror
			for mode in [Preview.OUTFIT_BARE, Preview.OUTFIT_PEASANT, Preview.OUTFIT_SIDE_BY_SIDE, Preview.OUTFIT_OVERLAY]:
				preview.select_mode(mode)
				foot = preview._foot(0, 1)
				for index in [contacts.x, contacts.y]:
					var image_point: Vector2 = raster_contact[index]
					if resolution >= 2:
						image_point = (image_point - canvas_origin) * low_factor
					var drawn: Vector2 = preview.texture_to_screen(index, image_point, foot)
					contact_ok = contact_ok and drawn.distance_to(foot) < 0.1 * scale_value
					var rect: Rect2 = preview._image_rect(index, foot)
					var normalized: Vector2 = rect.size / preview._texture(index).get_size()
					var expected_scale: float = scale_value / low_factor if resolution >= 2 else scale_value
					proportions = proportions and normalized.is_equal_approx(Vector2.ONE * expected_scale)
					var master_anchor: Vector2 = canvas_anchor if resolution < 2 else (canvas_anchor - canvas_origin) * low_factor
					var reflected: Vector2 = preview.texture_to_screen(index, master_anchor, foot)
					var expected: Vector2 = (canvas_anchor - Preview.OUTFIT_CONTACTS[index]) * scale_value
					if mirror:
						expected.x = -expected.x
					mirror_ok = mirror_ok and (reflected - foot).distance_to(expected) < 0.001
	_check(contact_ok, "Real support contact meets the common ground at master, 128 px and B")
	_check(mirror_ok, "The per-outfit translation mirrors around the common origin")
	_check(proportions, "Registration is a translation and preserves both sprite axes")
	preview.select_mode(Preview.OUTFIT_BARE)
	preview.resolution = 2
	preview.mirrored = false
	foot = preview._foot(0, 1)
	var measured: Array[Vector2] = []
	for index in [contacts.x, contacts.y]:
		var image: Image = preview.reduced[index].get_image()
		var expected: Vector2 = (Preview.OUTFIT_CONTACTS[index] - Preview.Builder.point(preview.data["canvas"])) \
			* float(preview.data["low_factor"])
		measured.append(Vector2(expected.x, _reduced_contact_y(image, expected)))
	var reduced_before: Vector2 = measured[1] - measured[0]
	var reduced_after: Vector2 = preview.texture_to_screen(contacts.y, measured[1], foot) \
		- preview.texture_to_screen(contacts.x, measured[0], foot)
	print("Measured reduced PNG displacement before/after (128 px): ", reduced_before, " / ", reduced_after)
	_check(is_finite(reduced_before.y) and reduced_before.x > 0.8 and reduced_after.length() < 0.1,
		"Independently sampled 128 px alpha edge stays within a tenth of a working pixel")
	preview.select_mode(Preview.OUTFIT_BARE)
	preview.resolution = 1
	preview.mirrored = false
	preview.refresh()
	preview.mode_control.grab_focus()
	await process_frame
	foot = preview._foot(0, 1)
	var stable: bool = true
	for step in range(12):
		if step % 2 == 0:
			for pressed: bool in [true, false]:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_SPACE
				key.keycode = KEY_SPACE
				key.pressed = pressed
				root.push_input(key)
		else:
			var button: Button = preview.pair_buttons[0]
			for pressed: bool in [true, false]:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = button.get_global_rect().get_center()
				click.pressed = pressed
				root.push_input(click, true)
		await process_frame
		var expected_index: int = contacts.y if step % 2 == 0 else contacts.x
		var actual_index: int = preview._single_index()
		stable = stable and actual_index == expected_index and preview._foot(0, 1).is_equal_approx(foot)
		stable = stable and preview.outfit_contact_on_screen(actual_index, foot).is_equal_approx(foot)
	_check(stable, "Twelve alternating keyboard and button switches show no accumulated drift")
	bare = preview.texture_to_screen(contacts.x, raster_contact[contacts.x], foot)
	dressed = preview.texture_to_screen(contacts.y, raster_contact[contacts.y], foot)
	print("Measured corrected displacement (master px): ", dressed - bare)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		preview.capture = true
		preview.controls.hide()
		preview.outfit_foot_zoom = true
		preview.show_anchor = true
		preview.set_transparency(50)
		for index in range(4):
			preview.outfit_alignment_enabled = index % 2 == 1
			preview.select_mode(Preview.OUTFIT_SIDE_BY_SIDE if index < 2 else Preview.OUTFIT_OVERLAY)
			await process_frame
			await RenderingServer.frame_post_draw
			var file: String = args[0].path_join("contact-%d.png" % index)
			if root.get_texture().get_image().save_png(file) != OK:
				quit(2)
				return
	print("Outfit contact: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _reduced_contact_y(image: Image, contact: Vector2) -> float:
	var left: int = floori(contact.x - 0.5)
	var fraction: float = contact.x - 0.5 - left
	var previous: float = 0.0
	for y in range(floori(contact.y) - 3, floori(contact.y) + 4):
		var a: float = lerpf(image.get_pixel(left, y).a, image.get_pixel(left + 1, y).a, fraction)
		if previous > 0.5 and a <= 0.5:
			return y - 0.5 + inverse_lerp(previous, a, 0.5)
		previous = a
	return NAN


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[OK] ", label)
	else:
		failed += 1
		printerr("[FAIL] ", label)
