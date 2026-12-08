extends "res://tests/run_human_visual_gui.gd"

const EXPECTED: Array[float] = [1.60, 1.50, 1.60, 1.70, 1.70, 1.70, 1.40, 1.60, 1.60,
	0.85, 0.85, 0.85, 0.70, 0.70, 0.65, 0.75, 0.75, 0.80, 0.80, 1.0]


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var folder: String = args[0]
	root.size = Vector2i(1280, 800)
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.world_seed = SEED
	root.add_child(main)
	main.simulation.set_paused(true)
	main.world_renderer.water_animation_enabled = false
	var revised: Nature = main.character_renderer.nature
	var legacy: Nature = _index(main, false, 100)
	var eighty: Nature = _index(main, true, 80)
	var seventy: Nature = _index(main, true, 70)
	var world: WorldData = main.world
	var counts: Array[int] = [_tree_count(legacy), _tree_count(revised), _tree_count(eighty), _tree_count(seventy)]
	print("Tree preview counts: ", counts)
	_check(legacy.styles == revised.styles and legacy.total == revised.total and counts[0] == counts[1],
		"Масштабирование сохраняет позиции, виды, вариативность и плотность")
	_check(counts[3] < counts[2] and counts[2] < counts[1], "Пробные прореживания отличаются от штатной плотности")
	for species in range(EXPECTED.size()):
		var ok: bool = true
		for style in range(species * Catalog.STEPS * 2, (species + 1) * Catalog.STEPS * 2):
			var factor: float = EXPECTED[species]
			var a: Rect2 = legacy.catalog.rects[style]
			var b: Rect2 = revised.catalog.rects[style]
			ok = ok and b.position.is_equal_approx(a.position * factor) and b.size.is_equal_approx(a.size * factor)
			ok = ok and revised.catalog.cull_rects[style].grow(0.001).encloses(b)
			if species >= Catalog.Ground.BRANCHES:
				var prior: Array = legacy.catalog.ground_shadows[style]
				var current: Array = revised.catalog.ground_shadows[style]
				for index in range(prior.size()):
					var old: Rect2 = prior[index]
					var changed: Rect2 = current[index]
					ok = ok and changed.size.is_equal_approx(old.size * factor) 						and changed.position.is_equal_approx(old.position * factor) and revised.catalog.cull_rects[style].grow(0.001).encloses(changed)
			else:
				var old: Rect2 = legacy.catalog.shadow_rects[style]
				var changed: Rect2 = revised.catalog.shadow_rects[style]
				ok = ok and changed.size.is_equal_approx(old.size * factor) 					and changed.position.is_equal_approx(old.position * factor) and revised.catalog.cull_rects[style].grow(0.001).encloses(changed)
		_check(ok, "Однократный множитель и тень всех размеров и отражений для вида %d" % species)
	var probe: Vector2 = revised.styles.keys().filter(func(point: Vector2) -> bool:
		return Catalog.species_for(revised.styles[point]) == 0)[0]
	var style_id: int = revised.styles[probe]
	var old_box: Rect2 = legacy.catalog.rects[style_id]
	var new_box: Rect2 = revised.catalog.rects[style_id]
	var edge := Rect2(probe + Vector2(0, (old_box.position.y + new_box.position.y) * 0.5), Vector2(2, 2))
	_check(probe not in legacy.visible_trees(edge) and probe in revised.visible_trees(edge),
		"Увеличенная крона остаётся видимой у границы экрана")
	_check(revised.catalog.extent.grow(0.001).encloses(new_box), "Общие границы охватывают крупную крону")
	for species: int in [2, 5, 8]:
		var foot: Vector2 = revised.styles.keys().filter(func(point: Vector2) -> bool:
			return Catalog.species_for(revised.styles[point]) == species)[0]
		var style: int = revised.styles[foot]
		var before: Rect2 = legacy.catalog.rects[style]
		var after: Rect2 = revised.catalog.rects[style]
		var fringe := Rect2(foot + Vector2(after.get_center().x, lerpf(before.position.y, after.position.y, 0.5)),
			Vector2(1, 1))
		_check(foot not in legacy.visible_trees(fringe) and foot in revised.visible_trees(fringe),
			"Увеличенная крона вида %d попадает в кадр до появления ствола" % species)

	var terrain: PackedByteArray = world.terrain.duplicate()
	var stocks: PackedFloat32Array = main.resources.amounts.duplicate()
	var tick: int = main.simulation.get_current_tick()
	var state := SavedSimulation.new()
	state.world = main.world
	state.resources = main.resources
	state.registry = main.character_registry
	state.character_generator = main.character_generator
	state.players = main.player_manager
	state.local_player = main.local_player
	state.movement = main.movement_system
	state.commands = main.command_processor
	state.needs = main.needs_system
	state.behavior = main.npc_behavior_system
	state.runner = main.simulation
	var codec := SimulationSnapshot.new()
	var snapshot: Dictionary = codec.capture(state)
	var hero: CharacterData = main.character_registry.get_character(main.local_player.controlled_character_id)
	var npc: CharacterData = main.character_registry.get_living_characters().filter(func(person: CharacterData) -> bool:
		return person.id != hero.id)[0]
	var old_hero: Vector2 = hero.position
	var old_npc: Vector2 = npc.position
	var focus: Vector2 = _forest_focus(revised)
	hero.position = _open_foot(main, focus)
	npc.position = hero.position + Vector2(26, 11)
	main.character_renderer.set_selected_character(npc.id)
	await _switch_view(main, folder.path_join("forest-before.png"), focus, legacy, false)
	await _switch_view(main, folder.path_join("forest-after.png"), focus, revised, true)
	await _switch_view(main, folder.path_join("forest-80.png"), focus, eighty, true)
	await _switch_view(main, folder.path_join("forest-70.png"), focus, seventy, true)
	var view: Rect2 = main.world_renderer.get_global_transform_with_canvas().affine_inverse() * root.get_visible_rect()
	print("Clipped quad coverage before/after: ", _coverage(legacy, view), " / ", _coverage(revised, view))

	for species: int in [0, 3, 7, 2, 5, 8]:
		var positions: Array[Vector2] = []
		for foot: Vector2 in revised.styles:
			if Catalog.species_for(revised.styles[foot]) == species:
				positions.append(foot)
		if positions.is_empty():
			continue
		var place: Vector2 = positions[positions.size() / 2]
		main.character_renderer.set_nature(revised)
		if species in [2, 5, 8]:
			var fewest: int = 9999
			for candidate: Vector2 in positions:
				if _open_foot(main, candidate) == candidate + Vector2(34, 24):
					continue
				var nearby: int = revised.visible_trees(Rect2(candidate - Vector2(85, 100), Vector2(170, 140))).size()
				if nearby < fewest:
					fewest = nearby
					place = candidate
		hero.position = _open_foot(main, place)
		npc.position = hero.position + Vector2(22, 7)
		await _switch_view(main, folder.path_join("species-%d.png" % species), place, revised, true)

	for biome: int in [WorldData.Biome.DESERT, WorldData.Biome.TEMPERATE_FOREST]:
		var cell: Vector2i = _ring_cell(world, main, biome)
		var place: Vector2 = GatherSystem.cell_center(cell)
		hero.position = place - Vector2(14, 0)
		npc.position = place + Vector2(14, 0)
		await _switch_view(main, folder.path_join("rings-%d.png" % biome), place, revised, true)
		_check(main.character_renderer.find_character_at(hero.position) == hero
			and main.character_renderer.find_character_at(npc.position) == npc, "Выбор сохранён при одновременных кольцах")
	var visual: Visual = main.character_renderer.human_visual
	_check(visual.size_index == 1 and is_equal_approx(visual.height(), 40.0)
		and visual.shadow_rect(hero.position).get_center().is_equal_approx(hero.position),
		"Вариант B и центр контактной тени сохраняются")
	hero.position = old_hero
	npc.position = old_npc
	_check(terrain == world.terrain and stocks == main.resources.amounts and tick == main.simulation.get_current_tick()
		and hero.position == old_hero and npc.position == old_npc, "Просмотр и масштабирование не меняют данные мира и часы")
	_check(not snapshot.is_empty() and snapshot == codec.capture(state), "Графический просмотр не меняет снимок симуляции")
	print("World proportions GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)


func _index(main: Main, newer: bool, density: int) -> Nature:
	var nature := Nature.new()
	nature.catalog = Catalog.new(true, true, newer)
	nature.lod_enabled = true
	nature.preview_tree_percent = density
	nature.setup(main.world, main.resources)
	return nature


func _tree_count(nature: Nature) -> int:
	var count: int = 0
	for style: int in nature.styles.values():
		count += int(Catalog.species_for(style) < Catalog.Plant.TEMPERATE_SHRUB)
	return count


func _switch_view(main: Main, path: String, focus: Vector2, nature: Nature, compact: bool) -> void:
	main.character_renderer.set_nature(nature)
	main.character_renderer.ground_selection = compact
	await _capture(main, path, focus, 2.0)


func _forest_focus(nature: Nature) -> Vector2:
	var best := Vector2(2000, 2000)
	var max_trees: int = 0
	for foot: Vector2 in nature.styles:
		if Catalog.species_for(nature.styles[foot]) >= Catalog.Plant.TEMPERATE_SHRUB:
			continue
		var tree_count: int = 0
		for other: Vector2 in nature.visible_trees(Rect2(foot - Vector2(140, 95), Vector2(280, 190))):
			tree_count += int(Catalog.species_for(nature.styles[other]) < Catalog.Plant.TEMPERATE_SHRUB)
		if tree_count > max_trees:
			best = foot
			max_trees = tree_count
	return best


func _coverage(nature: Nature, view: Rect2) -> float:
	var area: float = 0.0
	for foot: Vector2 in nature.visible_trees(view):
		var rect: Rect2 = nature.catalog.rects[nature.styles[foot]]
		rect.position += foot
		area += rect.intersection(view).get_area()
	return area / view.get_area()


func _ring_cell(world: WorldData, main: Main, biome: int) -> Vector2i:
	var nature: Nature = main.character_renderer.nature
	for y in range(10, world.height - 10):
		for x in range(10, world.width - 10):
			var cell := Vector2i(x, y)
			if world.get_biome(x, y) != biome or world.get_terrain(x, y) != WorldData.Terrain.PLAINS:
				continue
			var foot: Vector2 = GatherSystem.cell_center(cell)
			if main.movement_system.is_position_walkable(foot) and nature.visible_trees(Rect2(foot - Vector2(30, 48), Vector2(60, 55))).is_empty():
				return cell
	return Vector2i(world.width / 2, world.height / 2)
