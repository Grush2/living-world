extends "res://tests/run_world_proportions_gui.gd"

class WideShadowVisual extends "res://presentation/characters/human_visual.gd":
	# Force overlap with the whole ellipse to test render order by pixel.
	func draw_shadow(canvas: CanvasItem, foot: Vector2, alpha: float) -> void:
		canvas.draw_rect(Rect2(foot - Vector2(12, 8), Vector2(24, 16)), Color(0.06, 0.06, 0.06, alpha))


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	await _check_layers()

	root.size = Vector2i(1280, 800)
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.world_seed = SEED
	root.add_child(main)
	main.simulation.set_paused(true)
	var hero: CharacterData = main.character_registry.get_character(main.local_player.controlled_character_id)
	var npc: CharacterData = main.character_registry.get_living_characters().filter(func(person: CharacterData) -> bool:
		return person.id != hero.id)[0]
	var nature: Nature = main.character_renderer.nature
	for biome: int in [WorldData.Biome.GRASSLAND, WorldData.Biome.TEMPERATE_FOREST,
		WorldData.Biome.DESERT, WorldData.Biome.TUNDRA]:
		var cell: Vector2i = _ring_cell(main.world, main, biome)
		_check(main.world.get_biome(cell.x, cell.y) == biome, "Снимок на поверхности биома %d" % biome)
		hero.position = GatherSystem.cell_center(cell)
		npc.position = hero.position + Vector2(30, 0)
		main.character_renderer.set_selected_character(npc.id if biome == WorldData.Biome.TEMPERATE_FOREST else hero.id)
		await _capture(main, args[0].path_join("terrain-%d.png" % biome), hero.position, 2.0)
	main.character_renderer.set_selected_character(npc.id)
	var zoom_cell: Vector2i = _ring_cell(main.world, main, WorldData.Biome.GRASSLAND)
	var focus: Vector2 = GatherSystem.cell_center(zoom_cell)
	hero.position = focus - Vector2(30, 0)
	npc.position = focus + Vector2(30, 0)
	for zoom: float in [0.50, 0.16]:
		await _capture(main, args[0].path_join("zoom-%.2f.png" % zoom), focus, zoom)
		_check(main.character_renderer.find_character_at(hero.position) == hero
			and main.character_renderer.find_character_at(npc.position) == npc, "Персонажи выбираются при ×%.2f" % zoom)
	for foot: Vector2 in nature.styles:
		if Catalog.species_for(nature.styles[foot]) != 0:
			continue
		var rect: Rect2 = nature.catalog.rects[nature.styles[foot]]
		hero.position = foot + Vector2(rect.get_center().x, rect.get_center().y)
		npc.position = _open_foot(main, foot)
		await _capture(main, args[0].path_join("behind-tree.png"), hero.position, 2.0)
		break
	print("Character selection GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)


func _frame(viewport: SubViewport, renderer: CharacterRenderer) -> Image:
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _check_layers() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(440, 320)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var renderer := CharacterRenderer.new()
	renderer.scale = Vector2.ONE * 4.0
	renderer.ground_selection = true
	viewport.add_child(renderer)
	var registry := CharacterRegistry.new()
	renderer.setup(registry)
	var visual := Visual.new()
	renderer.set_human_visual(visual)
	var hero: CharacterData = registry.create_character()
	var npc: CharacterData = registry.create_character()
	hero.position = Vector2(32, 54)
	npc.position = Vector2(77, 54)
	var base: Image = await _frame(viewport, renderer)
	renderer.set_player_character(hero.id)
	var gold: Image = await _frame(viewport, renderer)
	renderer.set_selected_character(hero.id)
	var same: Image = await _frame(viewport, renderer)
	_check(same.get_data() == gold.get_data(), "Выбранный герой сохраняет один золотистый эллипс")
	renderer.set_selected_character(npc.id)
	var both: Image = await _frame(viewport, renderer)
	var edge := Vector2i(35, 0)
	var center := Vector2i(hero.position * 4.0)
	var hero_edge: Vector2i = center + edge
	var npc_edge: Vector2i = Vector2i(npc.position * 4.0) + edge
	_check(both.get_pixelv(hero_edge) == gold.get_pixelv(hero_edge)
		and both.get_pixelv(npc_edge) != gold.get_pixelv(npc_edge), "Герой и NPC выделяются одновременно")
	_check(gold.get_pixelv(center + edge) != base.get_pixelv(center + edge)
		and gold.get_pixelv(center - edge) != base.get_pixelv(center - edge)
		and gold.get_pixelv(center + Vector2i(0, 16)) != base.get_pixelv(center + Vector2i(0, 16))
		and gold.get_pixelv(center) == base.get_pixelv(center), "Эллипс центрирован у ступней, середина без заливки")
	var source: Image = visual.texture.get_image()
	var body: Rect2 = visual.sprite_rect(hero.position)
	var opaque_shoe_pixels: int = 0
	var unchanged: bool = true
	for y in range(-17, 1):
		for x in range(-32, 33):
			var pixel: Vector2i = center + Vector2i(x, y)
			var world_point: Vector2 = (Vector2(pixel) + Vector2.ONE * 0.5) / 4.0
			var uv: Vector2 = (world_point - body.position) / body.size
			var sample := Vector2i((uv * Vector2(source.get_size()) - Vector2.ONE * 0.5).floor())
			if not Rect2i(Vector2i.ONE, source.get_size() - Vector2i(2, 2)).has_point(sample):
				continue
			if minf(minf(source.get_pixelv(sample).a, source.get_pixelv(sample + Vector2i(1, 0)).a),
					minf(source.get_pixelv(sample + Vector2i(0, 1)).a, source.get_pixelv(sample + Vector2i(1, 1)).a)) >= 0.999:
				opaque_shoe_pixels += 1
				unchanged = unchanged and gold.get_pixelv(pixel) == base.get_pixelv(pixel)
	_check(opaque_shoe_pixels > 0 and unchanged, "Выделение не перекрашивает непрозрачные пиксели обуви")
	_check(both.get_pixelv(npc_edge).r > base.get_pixelv(npc_edge).r
		and visual.shadow_rect(hero.position).get_center() == hero.position, "Контактная тень под персонажем и яркий контур")

	var grove := Nature.new()
	grove.catalog = Catalog.new(true, true, true)
	grove.add_cell(Vector2i(1, 2), 0)
	renderer.set_nature(grove)
	var foot: Vector2 = grove.styles.keys()[0]
	var crown: Rect2 = grove.catalog.rects[grove.styles[foot]]
	hero.position = foot + crown.get_center()
	npc.position = Vector2(400, 400)
	renderer.set_player_character(-1)
	var hidden_base: Image = await _frame(viewport, renderer)
	renderer.set_player_character(hero.id)
	var hidden_gold: Image = await _frame(viewport, renderer)
	_check(hidden_base.get_data() == hidden_gold.get_data(), "Крона перекрывает контур вместе с персонажем")
	renderer.set_nature(null)
	hero.position = Vector2(32, 54)
	renderer.set_human_visual(WideShadowVisual.new())
	renderer.set_player_character(-1)
	var shadow_only: Image = await _frame(viewport, renderer)
	renderer.set_player_character(hero.id)
	var above_shadow: Image = await _frame(viewport, renderer)
	_check(shadow_only.get_pixelv(hero_edge).r < 0.1 and above_shadow.get_pixelv(hero_edge).r > 0.5,
		"Эллипс лежит поверх контактной тени в общей области")
	renderer.set_human_visual(visual)
	renderer.scale = Vector2.ONE * 0.2
	hero.position = Vector2(300, 240)
	var overview: Image = await _frame(viewport, renderer)
	var marker: Color = overview.get_pixelv(Vector2i(60, 48))
	_check(marker.r > marker.b and renderer.visible_sprite_count == 0
		and renderer.find_character_at(hero.position) == hero, "Золотая обзорная метка сохраняется без спрайта")
	viewport.queue_free()
