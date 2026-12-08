extends "res://tests/run_terrain_transitions_gui.gd"

const NatureSprites = CharacterRenderer.NatureSprites


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Укажите папку с вариантами oak-256.png, oak-512.png и oak-1024.png.")
		quit(2)
		return
	_directory = args[0]
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_renderer = WorldRenderer.new()
	_renderer.water_animation_enabled = false
	_viewport.add_child(_renderer)
	var world: WorldData = WorldGenerator.new().generate(128, 128, 981518787)
	var resources: ResourceData = ResourceGenerator.new().generate(world)
	var nature := NatureSprites.new()
	nature.setup(world, resources)
	var all := Rect2(0, 0, 4096, 4096)
	var feet: Array[Vector2] = nature.visible_trees(all)
	_check(not feet.is_empty(), "На сгенерированной карте найдены дубы")
	if feet.is_empty():
		quit(1)
		return
	var same := NatureSprites.new()
	same.setup(world, resources)
	_check(feet == same.visible_trees(all), "Размещение воспроизводимо")
	var valid: bool = true
	for foot: Vector2 in feet:
		var cell := Vector2i((foot / WorldRenderer.TILE_SIZE).floor())
		var terrain: int = world.get_terrain(cell.x, cell.y)
		valid = valid and world.get_biome(cell.x, cell.y) == WorldData.Biome.TEMPERATE_FOREST
		valid = valid and terrain in [WorldData.Terrain.PLAINS, WorldData.Terrain.HILLS]
		valid = valid and resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WOOD) > 0.0
	_check(valid, "Дубы стоят на подходящей суше с древесиной")
	var focus: Vector2 = feet[feet.size() / 2]
	var most_visible: int = -1
	for foot: Vector2 in feet:
		var nearby: int = nature.visible_trees(Rect2(foot - Vector2(220, 150), Vector2(440, 300))).size()
		if nearby > most_visible:
			focus = foot
			most_visible = nearby
	var site := Vector2i((focus / WorldRenderer.TILE_SIZE).floor())
	var wood: float = resources.get_amount(site.x, site.y, ResourceData.ResourceType.WOOD)
	resources.extract(site.x, site.y, ResourceData.ResourceType.WOOD, wood)
	_check(focus not in nature.visible_trees(all), "При нулевом запасе соответствующий дуб скрыт")
	resources.regenerate(site.x, site.y, ResourceData.ResourceType.WOOD, wood)
	_check(focus in nature.visible_trees(all), "После восстановления древесины точка дуба прежняя")
	var view := Rect2(focus - Vector2(175, 125), Vector2(350, 250))
	_check(nature.visible_trees(view).size() < feet.size(), "Чанки вне кадра отсечены")
	_check_save_roundtrip()
	var image: Image = nature.texture.get_image()
	_check(image.has_mipmaps() and image.get_width() == 256, "Импорт рабочего спрайта включает mipmaps")
	var interior_alpha: int = 0
	var partial: int = 0
	var spill: int = 0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			partial += int(pixel.a > 0.0 and pixel.a < 1.0)
			interior_alpha += int(x > 40 and x < 215 and y > 45 and y < 200 and pixel.a == 0.0)
			spill += int(pixel.a > 0.05 and minf(pixel.r, pixel.b) - pixel.g > 0.11)
	_check(image.get_pixel(0, 0).a == 0.0 and interior_alpha > 0, "Фон и промежутки в кроне прозрачны")
	_check(partial > 0 and spill == 0, "Края сохраняют полупрозрачность без пурпурного ореола")

	var characters := CharacterRenderer.new()
	_renderer.add_child(characters)
	var registry := CharacterRegistry.new()
	characters.setup(registry)
	characters.set_nature(nature)
	var hero: CharacterData = registry.create_character()
	var npc: CharacterData = registry.create_character()
	characters.set_player_character(hero.id)
	hero.position = focus + Vector2(-30, 8)
	npc.position = focus + Vector2(0, -12)
	_renderer.set_world(world)
	_renderer.scale = Vector2.ONE * 2.0
	_renderer.position = Vector2(CAPTURE_SIZE) * 0.5 - focus * 2.0
	var behind: Image = await _render_frame()
	var offset: Vector2 = _renderer.position
	var shift := Vector2i(12, 8)
	_renderer.position = offset + Vector2(shift)
	var panned: Image = await _render_frame()
	var region := Rect2i(192, 130, 316, 240)
	var moved_region := Rect2i(region.position + shift, region.size)
	var before_pan: PackedByteArray = behind.get_region(region).get_data()
	var after_pan: PackedByteArray = panned.get_region(moved_region).get_data()
	var average_delta: float = 0.0
	for index in range(before_pan.size()):
		average_delta += absi(before_pan[index] - after_pan[index])
	average_delta /= before_pan.size()
	print("Pan mean channel difference (0–255): ", average_delta)
	_check(average_delta < 0.25,
		"При панорамировании рисунок сохраняет мировую привязку")
	_renderer.position = offset
	var behind_sample: Color = behind.get_pixel(CAPTURE_SIZE.x / 2, CAPTURE_SIZE.y / 2 - 24)
	npc.position.y += 24
	characters.queue_redraw()
	var ahead: Image = await _render_frame()
	var ahead_sample: Color = ahead.get_pixel(CAPTURE_SIZE.x / 2, CAPTURE_SIZE.y / 2 + 24)
	_check(behind_sample != CharacterRenderer.MALE_COLOR and ahead_sample == CharacterRenderer.MALE_COLOR,
		"Ствол закрывает NPC сзади, перед стволом виден маркер")
	npc.position.y -= 24

	for index in range(NatureSprites.WIDTH_CELLS.size()):
		nature.width_cells = NatureSprites.WIDTH_CELLS[index]
		characters.queue_redraw()
		var frame: Image = await _render_frame()
		_check(frame.save_png(_directory.path_join("size-%s.png" % ["A", "B", "C"][index])) == OK,
			"Сохранён кадр размера " + ["A", "B", "C"][index])
	nature.width_cells = NatureSprites.WIDTH_CELLS[1]
	var previews: Array[Image] = []
	for resolution: int in [256, 512, 1024]:
		var variant: Image = Image.load_from_file(_directory.path_join("oak-%d.png" % resolution))
		if variant == null or variant.is_empty():
			quit(2)
			return
		previews.append(variant.duplicate())
		variant.fix_alpha_edges()
		variant.generate_mipmaps()
		nature.texture = ImageTexture.create_from_image(variant)
		characters.queue_redraw()
		var frame: Image = await _render_frame()
		_check(frame.save_png(_directory.path_join("game-%d.png" % resolution)) == OK,
			"Сохранён игровой кадр для разрешения %d" % resolution)
	_check(_preview_backgrounds(previews) == OK, "Сохранён лист проверки фонов")
	print("Oak GUI: ", _checks - _failures, "/", _checks, ", failures: ", _failures, ", trees: ", feet.size())
	quit(0 if _failures == 0 else 1)


func _render_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _check_save_roundtrip() -> void:
	var fixture := SaveGameTest.new()
	var game: SavedSimulation = fixture._fixture()
	game.world.biome.fill(WorldData.Biome.TEMPERATE_FOREST)
	for y in range(game.world.height):
		for x in range(game.world.width):
			game.resources.set_initial_amount(x, y, ResourceData.ResourceType.WOOD, 10.0)
	var before := NatureSprites.new()
	before.setup(game.world, game.resources)
	var saved: SavedSimulation = fixture._roundtrip(game)
	var after := NatureSprites.new()
	if saved != null:
		after.setup(saved.world, saved.resources)
	var whole := Rect2(0, 0, 512, 512)
	_check(before.total > 0 and before.visible_trees(whole) == after.visible_trees(whole),
		"После сериализации и восстановления дубы стоят в тех же координатах")


func _preview_backgrounds(previews: Array[Image]) -> Error:
	var sheet := Image.create_empty(900, 900, false, Image.FORMAT_RGBA8)
	var grass: Image = (load("res://assets/terrain/grass_01_512.png") as Texture2D).get_image()
	grass.clear_mipmaps()
	grass.convert(Image.FORMAT_RGBA8)
	grass.resize(300, 300, Image.INTERPOLATE_LANCZOS)
	for column in range(3):
		var oak: Image = previews[column]
		oak.resize(260, 259, Image.INTERPOLATE_LANCZOS)
		for row in range(3):
			var origin := Vector2i(column, row) * 300
			if row == 2:
				sheet.blit_rect(grass, Rect2i(Vector2i.ZERO, grass.get_size()), origin)
			else:
				sheet.fill_rect(Rect2i(origin, Vector2i(300, 300)), Color("#efe6d4") if row == 0 else Color("#202834"))
			sheet.blend_rect(oak, Rect2i(Vector2i.ZERO, oak.get_size()), origin + Vector2i(20, 20))
	return sheet.save_png(_directory.path_join("backgrounds.png"))
