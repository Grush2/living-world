extends "res://tests/run_water_animation_gui.gd"

const CAMERA_CENTER := Vector2(1920, 1700)

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 3:
		printerr("Укажите папку результата и имя набора")
		quit(2)
		return
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_renderer = WorldRenderer.new()
	_viewport.add_child(_renderer)
	var world := WorldData.new(128, 128, 981518787)
	world.terrain.fill(WorldData.Terrain.DEEP_WATER)
	world.biome.fill(WorldData.Biome.WATER)
	world.elevation.fill(0.25)
	var sheet := Image.create_empty(CAPTURE_SIZE.x * 2, CAPTURE_SIZE.y * 2, false, Image.FORMAT_RGBA8)
	var failures := 0
	var legacy_shader: Shader
	if args.size() == 3:
		var legacy_source: String = FileAccess.get_file_as_string(args[2])
		if legacy_source.is_empty():
			printerr("Не удалось прочитать прежний шейдер: ", args[2])
			quit(2)
			return
		legacy_shader = Shader.new()
		legacy_shader.code = legacy_source
	for zoom: float in [0.20, 0.35, 0.60, 2.0]:
		await _capture(world, true, zoom, Vector2(CAPTURE_SIZE) * 0.5 - CAMERA_CENTER * zoom)
		var surface: ShaderMaterial = _renderer.material
		if legacy_shader != null:
			surface.shader = legacy_shader
		var frames: Array[Image] = []
		for mode in range(4):
			surface.set_shader_parameter("water_animation_enabled", mode != 1)
			surface.set_shader_parameter("glint_strength", 0.0 if mode == 2 else _renderer.glint_strength)
			surface.set_shader_parameter("wave_amplitude", 0.0 if mode == 3 else _renderer.wave_amplitude)
			var frame: Image = await _at_phase(surface, 1.25)
			frames.append(frame)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, CAPTURE_SIZE), Vector2i(mode % 2, mode >> 1) * CAPTURE_SIZE)
		var middle := Rect2i(16, 16, CAPTURE_SIZE.x - 32, CAPTURE_SIZE.y - 32)
		var band_amplitude: float = _diagonal_amplitude(frames[3], frames[1], middle, zoom)
		print("zoom=", zoom, " on/off=", _difference(frames[0], frames[1], middle),
			" uv/off=", _difference(frames[2], frames[1], middle),
			" glint/off=", _difference(frames[3], frames[1], middle),
			" diagonal amplitude=", band_amplitude)
		if args[1] == "after" and zoom <= 0.35 and band_amplitude > 0.001:
			printerr("Выраженная диагональная гармоника при масштабе ", zoom)
			failures += 1
		if sheet.save_png(args[0].path_join("%s-%.2f.png" % [args[1], zoom])) != OK:
			quit(1)
			return
	quit(1 if failures > 0 else 0)


func _diagonal_amplitude(glint: Image, still: Image, area: Rect2i, zoom: float) -> float:
	var projection := Vector2.ZERO
	var samples := 0
	for y in range(area.position.y, area.end.y, 3):
		for x in range(area.position.x, area.end.x, 3):
			var world: Vector2 = CAMERA_CENTER + (Vector2(x + 0.5, y + 0.5) - Vector2(CAPTURE_SIZE) * 0.5) / zoom
			var angle: float = TAU * world.dot(Vector2(0.30, 0.95)) / _renderer.wave_scale
			var delta: float = glint.get_pixel(x, y).g - still.get_pixel(x, y).g
			projection += Vector2(cos(angle), sin(angle)) * delta
			samples += 1
	return 2.0 * projection.length() / samples
