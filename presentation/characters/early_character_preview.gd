extends SubViewport

var ground_anchor: Vector2

func load_model(path: String) -> Error:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_file(path, state)
	if result != OK:
		return result
	var model := document.generate_scene(state) as Node3D
	if model == null:
		return ERR_INVALID_DATA
	size = Vector2i(256, 256)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = UPDATE_ONCE
	add_child(model)
	var camera := Camera3D.new()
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


func map_bounds(foot: Vector2, height: float) -> Rect2:
	var scale_factor := height / float(size.y)
	return Rect2(foot - ground_anchor * scale_factor, Vector2(size) * scale_factor)
