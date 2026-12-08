extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() > 5 or args[0] not in ["128", "256"] or args[1] not in ["0", "256", "512", "1024", "full", "smooth", "water", "legacy", "legacy_water"] or (args[1] in ["legacy", "legacy_water"] and args.size() != 3):
		printerr("Укажите сторону карты и режим: 0, 256, 512, 1024, full, smooth, water, legacy или legacy_water. Для legacy и legacy_water укажите файл шейдера.")
		quit(2)
		return
	var side: int = args[0].to_int()
	var character_case: PackedStringArray = args[4].split(":") if args.size() == 5 else PackedStringArray()
	var character_suite: bool = character_case.size() >= 3 and character_case[0] == "characters"
	var ground_selection: bool = character_case.size() >= 4 and character_case[3] == "selection"
	var revised: bool = ground_selection or (character_case.size() >= 4 and character_case[3] == "revised") or (
		args.size() == 5 and args[4] in ["lod-revised", "profile-revised"])
	var population: int = character_case[1].to_int() if character_suite else 8
	var dense: bool = character_suite and character_case[1].begins_with("dense")
	if dense:
		population = 1000 if character_case[1] == "dense" else character_case[1].trim_prefix("dense").to_int()
	var sprites: bool = character_suite and character_case[2] == "sprites"
	var previous_sprite: bool = character_case.size() == 5 and character_case[4] == "previous"
	root.size = Vector2i(1152, 648)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var renderer := WorldRenderer.new()
	renderer.grass_enabled = args[1] != "0"
	renderer.full_terrain_enabled = args[1] in ["full", "smooth", "water", "legacy", "legacy_water"]
	renderer.transitions_enabled = args[1] in ["smooth", "water", "legacy", "legacy_water"]
	renderer.water_animation_enabled = args[1] in ["water", "legacy_water"]
	if renderer.grass_enabled:
		var resolution: int = 512 if renderer.full_terrain_enabled else args[1].to_int()
		renderer.grass_texture = load("res://assets/terrain/grass_01_%s.png" % resolution)
		if not _validate_texture(renderer.grass_texture, resolution):
			quit(1)
			return
		if renderer.full_terrain_enabled:
			for name: String in WorldRenderer.SURFACE_TEXTURES.values():
				print("Checking ", name)
				if not _validate_texture(load("res://assets/terrain/%s_512.png" % name), resolution):
					quit(1)
					return
	root.add_child(renderer)
	var world: WorldData = WorldGenerator.new().generate(side, side, 981518787)
	renderer.set_world(world)
	if args[1] in ["legacy", "legacy_water"]:
		var code: String = FileAccess.get_file_as_string(args[2])
		if code.is_empty():
			quit(2)
			return
		var current: ShaderMaterial = renderer.material
		var legacy := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = code
		legacy.shader = shader
		for uniform: Dictionary in shader.get_shader_uniform_list():
			var key: StringName = uniform["name"]
			legacy.set_shader_parameter(key, current.get_shader_parameter(key))
		renderer.material = legacy
	var resources: ResourceData = ResourceGenerator.new().generate(world)
	var registry := CharacterRegistry.new()
	var group: Array[CharacterData] = CharacterGenerator.new(world.world_seed ^ 86420).generate_starting_group(registry, world, resources, 8)
	if group.size() != 8:
		quit(1)
		return
	var players := PlayerManager.new(registry)
	players.assign_character(players.create_player("Проверка графики").id, group[0].id)
	var movement := PathMovementSystem.new(world, registry)
	var spawn_focus: Vector2i = group[0].get_cell(WorldRenderer.TILE_SIZE)
	if character_suite:
		_expand_population(world, registry, movement, population, dense, spawn_focus)
	var commands := CommandProcessor.new(players, movement, resources)
	var needs := NeedsSystem.new(registry, movement, world.world_seed)
	var behavior := NpcBehaviorSystem.new(world, resources, registry, players, movement, commands.action_queue, world.world_seed)
	var runner := SimulationRunner.new(commands, needs, behavior)
	var characters: CharacterRenderer
	var tree_count: int = 0
	var with_ground: bool = args.size() >= 4 and args[3] == "ground"
	var with_plants: bool = with_ground or (args.size() >= 4 and args[3] == "plants")
	var diverse: bool = with_plants or (args.size() >= 4 and args[3] == "diverse")
	if args[1] == "water" and args.size() >= 3:
		tree_count = args[2].to_int()
		if args[2] not in ["0", "100", "1000", "5000", "10000", "25000", "natural"]:
			printerr("Количество природных объектов для режима water: 0, 100, 1000, 5000, 10000, 25000 или natural.")
			quit(2)
			return
		characters = CharacterRenderer.new()
		renderer.add_child(characters)
		characters.setup(registry)
		characters.set_player_character(group[0].id)
		if sprites:
			var visual := CharacterRenderer.HumanVisual.new()
			if previous_sprite:
				visual.texture = load("res://assets/characters/human_male_01.png")
			characters.set_human_visual(visual)
		characters.compact_rings = revised
		characters.ground_selection = ground_selection
		if tree_count > 0 or args[2] == "natural":
			var nature := CharacterRenderer.NatureSprites.new()
			nature.profile_enabled = args.size() == 5 and args[4] in ["profile", "profile-lod", "profile-revised"]
			nature.lod_enabled = character_suite or (args.size() == 5 and args[4] in ["lod", "lod-revised", "profile-lod", "profile-revised"])
			if diverse:
				nature.catalog = CharacterRenderer.NatureSprites.TreeCatalog.new(with_plants, with_ground, revised)
			# Нечётный шаг даёт уникальные ячейки на обеих квадратных картах.
			for index in range(tree_count):
				var cell_index: int = (index * 10007 + 533) % (side * side)
				@warning_ignore("integer_division")
				var cell := Vector2i(cell_index % side, cell_index / side)
				var species: int = index % (15 if with_plants else 9)
				if with_ground and species >= 9 and index % 2 == 0:
					species = 15 + index % 5
				if tree_count > side * side:
					species = index % 9 if index < side * side else 9 + index % 6
				nature.add_cell(cell, species)
			if args[2] == "natural":
				nature.setup(world, resources)
				tree_count = nature.total
			characters.set_nature(nature)
	var grass_cell: Vector2i = _find_grass(world)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var zooms: Array[float] = [648.0 / (side * WorldRenderer.TILE_SIZE), 0.6, 2.0]
	if renderer.full_terrain_enabled:
		zooms.remove_at(1)
	var water_suite: bool = renderer.transitions_enabled
	if water_suite:
		zooms.append(2.0)
	if args.size() == 5 and args[4] == "overview":
		zooms.resize(1)
	var lod_suite: bool = character_suite or (args.size() == 5 and args[4] in ["lod", "lod-revised", "lod-off", "profile", "profile-lod", "profile-revised"])
	if lod_suite:
		zooms.assign([648.0 / (side * WorldRenderer.TILE_SIZE), 0.40, 2.0])
	if character_suite:
		zooms[1] = 0.55
	for scenario in range(zooms.size()):
		var zoom: float = zooms[scenario]
		var anchor: Vector2 = Vector2.ONE * (side * WorldRenderer.TILE_SIZE * 0.5)
		if scenario > 0:
			anchor = GatherSystem.cell_center(grass_cell)
		if water_suite and scenario == 2:
			anchor = GatherSystem.cell_center(_find_water_focus(world))
		if lod_suite and scenario > 0:
			anchor = Vector2.ONE * (side * WorldRenderer.TILE_SIZE * 0.5)
			if character_suite:
				anchor = GatherSystem.cell_center(spawn_focus)
		var frames := PackedFloat64Array()
		var render_cpu := PackedFloat64Array()
		var render_gpu := PackedFloat64Array()
		var ticks := PackedFloat64Array()
		var elapsed: int = 0
		var calls: int = 0
		var visible_min: int = tree_count
		var visible_max: int = 0
		var characters_max: int = 0
		var sprites_max: int = 0
		var processed_max: int = 0
		var shadows_max: int = 0
		var profile_sum: Dictionary[String, float] = {}
		var previous: int = Time.get_ticks_usec()
		var warmup: int = 12 if character_suite else (20 if lod_suite else 50)
		var samples: int = 50 if character_suite else (75 if lod_suite else 210)
		for frame in range(warmup + samples):
			renderer.scale = Vector2.ONE * zoom
			var pan: float = sin(frame * 0.045) * 55.0 if lod_suite else float(frame % 40)
			renderer.position = root.get_visible_rect().get_center() - (anchor + Vector2(pan, 0)) * zoom
			var tick_start: int = Time.get_ticks_usec()
			runner.update(SimulationCore.TICK_INTERVAL)
			var tick_ms: float = (Time.get_ticks_usec() - tick_start) / 1000.0
			if characters != null:
				characters.queue_redraw()
			await process_frame
			var now: int = Time.get_ticks_usec()
			if frame >= warmup:
				frames.append((now - previous) / 1000.0)
				elapsed += now - previous
				ticks.append(tick_ms)
				render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
				render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				calls = maxi(calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				if characters != null:
					characters_max = maxi(characters_max, characters.visible_character_count)
					sprites_max = maxi(sprites_max, characters.visible_sprite_count)
					visible_min = mini(visible_min, characters.visible_tree_count)
					visible_max = maxi(visible_max, characters.visible_tree_count)
					if characters.nature != null:
						processed_max = maxi(processed_max, characters.nature.processed_count)
						shadows_max = maxi(shadows_max, characters.nature.shadow_count)
						if characters.nature.profile_enabled:
							for key: String in characters.nature.profile:
								profile_sum[key] = profile_sum.get(key, 0.0) + characters.nature.profile[key] / samples
			previous = now
		frames.sort()
		render_cpu.sort()
		render_gpu.sort()
		ticks.sort()
		var p50: int = floori(samples * 0.5)
		var p95: int = ceili(samples * 0.95) - 1
		print(JSON.stringify({"map": side, "texture": args[1], "zoom": zoom, "scenario": scenario,
			"fps": 1000000.0 * frames.size() / elapsed, "tick_p95_ms": ticks[p95],
			"frame_p50_ms": frames[p50], "frame_p95_ms": frames[p95], "vsync_mode": DisplayServer.window_get_vsync_mode(),
			"render_cpu_p50_ms": render_cpu[p50], "render_gpu_p50_ms": render_gpu[p50], "profile": profile_sum,
			"draw_calls_max": calls, "texture_bytes": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
			"static_bytes": OS.get_static_memory_usage(), "trees_total": tree_count, "diverse": diverse,
			"plants": with_plants, "processed_max": processed_max, "shadows_max": shadows_max,
			"population": registry.get_count(), "dense": dense, "sprites": sprites, "previous_sprite": previous_sprite,
			"revised_proportions": revised,
			"characters_visible_max": characters_max, "sprites_visible_max": sprites_max,
			"trees_visible_min": visible_min, "trees_visible_max": visible_max}))
	quit(0)


func _expand_population(world: WorldData, registry: CharacterRegistry, movement: PathMovementSystem,
	population: int, dense: bool, focus: Vector2i) -> void:
	var generator := CharacterGenerator.new(world.world_seed ^ 7353)
	var cells: Array[Vector2i] = []
	var start: Vector2i = (focus - Vector2i(7, 4)).max(Vector2i.ZERO) if dense else Vector2i.ZERO
	var end := Vector2i(world.width, world.height)
	if dense:
		end = end.min(focus + Vector2i(8, 5))
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			var cell := Vector2i(x, y)
			if movement.is_position_walkable(GatherSystem.cell_center(cell)):
				cells.append(cell)
	if cells.is_empty():
		return
	for index in range(registry.get_count(), population):
		var cell: Vector2i = cells[index % cells.size()] if dense else cells[hash(index) % cells.size()]
		var character: CharacterData = generator.generate_character(registry, cell)
		if dense:
			character.position += Vector2(index % 7 - 3, (index % 13) - 6)


func _validate_texture(texture: Texture2D, expected: int) -> bool:
	var pixels: Image = texture.get_image()
	if pixels.get_size() != Vector2i(expected, expected) or not pixels.has_mipmaps():
		push_error("Некорректный размер или отсутствуют mipmaps")
		return false
	for vertical: bool in [false, true]:
		var wrap: float = _edge_difference(pixels, expected - 1, 0, vertical)
		var interior: float = 0.0
		for step in range(1, 9):
			var edge: int = step * expected / 10
			interior += _edge_difference(pixels, edge - 1, edge, vertical) / 8.0
		print("Edge check ", expected, " vertical=", vertical, " wrap=", wrap, " interior=", interior)
		if wrap > interior * 2.0 + 0.005:
			push_error("Скачок границы превышает обычный контраст текстуры")
			return false
	return true


func _edge_difference(pixels: Image, left: int, right: int, vertical: bool) -> float:
	var total: float = 0.0
	for i in range(pixels.get_width()):
		var a: Color = pixels.get_pixel(i, left) if vertical else pixels.get_pixel(left, i)
		var b: Color = pixels.get_pixel(i, right) if vertical else pixels.get_pixel(right, i)
		total += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
	return total / pixels.get_width()


func _find_grass(world: WorldData) -> Vector2i:
	for y in range(world.height):
		for x in range(world.width):
			if world.get_biome(x, y) == WorldData.Biome.GRASSLAND and world.get_terrain(x, y) == WorldData.Terrain.PLAINS:
				return Vector2i(x, y)
	return Vector2i(world.width, world.height) / 2


func _find_water_focus(world: WorldData) -> Vector2i:
	var best := Vector2i(world.width, world.height) / 2
	var most_water: int = -1
	for y in range(10, world.height - 10, 4):
		for x in range(10, world.width - 10, 4):
			var water: int = 0
			for dy in range(-5, 6):
				for dx in range(-9, 10):
					water += int(world.is_water(x + dx, y + dy))
			if water > most_water:
				best = Vector2i(x, y)
				most_water = water
			if water == 209:
				return best
	return best
