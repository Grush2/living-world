extends "res://tests/run_terrain_transitions_gui.gd"

const NatureSprites = CharacterRenderer.NatureSprites
const Catalog = NatureSprites.TreeCatalog
const FORESTS: Array[int] = [WorldData.Biome.TEMPERATE_FOREST, WorldData.Biome.TAIGA, WorldData.Biome.TROPICAL_FOREST]
const LABELS: Array[String] = ["temperate", "taiga", "tropical"]


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Укажите существующую папку для снимков.")
		quit(2)
		return
	_directory = args[0]
	var catalog := Catalog.new()
	var atlas: Image = catalog.atlas.get_image()
	_check(atlas.has_mipmaps(), "Атлас импортирован с mipmaps")
	var sheet := Image.create_empty(900, 900, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#28322b"))
	for species in range(Catalog.NAMES.size()):
		var texture: Texture2D = load("res://assets/nature/tree_%s_01.png" % Catalog.NAMES[species])
		var sprite: Image = texture.get_image()
		var base := Vector2i(Catalog.ANCHORS[species])
		var region := Rect2i(Catalog.REGIONS[species])
		var partial: int = 0
		var opaque: int = 0
		var roots: int = 0
		var same_alpha: bool = true
		for y in range(sprite.get_height()):
			for x in range(sprite.get_width()):
				var a: float = sprite.get_pixel(x, y).a
				partial += int(a > 0.0 and a < 1.0)
				opaque += int(a >= 0.99)
				same_alpha = same_alpha and a == atlas.get_pixelv(region.position + Vector2i(x, y)).a
				if absi(x - base.x) <= 8 and y >= base.y - 7 and y < base.y:
					roots += int(a >= 0.67)
		_check(sprite.has_mipmaps() and maxi(sprite.get_width(), sprite.get_height()) == 256
			and sprite.get_size() == region.size and partial > 25 and opaque > 400
			and sprite.get_pixel(0, 0).a == 0.0 and roots > 0,
			"Подготовлен спрайт " + Catalog.NAMES[species])
		_check(same_alpha
			and atlas.get_pixelv(region.position - Vector2i.ONE).a == 0.0,
			"Ячейка атласа и прозрачный отступ " + Catalog.NAMES[species])
		@warning_ignore("integer_division")
		var slot := Vector2i(species % 3, species / 3) * 300
		sheet.blend_rect(sprite, Rect2i(Vector2i.ZERO, sprite.get_size()),
			slot + (Vector2i(300, 300) - sprite.get_size()) / 2)
	_check(sheet.save_png(_directory.path_join("trees.png")) == OK, "Сохранён общий лист спрайтов")

	var fixture := SaveGameTest.new()
	var game: SavedSimulation = fixture._fixture()
	_seed_plot(game.world, game.resources)
	var codec := SimulationSnapshot.new()
	var data_before: Dictionary = codec.capture(game)
	var nature := NatureSprites.new()
	nature.catalog = catalog
	nature.setup(game.world, game.resources)
	var eligibility: bool = true
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var variants: Dictionary[int, bool] = {}
	for foot: Vector2 in nature.styles:
		var cell := Vector2i((foot / WorldRenderer.TILE_SIZE).floor())
		var style: int = nature.styles[foot]
		var species: int = Catalog.species_for(style)
		variants[style] = true
		counts[species] += 1
		var biome: int = game.world.get_biome(cell.x, cell.y)
		eligibility = eligibility and biome == FORESTS[species / 3] and not game.world.is_water(cell.x, cell.y)
		eligibility = eligibility and game.resources.get_amount(cell.x, cell.y, ResourceData.ResourceType.WOOD) > 0.0
	_check(eligibility and nature.total > 0, "Деревья соответствуют биому, суше и древесине")
	var oak_only := NatureSprites.new()
	oak_only.setup(game.world, game.resources)
	var temperate_count: int = counts[0] + counts[1] + counts[2]
	_check(temperate_count == oak_only.total and oak_only.visible_trees(Rect2(0, 0, 512, 512)).all(
		func(foot: Vector2) -> bool: return nature.styles.has(foot)
	), "Разнообразие сохраняет плотность и прежние точки лиственного леса")
	_check(variants.size() > 5 and nature.styles.values().any(func(style: int) -> bool: return style % 2 == 1)
		and nature.styles.values().any(func(style: int) -> bool: return style % 2 == 0),
		"Размещение включает разные масштабы и направления")
	_check(codec.capture(game) == data_before, "Отрисовка не меняет снимок состояния симуляции")
	var restored: SavedSimulation = fixture._roundtrip(game)
	var second := NatureSprites.new()
	second.catalog = catalog
	if restored != null:
		second.setup(restored.world, restored.resources)
	_check(nature.styles == second.styles, "После загрузки совпадают позиции, виды, размеры и отражения")
	second.setup(game.world, game.resources)
	_check(nature.styles == second.styles, "Независимый индекс повторяет весь внешний вид")

	var world := WorldData.new(60, 32, 981518787)
	var resources := ResourceData.new(60, 32)
	_seed_plot(world, resources)
	nature.setup(world, resources)
	_check_palette(nature, world)
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_renderer = WorldRenderer.new()
	_viewport.add_child(_renderer)
	_renderer.set_world(world)
	var characters := CharacterRenderer.new()
	_renderer.add_child(characters)
	var registry := CharacterRegistry.new()
	characters.setup(registry)
	characters.set_nature(nature)
	for index in range(3):
		var marker: CharacterData = registry.create_character()
		marker.position = Vector2((index * 20 + 10) * 32, 15 * 32)
		if index == 0:
			characters.set_player_character(marker.id)
	for index in range(3):
		await _save_view(LABELS[index], Vector2((index * 20 + 10) * 32, 15 * 32), 2.0)
	await _save_view("tropical-shore", Vector2(50, 7) * 32, 2.0)
	await _save_view("overview", Vector2(30, 16) * 32, 0.35)
	await _save_view("mid-zoom", Vector2(30, 15) * 32, 0.8)

	var focus := Vector2(30, 15) * 32
	var depth := NatureSprites.new()
	depth.catalog = catalog
	depth.add_cell(Vector2i(29, 15), 0)
	depth.add_cell(Vector2i(30, 15), 4)
	characters.set_nature(depth)
	var marker: CharacterData = registry.get_character(2)
	var checks: bool = true
	for foot: Vector2 in depth.styles:
		marker.position = foot + Vector2(0, -23)
		characters.queue_redraw()
		var behind: Image = await _render_frame(focus, 2.0)
		var back_sample: Color = behind.get_pixelv(Vector2i(_renderer.position + marker.position * 2.0))
		marker.position.y += 39.0
		characters.queue_redraw()
		var ahead: Image = await _render_frame(focus, 2.0)
		var front_sample: Color = ahead.get_pixelv(Vector2i(_renderer.position + marker.position * 2.0))
		checks = checks and back_sample != CharacterRenderer.MALE_COLOR and front_sample == CharacterRenderer.MALE_COLOR
	_check(checks, "Дуб и ель закрывают персонажа позади, перед ними персонаж виден")
	print("Tree variety GUI: ", _checks - _failures, "/", _checks, ", failures: ", _failures)
	quit(0 if _failures == 0 else 1)


func _seed_plot(world: WorldData, resources: ResourceData) -> void:
	for y in range(world.height):
		for x in range(world.width):
			@warning_ignore("integer_division")
			var biome: int = FORESTS[x * 3 / world.width]
			var terrain: int = WorldData.Terrain.PLAINS
			if y < 5:
				terrain = WorldData.Terrain.SHALLOW_WATER
				biome = WorldData.Biome.WATER
			elif y == world.height - 1:
				terrain = WorldData.Terrain.MOUNTAINS
			elif y == world.height - 2:
				biome = WorldData.Biome.GRASSLAND
			var index: int = y * world.width + x
			world.terrain[index] = terrain
			world.biome[index] = biome
			world.elevation[index] = 0.48
			resources.set_initial_amount(x, y, ResourceData.ResourceType.WOOD, 10.0)
	WaterMap.classify(world)


func _check_palette(nature: NatureSprites, world: WorldData) -> void:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	var shore_palms: int = 0
	for foot: Vector2 in nature.styles:
		var species: int = Catalog.species_for(nature.styles[foot])
		counts[species] += 1
		if species == 6 and nature._near_water(world, Vector2i((foot / 32.0).floor())):
			shore_palms += 1
	_check(counts.all(func(count: int) -> bool: return count > 0), "В трёх лесах представлены все девять деревьев")
	_check(counts[6] == roundi((counts[6] + counts[7] + counts[8]) * 0.15) and shore_palms > 0,
		"Пальмы занимают 15% тропических мест и предпочитают берег")
	print("Tree counts (oak to kapok): ", counts, ", shore palms: ", shore_palms)


func _save_view(label: String, focus: Vector2, zoom: float) -> void:
	var frame: Image = await _render_frame(focus, zoom)
	_check(frame.save_png(_directory.path_join(label + ".png")) == OK, "Сохранён снимок " + label)


func _render_frame(focus: Vector2, zoom: float) -> Image:
	_renderer.scale = Vector2.ONE * zoom
	_renderer.position = Vector2(CAPTURE_SIZE) * 0.5 - focus * zoom
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()
