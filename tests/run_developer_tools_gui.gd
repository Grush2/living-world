extends "res://tests/run_plant_world_gui.gd"

const WOOD := ResourceData.ResourceType.WOOD
const STONE := ResourceData.ResourceType.STONE
const TARGETS: Array[int] = [Catalog.Ground.BRANCHES, Catalog.Ground.STONES, Catalog.Plant.RED_BERRIES, Catalog.Plant.BLUE_BERRIES]


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var folder: String = args[0]
	root.size = Vector2i(1280, 800)
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.world_seed = SEED
	root.add_child(main)
	var tools: Main.DeveloperTools = main.developer_tools
	if not OS.is_debug_build():
		var fixture := ResourceData.new(1, 1)
		fixture.set_initial_amount(0, 0, WOOD, 100.0)
		_check(tools == null and not fixture.debug_set_stock_fraction(Vector2i.ZERO, WOOD, 0.0)
			and not fixture.debug_advance_stock(Vector2i.ZERO, WOOD, 600), "Релиз не предоставляет панель и команды")
		_finish()
		return
	_check(tools != null and not tools._panel.visible and tools._timer.is_stopped(), "Панель закрыта при запуске")
	main.simulation.set_paused(true)
	_push_f8(false)
	_check(tools._panel.visible and not tools._timer.is_stopped(), "Физическое событие F8 открывает панель")
	_push_f8(true)
	_check(not tools._panel.visible and tools._timer.is_stopped(), "Логическое событие F8 закрывает панель и останавливает таймер")
	_push_f8(false)
	_check(main.save_slot._path == ProjectSettings.globalize_path(SaveSlot.DEFAULT_PATH)
		and not main._debug_save_active, "Открытие панели сохраняет обычный слот")
	_test_all_stocks()

	var nature: Nature = main.character_renderer.nature
	var full := Rect2(Vector2.ZERO, Vector2(main.world.width, main.world.height) * 32.0)
	var positions: Dictionary[int, Vector2] = {}
	for foot: Vector2 in nature.styles:
		var species: int = Catalog.species_for(nature.styles[foot])
		if species in TARGETS and not positions.has(species):
			positions[species] = foot
	_check(positions.size() == TARGETS.size(), "Найдены все четыре проверяемых ресурсных спрайта")
	var focus: Vector2 = positions.get(Catalog.Ground.BRANCHES, Vector2(1024, 1024))
	var zoom: float = 2.0
	main.camera_controller._apply_view(zoom, root.get_visible_rect().get_center() - focus * zoom)
	await process_frame
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = main.world_renderer.get_global_transform_with_canvas() * focus
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	var focus_cell := Vector2i((focus / 32.0).floor())
	_check(tools._selected == focus_cell and tools._buttons.has(WOOD), "Щелчок по сцене выбирает клетку и её запас")
	var previous_view := nature.styles.duplicate()
	var initial_tick: int = main.simulation.get_current_tick()
	for species: int in TARGETS:
		var foot: Vector2 = positions[species]
		var cell := Vector2i((foot / 32.0).floor())
		var kind: int = Nature._resource_kind(species)
		tools._select_cell(cell)
		tools._select_resource(kind)
		var neighboring_stock: PackedFloat32Array = main.resources.amounts.duplicate()
		var index: int = main.resources.get_resource_index(cell.x, cell.y, kind)
		tools._set_fraction(0.0)
		_check(foot not in nature.visible_trees(full), "Спрайт %d исчезает при истощении" % species)
		_check(foot not in nature.visible_trees(full, 0.15), "Истощённый спрайт %d скрыт на общем обзоре" % species)
		tools._advance()
		var renewed: bool = kind != STONE
		_check((foot in nature.visible_trees(full)) == renewed and nature.styles[foot] == previous_view[foot],
			"Регенерация спрайта %d следует правилам ресурса" % species)
		neighboring_stock[index] = main.resources.amounts[index]
		_check(main.resources.amounts == neighboring_stock
			and main.simulation.get_current_tick() == initial_tick, "Регенерация %d локальна" % species)
	_check(main._debug_save_active and main.save_slot._path.contains("living_world_debug_"),
		"Первое изменение переключает на уникальный отладочный слот")

	var path: String = folder.path_join("debug-test-%d.json" % Time.get_ticks_usec())
	main.save_slot = SaveSlot.new(path)
	var stocks: PackedFloat32Array = main.resources.amounts.duplicate()
	main._save_game()
	main._load_game()
	_check(main.save_slot.error.is_empty() and main.resources.amounts == stocks
		and main.character_renderer.nature.styles == previous_view, "Отдельный слот восстанавливает запасы и внешний вид")
	_check(tools._resources == main.resources and main._debug_save_active, "После загрузки панель подключена к новому состоянию")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

	tools._select_cell(focus_cell)
	await _capture(main, folder.path_join("developer-panel.png"), focus, zoom)
	_push_f8(false)
	_check(not tools._panel.visible and tools._timer.is_stopped(), "После работы панель закрывается без фоновых обновлений")
	if "benchmark" in args:
		await _benchmark(main, tools)
	_finish()


func _test_all_stocks() -> void:
	var data := ResourceData.new(2, 1)
	for kind in range(ResourceData.RESOURCE_COUNT):
		data.set_initial_amount(0, 0, kind, 100.0)
		data.set_initial_amount(1, 0, kind, 91.0)
		var correct: bool = true
		for fraction: float in Main.DeveloperTools.FRACTIONS:
			correct = correct and data.debug_set_stock_fraction(Vector2i.ZERO, kind, fraction)
			correct = correct and is_equal_approx(data.get_amount(0, 0, kind), 100.0 * fraction)
			correct = correct and data.get_capacity(0, 0, kind) == 100.0 and data.get_amount(1, 0, kind) == 91.0
		_check(correct, "Все шесть уровней запаса для " + ResourceData.RESOURCE_NAMES[kind])
		data.debug_set_stock_fraction(Vector2i.ZERO, kind, 0.0)
		var result: bool = data.debug_advance_stock(Vector2i.ZERO, kind, Main.DeveloperTools.GROWTH_TICKS)
		var expected: float = ResourceData.REGROWTH_RATES[kind] * 100.0 * 60.0
		_check(result == data.is_renewable(kind) and is_equal_approx(data.get_amount(0, 0, kind), minf(expected, 100.0)),
			"Естественная формула для " + ResourceData.RESOURCE_NAMES[kind])
	_check(not data.debug_set_stock_fraction(Vector2i.ZERO, WOOD, NAN)
		and not data.debug_set_stock_fraction(Vector2i.ZERO, WOOD, 1.01)
		and not data.debug_set_stock_fraction(Vector2i(-1, 0), WOOD, 0.0)
		and not data.debug_advance_stock(Vector2i.ZERO, WOOD, -1), "Некорректные запросы отклоняются")
	var index: int = data.get_resource_index(0, 0, WOOD)
	_check(data.regrowth_bucket(index)[index].tick == data.regrowth_tick, "Ускорение не ставит опорный тик в будущее")


func _push_f8(logical: bool) -> void:
	var event := InputEventKey.new()
	if logical:
		event.keycode = KEY_F8
	else:
		event.physical_keycode = KEY_F8
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _benchmark(main: Main, tools: Main.DeveloperTools) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for run in range(3):
		for step in range(3):
			var mode: int = (run + step) % 3
			if mode == 2:
				tools.show()
				tools._panel.show()
				tools.set_process_unhandled_input(true)
				tools._timer.start()
			else:
				tools._panel.hide()
				tools._timer.stop()
				tools.set_process_unhandled_input(mode == 1)
			var samples := PackedFloat64Array()
			var total: float = 0.0
			var previous: int = Time.get_ticks_usec()
			for i in range(100):
				main.camera_controller._apply_view(0.45, Vector2(-210, -420) + Vector2(sin(i * 0.04) * 65.0, 0.0))
				main.character_renderer.queue_redraw()
				await process_frame
				var now: int = Time.get_ticks_usec()
				if i >= 20:
					var frame_ms: float = (now - previous) / 1000.0
					samples.append(frame_ms)
					total += frame_ms
				previous = now
			samples.sort()
			print("DEBUG_BENCH ", JSON.stringify({"run": run + 1, "mode": ["inactive", "closed", "open"][mode],
				"fps": 1000.0 * samples.size() / total, "p50_ms": samples[40], "p95_ms": samples[75]}))


func _finish() -> void:
	print("Developer tools GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)
