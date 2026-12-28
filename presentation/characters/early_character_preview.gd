extends SubViewport

# Скорость движения, для которой создан walk в clips004.py.
const WALK_SOURCE_METERS_PER_SECOND := 0.45 / 0.54

var ground_anchor: Vector2
var _model: Node3D
var _camera: Camera3D
var _player: AnimationPlayer

func load_model(path: String) -> Error:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_file(path, state)
	if result != OK:
		return result
	var model := document.generate_scene(state) as Node3D
	if model == null:
		return ERR_INVALID_DATA
	_model = model
	size = Vector2i(256, 256)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = UPDATE_ONCE
	add_child(model)
	var camera := Camera3D.new()
	_camera = camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.45
	add_child(camera)
	camera.position = Vector3(3.0, 3.2, 3.0)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.current = true
	ground_anchor = camera.unproject_position(Vector3.ZERO)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 35, 0)
	light.light_energy = 1.6
	add_child(light)
	return OK


func load_locomotion(path: String) -> Error:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_file(path, state)
	if result != OK:
		return result
	var donor := document.generate_scene(state)
	if donor == null:
		return ERR_INVALID_DATA
	var sources := donor.find_children("*", "AnimationPlayer", true, false)
	if sources.is_empty():
		donor.free()
		return ERR_INVALID_DATA
	var source := sources[0] as AnimationPlayer
	var library := AnimationLibrary.new()
	for clip: StringName in [&"idle", &"walk"]:
		if not source.has_animation(clip):
			donor.free()
			return ERR_INVALID_DATA
		var animation := source.get_animation(clip).duplicate() as Animation
		for track in range(animation.get_track_count()):
			var path_to_bone := animation.track_get_path(track)
			var rig := _model.get_node_or_null(NodePath(path_to_bone.get_concatenated_names())) as Skeleton3D
			if rig == null or path_to_bone.get_subname_count() != 1 or rig.find_bone(path_to_bone.get_subname(0)) < 0:
				donor.free()
				return ERR_INVALID_DATA
		animation.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(clip, animation)
	donor.free()
	_player = AnimationPlayer.new()
	_model.add_child(_player)
	_player.add_animation_library(&"", library)
	_player.play(&"idle")
	return OK


func update_locomotion(shown: bool, moving: bool, direction: Vector2, speed: float) -> void:
	if not is_instance_valid(_player):
		return
	render_target_update_mode = UPDATE_ALWAYS if shown else UPDATE_DISABLED
	_player.speed_scale = speed if shown else 0.0
	var clip: StringName = &"walk" if moving else &"idle"
	if _player.current_animation != clip:
		_player.play(clip, 0.15)
	if moving and not direction.is_zero_approx():
		var ground_direction := _ground_projection().affine_inverse() * direction
		_model.rotation.y = atan2(ground_direction.x, ground_direction.y)


func map_bounds(foot: Vector2, height: float) -> Rect2:
	var scale_factor := height / float(size.y)
	return Rect2(foot - ground_anchor * scale_factor, Vector2(size) * scale_factor)


func _ground_projection() -> Transform2D:
	var horizontal := _camera.unproject_position(Vector3.RIGHT) - ground_anchor
	var depth := _camera.unproject_position(Vector3.BACK) - ground_anchor
	return Transform2D(horizontal, depth, Vector2.ZERO)


func walk_playback_ratio(direction: Vector2, map_speed: float, height: float) -> float:
	var projection := _ground_projection()
	var ground_direction := (projection.affine_inverse() * direction).normalized()
	var projected_meter := projection * ground_direction
	var map_stride_speed := projected_meter.length() * height / float(size.y) * WALK_SOURCE_METERS_PER_SECOND
	return map_speed / map_stride_speed if map_stride_speed > 0.0 else 1.0
