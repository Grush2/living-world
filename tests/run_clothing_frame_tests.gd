extends SceneTree

const Builder = preload("res://tools/prepare_clothing_frame.gd")
const Preview = preload("res://tests/modular_clothing_preview.gd")
const Scene: PackedScene = preload("res://tests/modular_clothing_preview.tscn")
var passed: int
var failed: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var sources: Array[String] = [Builder.REFERENCE, Builder.BODY, Builder.MASKS,
		Builder.Alignment.OUTPUT + "reference_master.png", Builder.PNG.OUTPUT + "composite_master.png"]
	var before: PackedStringArray = []
	for path: String in sources:
		before.append(FileAccess.get_sha256(path))
	var trial: String = args[0].path_join("clothing-rebuild")
	var rebuilt: bool = Builder.build(trial)
	var files: PackedStringArray = DirAccess.get_files_at(Builder.OUTPUT)
	var count: int = 0
	for file: String in files:
		if not file.ends_with(".import"):
			count += 1
			rebuilt = rebuilt and FileAccess.get_sha256(trial.path_join(file)) == FileAccess.get_sha256(Builder.OUTPUT + file)
	_check(rebuilt and count == 13, "Rebuild of textures, missing masks and manifest")
	var unchanged: bool = true
	for index in range(sources.size()):
		unchanged = unchanged and before[index] != "" and FileAccess.get_sha256(sources[index]) == before[index]
	_check(unchanged, "Originals and masks unchanged")
	var scene: Preview = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_clothing_active(true)
	var sample: Array[Vector2i] = [Vector2i(68, 420), Vector2i(60, 170), Vector2i(120, 265), Vector2i(163, 552)]
	var wardrobe = scene.clothing
	if not scene.clothing_active:
		quit(1)
		return
	var valid: bool = true
	var masks: bool = true
	var difference: int = 0
	var assembly: Image = wardrobe.assembly(15)
	var ref: Image = wardrobe.original
	var visible: int = 0
	for y in range(ref.get_height()):
		for x in range(ref.get_width()):
			var source: Color = ref.get_pixel(x, y)
			var result: Color = assembly.get_pixel(x, y)
			var owners: int = 0
			for index in range(wardrobe.layers.size()):
				var pixel: Color = wardrobe.layers[index].get_pixel(x, y)
				if pixel.a > 0.0:
					owners += 1
					valid = valid and pixel == source and wardrobe.hidden[index].get_pixel(x, y).a == 0.0
			masks = masks and owners <= 1
			if maxf(source.a, result.a) > 0.0:
				visible += 1
				if source.a != result.a or Vector3(source.r, source.g, source.b).distance_to(Vector3(result.r, result.g, result.b)) > 0.02:
					difference += 1
	print("Assembly diagnostic, visible union: %d, different RGBA above threshold: %d" % [visible, difference])
	_check(valid and masks, "Exclusive original RGBA support and separate missing areas")
	var order_ok: bool = Builder.IDS == ["trousers", "tunic", "belt", "sandals"]
	var sizes_ok: bool = true
	for index in range(wardrobe.layers.size()):
		var id: String = Builder.IDS[index]
		var reduced: Image = Builder.PNG.read_png(Builder.OUTPUT + id + "_128.png")
		sizes_ok = sizes_ok and reduced.get_size() == Vector2i(Builder.Alignment.point(wardrobe.frame["reduced_size"]))
		order_ok = order_ok and wardrobe.layers[index].get_pixelv(sample[index]).a > 0.9
	_check(order_ok, "Body then trousers, tunic, belt and sandals with foreground hands in the mask opening")
	_check(sizes_ok, "Common reduced canvas")
	for bits in range(16):
		scene.set_clothing_items(0)
		for index in range(scene.clothing_buttons.size()):
			if (bits & (1 << index)) != 0:
				scene.clothing_buttons[index].button_pressed = true
		var combined: Image = wardrobe.display_image()
		var correct: bool = wardrobe.worn == bits
		for index in range(sample.size()):
			var expected: Color = (wardrobe.layers[index] if (bits & (1 << index)) != 0 else wardrobe.body).get_pixelv(sample[index])
			correct = correct and combined.get_pixelv(sample[index]) == expected
		_check(correct, "Independent visual contribution, mask %02d" % bits)
	var anchor_ok: bool = true
	var mirror_ok: bool = true
	for resolution in [0, 1, 2, 3]:
		scene.resolution = resolution
		var foot := Vector2(456, 654)
		var size_scale: float = scene.view_scale()
		var small: bool = resolution >= 2
		var normal: Rect2 = wardrobe.image_rect(foot, size_scale, small, false)
		var mirror: Rect2 = wardrobe.image_rect(foot, size_scale, small, true)
		var origin: Vector2 = Builder.Alignment.point(wardrobe.frame["canvas"]) if small else Vector2.ZERO
		anchor_ok = anchor_ok and (normal.position + (Builder.Alignment.point(wardrobe.frame["anchor"]) - origin) * size_scale).is_equal_approx(foot)
		mirror_ok = mirror_ok and is_equal_approx(mirror.end.x - foot.x, foot.x - normal.position.x) and mirror.size == normal.size
	_check(anchor_ok, "Anchor at all scales")
	_check(mirror_ok, "Mirrored anchor and extent at all scales")
	scene.resolution = 0
	var preview_ok: bool = true
	for mode in range(wardrobe.TITLES.size()):
		scene.set_clothing_mode(mode)
		var raster: ImageTexture = wardrobe.texture(false)
		preview_ok = preview_ok and raster.get_size() == Vector2(ref.get_size())
		preview_ok = preview_ok and scene.clothing_opacity.editable == (mode == 7)
		await process_frame
	_check(preview_ok, "All preview modes through the scene")
	scene.set_clothing_mode(7)
	scene.clothing_opacity.value = 0.0
	var overlay_ok: bool = wardrobe.display_image().get_data() == ref.get_data()
	scene.clothing_opacity.value = 1.0
	overlay_ok = overlay_ok and wardrobe.display_image().get_data() == assembly.get_data()
	_check(overlay_ok, "Overlay endpoints through the slider")
	scene.set_clothing_active(false)
	_check(not scene.clothing_active and not scene.mode_control.disabled and not scene.clothing_controls.visible,
		"Previous comparison modes remain available")
	print("Clothing frame: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)
