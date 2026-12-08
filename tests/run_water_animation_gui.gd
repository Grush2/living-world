extends "res://tests/run_terrain_transitions_gui.gd"


func _run() -> void:
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_renderer = WorldRenderer.new()
	_viewport.add_child(_renderer)
	var world: WorldData = _fixture()
	var before: Image = await _capture(world, true, 2.0, OFFSET)
	var surface: ShaderMaterial = _renderer.material
	if "movie" in OS.get_cmdline_user_args():
		root.size = CAPTURE_SIZE
		var preview := TextureRect.new()
		preview.texture = _viewport.get_texture()
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		root.add_child(preview)
		preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for i in range(180):
			await process_frame
		quit(0)
		return

	var first: Image = await _at_phase(surface, 0.0)
	var later: Image = await _at_phase(surface, 2.0)
	var shallow := Rect2i(OFFSET + Vector2i(469, 151), Vector2i(25, 30))
	var deep := Rect2i(OFFSET + Vector2i(533, 276), Vector2i(25, 28))
	var land := Rect2i(OFFSET + Vector2i(16, 16), Vector2i(25, 25))
	_check(_difference(first, later, shallow) > 0.001, "Мелководье меняется со временем")
	_check(_difference(first, later, deep) > 0.001, "Глубокая вода меняется со временем")
	_check(_difference(first, later, land) == 0.0, "Текстура суши неподвижна")
	var coast := Rect2i(OFFSET + Vector2i(448, 172), Vector2i(5, 24))
	var wet_inner := Rect2i(OFFSET + Vector2i(472, 172), Vector2i(5, 24))
	_check(_difference(first, later, coast) < _difference(first, later, wet_inner),
		"Движение текстуры слабее у берега")
	_check(is_equal_approx(surface.get_shader_parameter("shallow_intensity"), 0.55)
		and is_equal_approx(surface.get_shader_parameter("deep_intensity"), 0.85),
		"Для двух глубин заданы разные интенсивности")
	var rollover: Image = await _at_phase(surface, 3600.0)
	_check(_difference(first, rollover, shallow) <= 0.001 and _difference(first, rollover, deep) <= 0.001,
		"Цикл TIME замыкается без заметного скачка")
	var shift := Vector2i(9, 8)
	_renderer.position = OFFSET + shift
	var moved: Image = await _at_phase(surface, 0.0)
	var shifted := Rect2i(shallow.position + shift, shallow.size)
	_check(first.get_region(shallow).get_data() == moved.get_region(shifted).get_data(),
		"Фиксированная фаза сохраняется в мировых координатах при движении камеры")
	_renderer.position = OFFSET
	surface.set_shader_parameter("water_animation_enabled", false)
	first = await _at_phase(surface, 0.0)
	later = await _at_phase(surface, 2.0)
	_check(first.get_data() == later.get_data(), "При отключении анимации изображение стабильно")
	_check(_difference(before, first, land) == 0.0, "Переключатель воды не влияет на сушу")
	surface.set_shader_parameter("water_animation_enabled", true)
	# Однотонные контрольные материалы позволяют проверить смесь глубин и маску берега.
	var pigment := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	pigment.fill(Color.RED)
	surface.set_shader_parameter("water_shallow", ImageTexture.create_from_image(pigment))
	pigment.fill(Color.BLUE)
	surface.set_shader_parameter("water_deep", ImageTexture.create_from_image(pigment))
	surface.set_shader_parameter("glint_strength", 0.0)
	first = await _at_phase(surface, 0.0)
	later = await _at_phase(surface, 2.0)
	_check(first.get_data() == later.get_data(), "Маска берега и граница глубин не движутся вместе с UV")
	var mixed_depth: bool = false
	for y in range(OFFSET.y + 250, OFFSET.y + 264):
		var pixel: Color = first.get_pixel(OFFSET.x + 544, y)
		mixed_depth = mixed_depth or (pixel.r > 0.15 and pixel.b > 0.22)
	_check(mixed_depth, "На стыке мелководья и глубины присутствует непрерывная смесь")

	for scale: float in [0.6, 0.08]:
		await _capture(world, true, scale, OFFSET)
		var low: ShaderMaterial = _renderer.material
		first = await _at_phase(low, 0.0)
		later = await _at_phase(low, 2.0)
		var expected_motion: bool = scale > 0.1
		_check((first.get_data() != later.get_data()) == expected_motion,
			"Эффект на масштабе %.2f ограничен по размеру пикселя" % scale)

	var game: SavedSimulation = SaveGameTest.new()._fixture()
	var codec := SimulationSnapshot.new()
	var snapshot: Dictionary = codec.capture(game)
	var before_data: String = JSON.stringify(snapshot, "", true, true)
	game.runner.set_paused(true)
	await _capture(world, true, 2.0, OFFSET)
	surface = _renderer.material
	surface.set_shader_parameter("water_time_override", -1.0)
	first = await _frame()
	for i in range(20):
		await process_frame
	later = await _frame()
	_check(_difference(first, later, shallow) > 0.0 and game.runner.get_current_tick() == 0,
		"Реальное TIME анимирует воду на паузе")
	_renderer.set(&"water_animation_enabled", false)
	first = await _frame()
	await create_timer(0.25).timeout
	later = await _frame()
	_check(first.get_data() == later.get_data(), "Свойство узла останавливает все эффекты реального TIME")
	_check(_renderer.material == surface and surface.get_shader_parameter("water_animation_enabled") == false,
		"Свойство узла обновляет текущий материал без его замены")
	var other := WorldRenderer.new()
	other.set_world(world)
	_check(other.material != surface and (other.material as ShaderMaterial).get_shader_parameter("water_animation_enabled"),
		"Другой рендерер сохраняет собственный включённый материал")
	other.free()
	_renderer.set(&"water_animation_enabled", true)
	first = await _frame()
	await create_timer(0.25).timeout
	later = await _frame()
	_check(_difference(first, later, shallow) > 0.0 and _difference(first, later, deep) > 0.0,
		"Повторное включение возобновляет анимацию обеих глубин без перезапуска")
	for speed: float in [1.0, 2.0, 5.0]:
		game.runner.set_speed(speed)
		var phase: Image = await _at_phase(surface, 1.0)
		if speed == 1.0:
			first = phase
		_check(first.get_data() == phase.get_data(), "На скорости ×%d фаза воды та же" % int(speed))
	game.runner.set_speed(1.0)
	game.runner.set_paused(false)
	_check(JSON.stringify(codec.capture(game), "", true, true) == before_data, "Анимация не меняет снимок симуляции")
	for version: int in [1, 2, 3]:
		var legacy: Dictionary = snapshot.duplicate(true)
		legacy["schema_version"] = version
		if version == 1:
			legacy["game_version"] = SimulationSnapshot.LEGACY_GAME_VERSION
		if version < 3:
			legacy["world"].erase("water_types")
		legacy["resources"].erase("regrowth")
		var loaded: SavedSimulation = codec.restore(legacy)
		_check(loaded != null, "Анимация совместима со схемой %d" % version)
		if loaded != null:
			_renderer.set_world(loaded.world)
			var restored: ShaderMaterial = _renderer.material
			_check(restored.get_shader_parameter("water_animation_enabled")
				and restored.get_shader_parameter("water_time_override") == -1.0,
				"Схема %d не задаёт фазу воды" % version)
	print("Water animation GUI: ", _checks - _failures, "/", _checks, ", failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _at_phase(surface: ShaderMaterial, phase: float) -> Image:
	surface.set_shader_parameter("water_time_override", phase)
	return await _frame()


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _difference(first: Image, second: Image, rect: Rect2i) -> float:
	var total: float = 0.0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var delta: Color = first.get_pixel(x, y) - second.get_pixel(x, y)
			total += absf(delta.r) + absf(delta.g) + absf(delta.b)
	return total / (3.0 * rect.get_area())
