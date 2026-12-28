extends SceneTree

const WARMUP_FRAMES: int = 120
const SAMPLE_FRAMES: int = 360
const MAP_SEED: int = 42


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("Передайте путь к JSON и запустите Godot с графикой")
		quit(2)
		return
	OS.unset_environment("LIVING_WORLD_PREVIEW_GLB")
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1152, 648)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = MAP_SEED
	root.add_child(game)
	game.simulation.set_paused(true)
	var renderer: CharacterRenderer = game.character_renderer
	if renderer == null or renderer.early_appearances.size() != 5:
		push_error("Нужны все локальные варианты внешности ART-PIPE-006.0")
		quit(1)
		return
	var runs: Array[Dictionary] = []
	for use_3d: bool in [false, true, true, false, false, true]:
		renderer.show_early_preview = use_3d
		renderer.queue_redraw()
		for frame in range(WARMUP_FRAMES):
			await RenderingServer.frame_post_draw
		var active_3d := renderer._actor_previews.size()
		if renderer.visible_character_count != 8 or active_3d != (8 if use_3d else 0):
			push_error("Ожидалось восемь видимых персонажей в обоих режимах")
			quit(1)
			return
		var times := PackedFloat64Array()
		var viewports: Array[RID] = [root.get_viewport_rid()]
		for viewport: SubViewport in renderer._actor_previews.values():
			viewports.append(viewport.get_viewport_rid())
		for viewport in viewports:
			RenderingServer.viewport_set_measure_render_time(viewport, true)
		var map_cpu := 0.0
		var actors_cpu := 0.0
		var map_gpu := 0.0
		var actors_gpu := 0.0
		var previous := Time.get_ticks_usec()
		for frame in range(SAMPLE_FRAMES):
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			times.append((now - previous) / 1000.0)
			previous = now
			map_cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewports[0])
			map_gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewports[0])
			for index in range(1, viewports.size()):
				actors_cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewports[index])
				actors_gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewports[index])
		var run := _summarize(times, use_3d, active_3d)
		run["map_cpu_ms"] = map_cpu / SAMPLE_FRAMES
		run["map_gpu_ms"] = map_gpu / SAMPLE_FRAMES
		run["actor_viewports_cpu_ms"] = actors_cpu / SAMPLE_FRAMES
		run["actor_viewports_gpu_ms"] = actors_gpu / SAMPLE_FRAMES
		runs.append(run)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		push_error("Не удалось записать протокол замера")
		quit(1)
		return
	file.store_string(JSON.stringify({
		"godot": Engine.get_version_info()["string"],
		"gpu": RenderingServer.get_video_adapter_name(),
		"window_px": [root.size.x, root.size.y],
		"map_seed": MAP_SEED,
		"visible_characters": 8,
		"simulation_paused": true,
		"vsync": DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED,
		"engine_max_fps": Engine.max_fps,
		"warmup_frames_per_run": WARMUP_FRAMES,
		"runs": runs
	}, "\t"))
	file.close()
	quit(0)


func _summarize(times: PackedFloat64Array, use_3d: bool, active_3d: int) -> Dictionary:
	var total := 0.0
	for milliseconds in times:
		total += milliseconds
	times.sort()
	return {
		"mode": "3D" if use_3d else "2D",
		"active_3d": active_3d,
		"frames": times.size(),
		"mean_ms": total / times.size(),
		"p95_ms": times[ceili(times.size() * 0.95) - 1],
		"max_ms": times[-1],
		"fps": times.size() * 1000.0 / total
	}
