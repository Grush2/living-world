extends SceneTree

const Preview = preload("res://presentation/characters/early_character_preview.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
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
	quit(0 if valid else 1)
