extends SubViewport

# Скорость движения, для которой создан walk в clips004.py.
const WALK_SOURCE_METERS_PER_SECOND := 0.45 / 0.54

const Flint := preload("res://presentation/characters/flint_grip.gd")
var grip: Flint
var mount: BoneAttachment3D

func set_flint(equipped: bool) -> void:
	if mount == null:
		if not equipped:
			return
		var rigs := _model.find_children("*", "Skeleton3D", true, false)
		if rigs.is_empty():
			return
		var rig := rigs[0] as Skeleton3D
		if rig.find_bone("hand_r") < 0:
			return
		mount = BoneAttachment3D.new()
		rig.add_child(mount)
		mount.bone_name = "hand_r"
		mount.add_child(Flint.stone())
		grip = Flint.new()
		grip.prepare(rig)
		rig.add_child(grip)
	mount.visible = equipped
	grip.active = equipped


var ground_anchor: Vector2
var appearance_id: String
var _model: Node3D
var _camera: Camera3D
var _player: AnimationPlayer
var _walk_rate: float = 0.0
const RATE_RESPONSE: float = 5.0

func load_model(path: String) -> Error:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_file(path, state)
	if result != OK:
		return result
	var model := document.generate_scene(state) as Node3D
	if model == null:
		return ERR_INVALID_DATA
	set_model(model)
	return OK


func set_model(model: Node3D) -> void:
	_model = model
	size = Vector2i(256, 256)
	msaa_3d = Viewport.MSAA_4X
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
	camera.basis = Basis.looking_at(Vector3(0, 0.9, 0) - camera.position)
	camera.current = true
	if is_inside_tree():
		refresh_ground_anchor()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 35, 0)
	light.light_energy = 0.95
	add_child(light)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.45
	add_child(environment)


func refresh_ground_anchor() -> void:
	ground_anchor = _camera.unproject_position(Vector3.ZERO)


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
		animation.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(clip, animation)
	donor.free()
	return set_locomotion(library)


func set_locomotion(library: AnimationLibrary) -> Error:
	for clip in library.get_animation_list():
		var animation := library.get_animation(clip)
		for track in range(animation.get_track_count()):
			var path_to_bone := animation.track_get_path(track)
			var rig := _model.get_node_or_null(NodePath(path_to_bone.get_concatenated_names())) as Skeleton3D
			if rig == null or path_to_bone.get_subname_count() != 1 or rig.find_bone(path_to_bone.get_subname(0)) < 0:
				return ERR_INVALID_DATA
	_use_locomotion(library)
	return OK


func use_short_hair(donor: Node3D) -> bool:
	var original := _model.find_child("Hair", true, false) as MeshInstance3D
	var replacement := donor.find_child("Hair", true, false) as MeshInstance3D
	if original == null or replacement == null or original.skin == null or replacement.skin == null:
		return false
	if original.skin.get_bind_count() != replacement.skin.get_bind_count() or not original.transform.is_equal_approx(replacement.transform):
		return false
	for index in range(original.skin.get_bind_count()):
		if original.skin.get_bind_name(index) != replacement.skin.get_bind_name(index):
			return false
		if original.skin.get_bind_bone(index) != replacement.skin.get_bind_bone(index):
			return false
		if not original.skin.get_bind_pose(index).is_equal_approx(replacement.skin.get_bind_pose(index)):
			return false
	original.mesh = replacement.mesh
	return true


func create_instance() -> SubViewport:
	var instance: SubViewport = get_script().new()
	instance.appearance_id = appearance_id
	# Копируется состояние скелета. Сетки, материалы и клипы разделяются.
	var model := _model.duplicate() as Node3D
	if is_instance_valid(_player):
		var copied_player := model.get_node_or_null(NodePath(String(_player.name)))
		if copied_player != null:
			model.remove_child(copied_player)
			copied_player.free()
	instance.set_model(model)
	if is_instance_valid(_player):
		instance._use_locomotion(_player.get_animation_library(&""))
	return instance


func _use_locomotion(library: AnimationLibrary) -> void:
	_player = AnimationPlayer.new()
	_player.name = "PreviewLocomotion"
	_model.add_child(_player)
	_player.add_animation_library(&"", library)
	_player.play(&"idle")


func reset_locomotion(character_id: int) -> void:
	_walk_rate = 0.0
	_model.rotation.y = 0.0
	if is_instance_valid(_player):
		_player.play(&"idle", 0.0)
		_player.seek(fmod(float(character_id) * 0.137, _player.get_animation(&"idle").length), true)


func update_locomotion(shown: bool, moving: bool, direction: Vector2, speed: float, delta: float = 0.0, walk_rate: float = 1.0) -> void:
	if not is_instance_valid(_player):
		if shown and render_target_update_mode == UPDATE_DISABLED:
			render_target_update_mode = UPDATE_ONCE
		return
	render_target_update_mode = UPDATE_ALWAYS if shown else UPDATE_DISABLED
	if not moving:
		_walk_rate = 0.0
	elif _walk_rate == 0.0:
		_walk_rate = walk_rate
	elif shown and speed > 0.0:
		# Сглаживаем смену рельефа, сохраняя мгновенную реакцию на паузу и ×1/×2/×5.
		_walk_rate = lerpf(_walk_rate, walk_rate, 1.0 - exp(-RATE_RESPONSE * delta * speed))
	_player.speed_scale = speed * (_walk_rate if moving else 1.0) if shown else 0.0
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


func walk_playback_ratio(map_speed: float, height: float) -> float:
	# Единый эталон масштаба для всех направлений. Поворот остаётся отдельным.
	var map_stride_speed := height / _camera.size * WALK_SOURCE_METERS_PER_SECOND
	return map_speed / map_stride_speed if map_stride_speed > 0.0 else 1.0
