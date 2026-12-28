extends SceneTree

const Preview = preload("res://presentation/characters/early_character_preview.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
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
