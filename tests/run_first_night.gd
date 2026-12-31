extends SceneTree

var game: Node
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _capture(name: String, center: Vector2, zoom: float) -> void:
	game.camera_controller._apply_view(zoom, root.get_visible_rect().size * 0.5 - center * zoom)
	game.time_controls._refresh()
	game.hero_interface._refresh()
	game.character_renderer.set_visual_fraction(1.0)
	game.character_renderer.update_early_actors(game.movement_system, 0.0, 0.0)
	for i in 5:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var path := OS.get_cmdline_user_args()[0].path_join(name + ".png")
	_check(shot.save_png(path) == OK and Image.load_from_file(path).get_data() == shot.get_data(), path)

func _run() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty():
		quit(2)
		return
	game = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	game.set_process(false)
	game.npc_behavior_system.trace_actions = false
	game.player_hud.guide.set_enabled(false)
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	_key(KEY_F3)
	_key(KEY_F6)
	var renderer: CharacterRenderer = game.character_renderer
	_check(renderer.illustrated and not renderer.show_early_preview, "F6")
	_check(renderer.SHEETS.size() == 14, "sheets")
	for sheet: Texture2D in renderer.SHEETS:
		var pixels := sheet.get_image()
		var cols := floori(pixels.get_width()/160.0)
		var rows := floori(pixels.get_height()/192.0)
		for i in cols * rows:
			var bounds := pixels.get_region(Rect2i(i % cols * 160, floori(float(i) / cols) * 192, 160, 192)).get_used_rect()
			_check(bounds.size.y > 60 and bounds.size.x > 20, "empty frame")
	await _capture("01_morning", hero.position, 3.0)
	_key(KEY_F6)
	_check(not renderer.illustrated, "exit")
	_key(KEY_F6)
	var ai: NpcBehaviorSystem = game.npc_behavior_system
	var queue: ActionQueueSystem = game.command_processor.action_queue
	var center := hero.position
	var work := {}
	game.simulation.set_paused(false)
	for tick in range(1, 14401):
		game.simulation.update(SimulationCore.TICK_INTERVAL)
		for actor in game.character_registry.get_living_characters():
			work[queue.current_work(actor.id)] = true
		if tick == 3000:
			var count := 0
			for site in queue.construction.sites.values():
				if site.is_complete():
					count += 1
			print("HUTS ", count)
			_check(count >= 1, "no hut")
			if count > 0:
				center = GatherSystem.cell_center(queue.construction.sites.keys()[0])
			await _capture("02_day", center, 2.0)
		if tick == 7500:
			await _capture("03_evening", center, 2.0)
		if tick == 10200:
			var sleepers := 0
			for id in [ai.settler.actor_id] + ai.additional_settlers.keys():
				sleepers += int(queue.is_inside_hut(id))
			print("SLEEPERS ", sleepers)
			_check(sleepers > 0, "no sleepers")
			await _capture("04_midnight", center, 2.0)
			var path := "user://night-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
			game.save_slot = SaveSlot.new(path)
			game._save_game()
			var previous: SimulationRunner = game.simulation
			game._load_game()
			_check(previous != game.simulation and game.simulation.get_current_tick() == tick, "midnight restore")
			_check(game.character_renderer.illustrated, "2D mode lost")
			game.npc_behavior_system.trace_actions = false
			ai = game.npc_behavior_system
			queue = game.command_processor.action_queue
			for id in [ai.settler.actor_id] + ai.additional_settlers.keys():
				_check(queue.is_inside_hut(id), "sleep lost on load")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			game.simulation.set_paused(false)
	_check(game.simulation.get_current_tick() == 14400, "day duration")
	await _capture("05_next_day", center, 2.0)
	for id in [ai.settler.actor_id] + ai.additional_settlers.keys():
		_check(not queue.is_inside_hut(id), "failed to wake")
	for action in [&"gather", &"craft", &"eat", &"drink", &"rest"]:
		_check(work.has(action), str(action))
	print("NIGHT_WORK ", work, " FAILURES ", failures)
	game.queue_free()
	await process_frame
	quit(int(failures > 0))
