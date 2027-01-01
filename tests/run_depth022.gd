extends SceneTree

const Hut = CharacterRenderer.ConstructionView
const Sites = ActionQueueSystem.ConstructionSystem
const FIRE := Vector2i(1, 2)
const HUT := Vector2i(4, 2)
var stage := WorldRenderer.new()
var actors := CharacterRenderer.new()
var game := GatherSystemTest.Fixture.new()
var failures := 0
var panels: Array[ImageTexture] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
	else:
		print("OK ", label)


func _run() -> void:
	root.add_child(stage)
	stage.scale = Vector2.ONE * 4.0
	var hut := Hut.new()
	stage.add_child(hut)
	hut.setup(game.actions.construction)
	stage.add_child(actors)
	actors.z_index = 1
	actors.setup(game.registry)
	actors.action_queue = game.actions
	actors.set_construction_view(hut)
	actors.set_human_visual(CharacterRenderer.HumanVisual.new())
	actors.set_nature(CharacterRenderer.NatureSprites.new())
	actors.ground_selection = true
	actors.illustrated = true
	var site := Sites.Site.new()
	site.builder_id = game.other.id
	site.labor = Sites.LABOR_TICKS
	game.actions.construction.register_site(HUT, site)
	game.actions.construction.hearths[FIRE] = true
	var fires: Dictionary[Vector2i, int] = {FIRE: 2400}
	for i in 12:
		stage.update_fires(fires)
	game.hero.position = GatherSystem.cell_center(FIRE)
	game.other.position = GatherSystem.cell_center(HUT)
	actors.sample_simulation_positions()
	_check(stage._campfires[FIRE].sorted, "Огонь делит сортировку с персонажами")
	_check(actors._site_depth(HUT) > actors._actor_depth(game.other), "Фасад впереди персонажа в шалаше")
	_check(actors._site_depth(FIRE) <= actors._actor_depth(game.hero), "Огонь позади на общей клетке")
	actors.nature.wind_time = 1.0
	_check(actors.nature.wind_angle(Vector2.ZERO, 0) != 0 and actors.nature.wind_angle(Vector2.ZERO, 10) != 0, "Движение деревьев и кустов")
	_check(actors.nature.wind_angle(Vector2.ZERO, 15) == 0, "Ветки на земле неподвижны")
	# Сравниваем перекрытие, исключая изменение света между кадрами.
	stage._campfires[FIRE].pool.hide()
	var capture := DisplayServer.get_name() != "headless"
	var frames: Array[Image] = []
	if capture:
		frames.append(await _shot())
	game.hero.position.y -= 8
	game.other.position.y += 15
	actors.sample_simulation_positions()
	_check(actors._site_depth(FIRE) > actors._actor_depth(game.hero), "За огнём")
	_check(actors._site_depth(HUT) < actors._actor_depth(game.other), "Перед шалашом")
	if capture:
		frames.append(await _shot())
	fires.clear()
	stage.update_fires(fires)
	game.hero.position = Vector2(-200, -200)
	game.other.position = GatherSystem.cell_center(HUT)
	game.other.needs.set_value(CharacterNeeds.Need.ENERGY, 40.0)
	_check(game.actions.submit_hut_rest(game.other, HUT).is_empty(), "Вход в шалаш")
	game.step(2)
	actors.sample_simulation_positions()
	_check(actors._inside_huts.has(game.other.id) and actors._door.has(game.other.id), "Анимация входа")
	actors._update_illustrations(CharacterRenderer.DOOR_TIME + .01)
	_check(stage._campfires.is_empty() and game.actions.construction.hearths.has(FIRE), "Камни остаются")
	if capture:
		frames.append(await _shot())
		game.actions.cancel(game.other.id)
		game.other.position = Vector2(-300, -300)
		actors.sample_simulation_positions()
		actors._update_illustrations(CharacterRenderer.DOOR_TIME + .01)
		frames.append(await _shot())
		var transform := root.get_final_transform()
		var doorway := Rect2i(transform * Rect2(565, 320, 20, 20))
		_check(frames[2].get_region(doorway).get_data() != frames[3].get_region(doorway).get_data(), "Циновка видна только при занятости")
		var body := Rect2i(transform * Rect2(570, 272, 12, 12))
		# При фильтрации полупрозрачных соломинок допустима единица RGB8.
		_check(_max_difference(frames[0], frames[3], body) <= 1, "Пиксели фасада перекрывают персонажа")
		_check(_max_difference(frames[1], frames[3], body) > 20, "Персонаж виден перед фасадом")
		game.hero.position = GatherSystem.cell_center(FIRE + Vector2i.RIGHT)
		var pending := ActionQueueSystem.PendingQueue.new(game.hero, game.hero.position)
		pending.seated_by = FIRE
		game.actions._pending[game.hero.id] = pending
		for i in 12:
			stage.update_fires({FIRE: 2400})
		stage._campfires[FIRE].pool.hide()
		actors.sample_simulation_positions()
		actors.sample_simulation_positions()
		await _shot()
		actors.update_early_actors(game.movement, 1, .1)
		_check(actors._work[game.hero.id] == &"rest", "F6 использует позу отдыха у огня")
		frames.append(await _shot())
		if not OS.get_cmdline_user_args().is_empty():
			await _board(frames)
	print("Depth failures ", failures)
	quit(int(failures > 0))


func _max_difference(first: Image, second: Image, region: Rect2i) -> int:
	var a := first.get_region(region).get_data()
	var b := second.get_region(region).get_data()
	var peak := 0
	for i in a.size():
		peak = maxi(peak, absi(a[i] - b[i]))
	return peak


func _shot() -> Image:
	actors.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _board(frames: Array[Image]) -> void:
	stage.hide()
	var canvas := Node2D.new()
	root.add_child(canvas)
	for row in 2:
		for col in 4:
			var index: int = [[0, 1, 2, 4], [0, 1, 2, 3]][row][col]
			var center := (576 if row else (256 if col == 3 else 192))
			var crop := Rect2i(root.get_final_transform() * Rect2(center-124, 81, 248, 324))
			panels.append(ImageTexture.create_from_image(frames[index].get_region(crop)))
	canvas.draw.connect(_compose.bind(canvas))
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := OS.get_cmdline_user_args()[0].path_join("depth022.png")
	_check(image.save_png(path) == OK and Image.load_from_file(path).get_data() == image.get_data(), "Сохранён диагностический лист")


func _compose(canvas: Node2D) -> void:
	var size := root.get_visible_rect().size
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("#152721"))
	var labels := ["На клетке огня", "За костром", "Очаг погас", "Отдых у огня", "За стеной", "Перед шалашом", "Занято", "Свободно"]
	var width := size.x / 4
	var height := size.y / 2
	var image_size := Vector2(248,324) * minf((height - 50) / 324, (width - 10) / 248)
	for i in 8:
		var pos := Vector2(width * (i % 4), height * floorf(i / 4.0))
		canvas.draw_string(ThemeDB.fallback_font, pos+Vector2(0,29), labels[i], HORIZONTAL_ALIGNMENT_CENTER, width, 19, Color("#ffe4b2"))
		var origin := pos + Vector2((width - image_size.x) * .5, 40)
		canvas.draw_texture_rect(panels[i], Rect2(origin,image_size),false)
