extends SceneTree

const Preview := preload("res://presentation/characters/early_character_preview.gd")
const BASE := "G:/GameDev/Assets/Characters/ART-PIPE-004.5/godot/"
const FRAMES := 16

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var view := Preview.new()
	root.add_child(view)
	if view.load_model(BASE + "Bfitted.glb") != OK or view.load_locomotion(BASE + "Library.glb") != OK:
		quit(2)
		return
	view.refresh_ground_anchor()
	preload("res://presentation/characters/early_character_colors.gd").new().apply(view._model, 3)
	view.set_flint(true)
	var rig := view.mount.get_parent() as Skeleton3D
	var hand := rig.find_bone("hand_r")
	var atlas := Image.create_empty(FRAMES*256,8*256,false,Image.FORMAT_RGBA8)
	var empty := Image.create_empty(FRAMES*256,8*256,false,Image.FORMAT_RGBA8)
	var visible_changes := 0
	var contact := Image.create_empty(8*210,2*240,false,Image.FORMAT_RGBA8)
	contact.fill(Color("263837"))
	var worst := 0.0
	var min_frames := FRAMES
	for row in 8:
		var direction := Vector2.DOWN.rotated(-TAU * row / 8.0)
		view.update_locomotion(true,true,direction,0.0)
		view._player.stop()
		view._player.play(&"walk",0.0)
		var unique := {}
		for frame in FRAMES:
			view._player.seek(view._player.current_animation_length * frame / FRAMES,true)
			await RenderingServer.frame_post_draw
			var pose := rig.get_bone_global_pose(hand)
			worst = maxf(worst,view.mount.position.distance_to(pose.origin))
			if not view.mount.basis.is_equal_approx(pose.basis):
				push_error("Grip rotation differs")
				quit(1)
				return
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			if img.get_used_rect().size.y < 90:
				quit(1)
				return
			unique[hash(img.get_data())] = true
			atlas.blit_rect(img, Rect2i(0,0,256,256), Vector2i(frame*256,row*256))
			view.set_flint(false)
			await RenderingServer.frame_post_draw
			var unarmed := view.get_texture().get_image()
			unarmed.convert(Image.FORMAT_RGBA8)
			empty.blit_rect(unarmed, Rect2i(0,0,256,256), Vector2i(frame*256,row*256))
			if hash(img.get_data()) != hash(unarmed.get_data()):
				visible_changes += 1
			view.set_flint(true)
			if row in [0,2] and frame%2==0:
				contact.blend_rect(img, Rect2i(23,8,210,240),Vector2i(frame/2*210,row/2*240))
		min_frames = mini(min_frames,unique.size())
	print("Visible changes ", visible_changes)
	if visible_changes == 0 or empty.save_png(dir.path_join("empty.png")) != OK:
		quit(1)
		return
	view._camera.size = .34
	var close := Image.create_empty(4*256,256,false,Image.FORMAT_RGBA8)
	close.fill(Color("263837"))
	for i in 4:
		var wrist := view.mount.global_position
		view._camera.position = wrist + Vector3(.9,.2,.4).rotated(Vector3.UP,i*TAU/4)
		view._camera.look_at(wrist)
		await RenderingServer.frame_post_draw
		var shot := view.get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		close.blend_rect(shot,Rect2i(0,0,256,256),Vector2i(i*256,0))
	if close.save_png(dir.path_join("grip.png")) != OK:
		quit(1)
		return
	view.set_flint(false)
	var ok := not view.mount.visible and not view.grip.active and worst < .0001 and min_frames == FRAMES
	print("FLINT frames 128 unique_min ",min_frames," wrist_error_m ",worst," removal ",not view.mount.visible)
	ok = ok and atlas.save_png(dir.path_join("atlas.png")) == OK and contact.save_png(dir.path_join("poses.png")) == OK
	quit(0 if ok else 1)
