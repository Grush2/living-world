extends "res://tests/run_plant_world_gui.gd"

const Visual = CharacterRenderer.HumanVisual
const RESOLUTIONS: Array[int] = [64, 128, 256, 512]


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
	var renderer: CharacterRenderer = main.character_renderer
	var visual: Visual = renderer.human_visual
	_check(visual != null and visual.texture.get_image().has_mipmaps(), "Спрайт с mipmaps подключён в Main")
	var side: Image = visual.texture.get_image()
	var content: Rect2i = side.get_used_rect()
	_check(visual.texture == Visual.TEXTURE and side.get_size() == Vector2i(32, 128),
		"В Main загружается боковой спрайт 32 × 128")
	_check(content.position == Vector2i(3, 3) and content.size == Vector2i(26, 122),
		"Спрайт сохраняет пропорции силуэта и прозрачные поля")
	var spill: int = 0
	for y in range(content.position.y, content.end.y):
		for x in range(content.position.x, content.end.x):
			var pixel: Color = side.get_pixel(x, y)
			spill += int(pixel.a > 0.1 and minf(pixel.r, pixel.b) - pixel.g > 0.08)
	_check(spill == 0, "В видимой части спрайта отсутствует пурпурный фон")
	_check(visual.foot_anchor_pixels() == Vector2(16.0, 124.5)
		and side.get_pixel(16, 124).a > 0.5 and side.get_pixel(16, 126).a == 0.0,
		"Точка опоры совпадает с нижней линией подошв")
	main.world_renderer.water_animation_enabled = false
	var focus: Vector2 = _find_rock_view(renderer.nature)
	var hero: CharacterData = main.character_registry.get_character(main.local_player.controlled_character_id)
	hero.position = _open_foot(main, focus)
	renderer.set_selected_character(hero.id)
	var point_before: Vector2 = hero.position
	var initial_tick: int = main.simulation.get_current_tick()
	var stocks: PackedFloat32Array = main.resources.amounts.duplicate()
	var artifacts := Image.create_empty(800, 200, false, Image.FORMAT_RGBA8)
	var working: Texture2D = visual.texture
	visual.size_index = 2
	for index in range(RESOLUTIONS.size()):
		var resolution: int = RESOLUTIONS[index]
		var image: Image = Image.load_from_file(folder.path_join("human-%d.png" % resolution))
		if image == null or image.is_empty():
			quit(2)
			return
		_check(_valid_alpha(image, resolution), "Фон, края и просвет между ногами, %d px" % resolution)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		visual.texture = ImageTexture.create_from_image(image)
		var frame: Image = await _capture(main, "", hero.position - Vector2(0, 16), 2.0)
		var scale: Vector2 = Vector2(frame.get_size()) / root.get_visible_rect().size
		var point := Vector2i((main.world_renderer.position + hero.position * 2.0) * scale)
		var crop := Rect2i(point - Vector2i(100, 145), Vector2i(200, 200))
		artifacts.blit_rect(frame, crop, Vector2i(index * 200, 0))
	_check(artifacts.save_png(folder.path_join("character-resolution.png")) == OK, "Сравнение разрешений в игровом рендерере")
	visual.texture = working

	var panel: Main.DeveloperTools = main.developer_tools
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F8
	event.pressed = true
	root.push_input(event, true)
	_check(panel._panel.visible and panel._character_sizes.item_count == 3, "F8 показывает три режима размера")
	var tabs: TabContainer = panel._character_sizes.get_parent().get_parent()
	tabs.current_tab = 1
	for index in range(Visual.HEIGHTS.size()):
		panel._character_sizes.select(index)
		panel._character_sizes.item_selected.emit(index)
		_check(visual.size_index == index and is_equal_approx(visual.height(), 32.0 * Visual.HEIGHTS[index]),
			"Панель выставляет высоту варианта %d" % index)
		if index == 1:
			await _capture(main, folder.path_join("character-panel.png"), focus, 2.0)
		panel._toggle()
		await _capture(main, folder.path_join("size-%s.png" % ["A", "B", "C"][index]), focus, 2.0)
		panel._toggle()
	panel._toggle()
	panel._character_sizes.item_selected.emit(1)

	var draw_rect: Rect2 = visual.sprite_rect(hero.position)
	var anchor: Vector2 = draw_rect.position + draw_rect.size * visual.foot_anchor_pixels() / working.get_size()
	_check(anchor.is_equal_approx(hero.position) and visual.shadow_rect(hero.position).get_center().is_equal_approx(hero.position),
		"Ступни и контактная тень используют мировую позицию")
	await _capture(main, folder.path_join("character-medium.png"), focus, 0.55)
	_check(visual.opacity(0.55) > 0.0 and visual.opacity(0.55) < 1.0, "LOD использует плавный переход")
	await _capture(main, folder.path_join("character-overview.png"), focus, 0.15)
	_check(renderer.visible_sprite_count == 0 and renderer.find_character_at(hero.position) == hero,
		"Обзор оставляет выбираемые маркеры")
	await _capture(main, "", focus, 2.0)
	_check(renderer.visible_sprite_count > 0 and renderer.find_character_at(hero.position - Vector2(0, visual.height() * 0.7)) == hero,
		"Вблизи можно выбрать персонажа по корпусу")
	_check(hero.position == point_before and main.simulation.get_current_tick() == initial_tick
		and main.resources.amounts == stocks and not main._debug_save_active,
		"Смена масштаба не меняет тики, запасы, позицию и обычный слот")

	var path: String = folder.path_join("human-test-%d.json" % Time.get_ticks_usec())
	main.save_slot = SaveSlot.new(path)
	main._save_game()
	main._load_game()
	var loaded: CharacterData = main.character_registry.get_character(main.local_player.controlled_character_id)
	_check(main.save_slot.error.is_empty() and loaded.position == point_before
		and main.character_renderer.human_visual.size_index == 1, "Загрузка сохраняет положение и временный визуальный выбор")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	await _test_depth(visual)
	print("Human sprite GUI: ", _passed, "/", _passed + _failed, ", failures: ", _failed)
	quit(0 if _failed == 0 else 1)


func _valid_alpha(image: Image, resolution: int) -> bool:
	var opaque: int = 0
	var soft: int = 0
	var spill: int = 0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			opaque += int(pixel.a > 0.95)
			soft += int(pixel.a > 0.05 and pixel.a < 0.9)
			spill += int(pixel.a > 0.15 and minf(pixel.r, pixel.b) - pixel.g > 0.10)
	return image.get_height() == resolution and image.get_pixel(0, 0).a == 0.0 and opaque > 200 		and soft > 30 and spill == 0 and image.get_pixel(image.get_width() / 2, resolution * 0.9).a == 0.0


func _find_rock_view(nature: Nature) -> Vector2:
	var focus: Vector2 = Vector2(1600, 1600)
	var score: int = -1
	for foot: Vector2 in nature.styles:
		if Catalog.species_for(nature.styles[foot]) != Catalog.Ground.BOULDER:
			continue
		var visible: Array[Vector2] = nature.visible_trees(Rect2(foot - Vector2(144, 105), Vector2(288, 210)))
		var distinct: Dictionary[int, bool] = {}
		for position: Vector2 in visible:
			distinct[Catalog.species_for(nature.styles[position])] = true
		var value: int = distinct.size() * 10 + mini(visible.size(), 25)
		if value > score:
			focus = foot
			score = value
	return focus


func _open_foot(main: Main, focus: Vector2) -> Vector2:
	var nature: Nature = main.character_renderer.nature
	var props: Array[Vector2] = nature.visible_trees(Rect2(focus - Vector2(125, 92), Vector2(250, 184)))
	for offset: Vector2 in [Vector2(45, 28), Vector2(-45, 28), Vector2(45, 52), Vector2(-45, 52),
		Vector2(76, 20), Vector2(-76, 20), Vector2(64, -16), Vector2(-64, -16)]:
		var point: Vector2 = focus + offset
		if not main.movement_system.is_position_walkable(point):
			continue
		var body := Rect2(point - Vector2(12, 49), Vector2(24, 52))
		var covered: bool = false
		for foot: Vector2 in props:
			if foot.y <= point.y:
				continue
			var bounds: Rect2 = nature.catalog.rects[nature.styles[foot]]
			bounds.position += foot
			if bounds.intersects(body):
				covered = true
				break
		if not covered:
			return point
	return focus + Vector2(34, 24)


func _test_depth(visual: Visual) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(360, 300)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var renderer := CharacterRenderer.new()
	renderer.scale = Vector2.ONE * 2.0
	viewport.add_child(renderer)
	var registry := CharacterRegistry.new()
	renderer.setup(registry)
	renderer.set_human_visual(visual)
	var nature := Nature.new()
	nature.catalog = Catalog.new(true, true)
	nature.add_cell(Vector2i(2, 3), Catalog.Ground.BOULDER)
	renderer.set_nature(nature)
	var foot: Vector2 = nature.styles.keys()[0]
	var rock := Vector2i((foot - Vector2(0, 26)) * 2.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var base: Color = viewport.get_texture().get_image().get_pixelv(rock)
	var person: CharacterData = registry.create_character()
	person.position = foot - Vector2(0, 4)
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var behind: Color = viewport.get_texture().get_image().get_pixelv(rock)
	person.position = foot + Vector2(0, 3)
	renderer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var ahead: Color = viewport.get_texture().get_image().get_pixelv(rock)
	_check(behind == base and ahead != base, "Спрайт скрывается за валуном и перекрывает его спереди")
