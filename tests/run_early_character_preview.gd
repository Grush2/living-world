extends SceneTree

const Preview = preload("res://presentation/characters/early_character_preview.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "--map":
		await _run_map(args[1] if args.size() == 2 else "")
		return
	if args.is_empty() or args.size() > 2:
		quit(2)
		return
	var preview := Preview.new()
	root.add_child(preview)
	var result := preview.load_model(args[0])
	if result != OK:
		push_error(error_string(result))
		quit(1)
		return
	for frame in range(3):
		await RenderingServer.frame_post_draw
	var image := preview.get_texture().get_image()
	var silhouette := image.get_used_rect()
	print("Silhouette: ", silhouette)
	var valid := silhouette.size.y > 64 and silhouette.size.x > 16 and silhouette.end.y < image.get_height()
	var anchor: Vector2 = preview.ground_anchor
	var feet_band := Rect2(Vector2(silhouette.position.x, silhouette.end.y - 36), Vector2(silhouette.size.x, 40))
	valid = valid and feet_band.has_point(anchor)
	for height in [64.0, 128.0, 256.0]:
		var foot := Vector2(315.0, 144.0)
		var bounds := preview.map_bounds(foot, height)
		valid = valid and (bounds.position + anchor * height / 256.0).is_equal_approx(foot)
	print("Ground anchor: ", anchor, " | alignment: ", valid)
	if args.size() == 2:
		var loaded := preview.load_locomotion(args[1])
		if loaded != OK:
			push_error("Locomotion: " + error_string(loaded))
			quit(1)
			return
		preview.update_locomotion(true, false, Vector2.ZERO, 1.0)
		await RenderingServer.frame_post_draw
		var player := preview._player
		valid = valid and player.current_animation == &"idle"
		preview.update_locomotion(true, true, Vector2.RIGHT, 1.0)
		await RenderingServer.frame_post_draw
		valid = valid and player.current_animation == &"walk"
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			preview.update_locomotion(true, true, direction, 0.0)
			var facing := preview._camera.unproject_position(preview._model.basis.z) - anchor
			valid = valid and facing.normalized().dot(direction) > 0.999
		preview.update_locomotion(true, true, Vector2.DOWN, 1.0)
		player.advance(0.25)
		await RenderingServer.frame_post_draw
		var first := preview.get_texture().get_image().get_data()
		player.advance(0.25)
		await RenderingServer.frame_post_draw
		valid = valid and first != preview.get_texture().get_image().get_data()
		preview.update_locomotion(true, false, Vector2.ZERO, 1.0)
		valid = valid and player.current_animation == &"idle"
		print("Locomotion, phase and facing: ", valid)
	quit(0 if valid else 1)


func _run_map(review_dir: String) -> void:
	OS.unset_environment("LIVING_WORLD_PREVIEW_GLB")
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 42
	root.add_child(game)
	for frame in range(4):
		await RenderingServer.frame_post_draw
	var renderer: CharacterRenderer = game.character_renderer
	var hero: CharacterData = game.player_manager.get_controlled_character(game.local_player.id)
	var hero_preview: SubViewport = renderer._actor_previews.get(hero.id)
	var valid := renderer.show_early_preview and hero_preview != null
	var npc_preview: SubViewport
	for id in renderer._actor_previews:
		if id != hero.id:
			npc_preview = renderer._actor_previews[id]
			break
	if not valid or npc_preview == null:
		push_error("Нет независимых 3D-экземпляров героя и NPC")
		quit(1)
		return
	var hero_player: AnimationPlayer = hero_preview._player
	var npc_player: AnimationPlayer = npc_preview._player
	valid = hero_player != npc_player and hero_player.get_animation_library(&"") == npc_player.get_animation_library(&"")
	var actor_count := renderer._actor_previews.size()
	var appearances: Dictionary[String, bool] = {}
	var skin_colors: Dictionary[Color, bool] = {}
	for preview in renderer._actor_previews.values():
		appearances[preview.appearance_id] = true
		var skin := preview._model.find_child("Fixed", true, false) as MeshInstance3D
		if skin != null and skin.material_override is StandardMaterial3D:
			skin_colors[(skin.material_override as StandardMaterial3D).albedo_color] = true
	var decorated := appearances.size() == 5 and skin_colors.size() >= 3
	print("Appearance variants: ", appearances.keys(), " / skin palette: ", skin_colors.size())
	valid = valid and decorated
	var rendered := (
		hero_preview.get_texture().get_image().get_used_rect().has_area()
		and npc_preview.get_texture().get_image().get_used_rect().has_area()
	)
	valid = valid and rendered
	var scene_image: Image
	var close_image: Image
	if not review_dir.is_empty():
		scene_image = root.get_texture().get_image()
		game.camera_controller.toggle_follow()
		game.camera_controller._zoom_at(root.get_visible_rect().get_center(), 2.4)
		for frame in range(3):
			await RenderingServer.frame_post_draw
		close_image = root.get_texture().get_image()
	var speed := float(hero_preview.walk_playback_ratio(48.0, 56.0))
	for direction: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2(1, 1)]:
		hero_preview.update_locomotion(true, true, direction, 1.0, 0.016, speed)
		valid = valid and hero_player.current_animation == &"walk" and is_equal_approx(hero_player.speed_scale, speed)
	hero_preview.update_locomotion(true, true, Vector2.UP, 1.0, 0.016, speed * 0.4)
	var transition := hero_player.speed_scale
	valid = valid and transition > speed * 0.9 and transition < speed
	hero_preview.update_locomotion(true, true, Vector2.UP, 0.0, 0.016, speed * 0.4)
	valid = valid and hero_player.speed_scale == 0.0
	hero_preview.update_locomotion(true, true, Vector2.UP, 1.0, 0.016, speed)
	valid = valid and hero_player.speed_scale > transition and hero_player.speed_scale < speed
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F7
	key.pressed = true
	root.push_input(key)
	await RenderingServer.frame_post_draw
	valid = valid and not renderer.show_early_preview and renderer._actor_previews.is_empty()
	root.push_input(key)
	for frame in range(3):
		await RenderingServer.frame_post_draw
	valid = valid and renderer.show_early_preview and renderer._actor_previews.has(hero.id)
	if valid:
		valid = await _check_route_and_inspector(game, hero, key)
	if valid and not review_dir.is_empty():
		var image_path := review_dir.path_join("01_group_on_map.png")
		valid = scene_image.save_png(image_path) == OK
		valid = valid and Image.load_from_file(image_path).get_data() == scene_image.get_data()
		var close_path := review_dir.path_join("03_close_view.png")
		valid = valid and close_image.save_png(close_path) == OK
		valid = valid and Image.load_from_file(close_path).get_data() == close_image.get_data()
		if valid:
			var protocol := FileAccess.open(review_dir.path_join("02_checks.json"), FileAccess.WRITE)
			if protocol == null:
				quit(1)
				return
			protocol.store_string(JSON.stringify({
				"appearance_variants": appearances.keys(),
				"skin_colors": skin_colors.size(),
				"visible_3d_actors": actor_count,
				"rendered_hero_and_npc": rendered,
				"shared_clips_independent_players": true,
				"same_cadence_right_up_diagonal": true,
				"f7_both_ways": true,
				"f7_preserves_active_route_and_inspector": true,
				"manual_visual_review": "pending"
			}, "	"))
			protocol.close()
	print("3D default, independent actors, shared library, cadence and F7: ", valid)
	quit(0 if valid else 1)


func _check_route_and_inspector(game: Node, hero: CharacterData, toggle: InputEventKey) -> bool:
	var movement: PathMovementSystem = game.movement_system
	var actor := hero.position
	var started := false
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		if movement.set_target(hero.id, actor + direction * MovementSystem.TILE_SIZE * 3):
			started = true
			break
	if not started:
		push_error("Для проверки F7 нужен активный маршрут")
		return false
	var simulation: SimulationRunner = game.simulation
	simulation.set_paused(true)
	game.character_inspector.select_character(hero)
	var route := movement.get_remaining_path(hero.id)
	var scale_before: Vector2 = game.world_renderer.scale
	var tick := simulation.get_current_tick()
	for index in range(2):
		root.push_input(toggle)
		await RenderingServer.frame_post_draw
		if movement.get_remaining_path(hero.id) != route or hero.position != actor:
			return false
		if simulation.get_current_tick() != tick or game.world_renderer.scale != scale_before:
			return false
		if game.character_inspector.get_selected_character_id() != hero.id:
			return false
	print("F7 preserves active route, tick, zoom and inspector: true")
	return true
