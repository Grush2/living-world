extends SceneTree

# Godot --script res://tests/run_skill_review.gd -- <каталог для PNG>
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var game := GatherSystemTest.Fixture.new()
	game.hero.first_name = "Мирон"
	var inspector := CharacterInspector.new()
	root.add_child(inspector)
	var renderer := CharacterRenderer.new()
	inspector.add_child(renderer)
	inspector.setup(renderer, game.players, game.player.id)
	inspector.action_queue = game.actions
	inspector.show_player_character()
	var sheet := Image.create_empty(1080, 492, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#202329"))
	var expected := ["Навык сбора: 0", "Последний сбор: +1 (древесина)", "Последний сбор: +0,25 (съедобные растения)"]
	for index in range(3):
		if index == 1:
			game.gather(GatherSystemTest.HOME)
		elif index == 2:
			game.resources.set_initial_amount(1, 1, GatherSystemTest.FOOD, 0.25)
			game.gather(GatherSystemTest.HOME, GatherSystemTest.FOOD)
		game.step(GatherSystemTest.TICKS + 1)
		inspector._process(CharacterInspector.REFRESH_INTERVAL)
		for frame in range(4):
			await RenderingServer.frame_post_draw
		var content := inspector._label.get_parsed_text()
		if not content.contains(expected[index]) or (index == 2 and not content.contains("Навык сбора: 1,25")):
			push_error(content)
			quit(1)
			return
		var source := Rect2i(Vector2i(inspector._panel.position), Vector2i(348, 480))
		sheet.blit_rect(root.get_texture().get_image(), source, Vector2i(6 + 360 * index, 6))
	var path := args[0].path_join("01_gathering.png")
	var error := sheet.save_png(path)
	quit(0 if error == OK and Image.load_from_file(path).get_data() == sheet.get_data() else 1)
