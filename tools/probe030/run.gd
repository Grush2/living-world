extends SceneTree

const Transfer := preload("res://tools/probe030/transfer.gd")
const Grove := preload("res://tools/probe030/grove.gd")
const OUT := "res://.godot/probe030/"
var stage := Node3D.new()
var motion := Transfer.new()
var sun := DirectionalLight3D.new()
var lamp := OmniLight3D.new()
var environment := Environment.new()
var camera := Camera3D.new()
var flames: Array[MeshInstance3D] = []
var smoke: Array[MeshInstance3D] = []
var stats := {}
var night := false
var time := 0.0
var live := false
var active := 1
var width := 16.0
var projection := false
var ready_to_play := false
var shadows: Array[MeshInstance3D] = []

func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	live = "live" in OS.get_cmdline_user_args()
	root.add_child(stage)
	if not motion.setup(stage):
		push_error("Missing or incompatible animation file")
		quit(2)
		return
	for k in 2:
		stats[k] = motion.measure(k)
		print("WALK ",k," ",stats[k])
		if stats[k].cycle_m <= .1 or stats[k].left.samples < 1 or stats[k].right.samples < 1:
			quit(1)
			return
	var sky := WorldEnvironment.new()
	sky.environment = environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("233634")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.add_child(sky)
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-48,-34,0)
	sun.shadow_enabled = true
	sun.shadow_bias = .015
	sun.shadow_normal_bias = .46
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 36
	stage.add_child(camera)
	camera.current = true
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	root.msaa_3d = Viewport.MSAA_4X
	light(false)
	if not live and not "movie" in OS.get_cmdline_user_args():
		await sheets()
	stage.add_child(Grove.build())
	for i in 4:
		var shadow := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(.42,.64)
		shadow.mesh = plane
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform float strength;
void fragment() {
	ALBEDO=vec3(.07,.035,.01);
	ALPHA=strength*(1.-smoothstep(.0,.5,distance(UV,vec2(.5))));
}"""
		var material := ShaderMaterial.new()
		material.shader = shader
		shadow.material_override = material
		stage.add_child(shadow)
		shadows.append(shadow)
	if not fireplace():
		quit(1)
		return
	set_view()
	ready_to_play = true
	if live:
		return
	if "movie" in OS.get_cmdline_user_args():
		await record()
		return
	for mode in 3:
		projection = mode == 2
		set_view()
		light(mode == 1)
		frame(.65)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		write_png(image,["day","night","perspective"][mode])
	var file := FileAccess.open(OUT+"metrics.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"speed_m_s":.833333,"bones":motion.indexes.size(),"reference":stats[0],"quaternius":stats[1],"samples_per_cycle":64,"threshold_mm":24},"  "))
	file.close()
	print("PROBE OK")
	quit()


func write_png(image: Image, label: String) -> void:
	if image.save_png(OUT+label+".png") != OK:
		push_error("PNG "+label)
		quit(1)


func sheets() -> void:
	root.transparent_bg = true
	root.size = Vector2i(256,256)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.45
	camera.position = Vector3(0,3.2,4.24)
	camera.look_at(Vector3(0,.9,0))
	for k in 2:
		var actor := motion.actors[k]
		actor.show()
		motion.actors[1-k].hide()
		var atlas := Image.create_empty(4096,2048,false,Image.FORMAT_RGBA8)
		for row in 8:
			actor.rotation.y = TAU*row/8.0
			var distinct := {}
			for f in 16:
				motion.pose(k,f/16.0)
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				if img.get_used_rect().size.y < 100:
					push_error("Missing frame")
					quit(1)
					return
				distinct[hash(img.get_data())] = true
				atlas.blit_rect(img,Rect2i(0,0,256,256),Vector2i(f*256,row*256))
			if distinct.size() != 16:
				push_error("Duplicate frames")
				quit(1)
				return
		write_png(atlas,"ual" if k else "reference")
	root.transparent_bg = false
	root.size = Vector2i(1440,900)
	await process_frame


func fireplace() -> bool:
	var asset := Transfer.model("res://art_sources/probe030/campfire.glb")
	if asset == null:
		return false
	stage.add_child(asset)
	asset.position = Vector3(2,0,1.8)
	asset.scale = Vector3.ONE*.6
	var mesh: MeshInstance3D = asset.find_children("*","MeshInstance3D",true,false)[0]
	if mesh.mesh.get_surface_count() != 10:
		return false
	var body := ArrayMesh.new()
	for i in 8:
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.mesh.surface_get_arrays(i))
		body.surface_set_material(i,mesh.mesh.surface_get_material(i))
	mesh.mesh = body
	stage.add_child(lamp)
	lamp.position = asset.position + Vector3.UP*.8
	lamp.light_color = Color("ff9c49")
	lamp.omni_range = 6.2
	lamp.omni_attenuation = 1.65
	for i in 23:
		var part := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var blob := SphereMesh.new()
		blob.radial_segments = 8
		blob.rings = 5
		part.mesh = blob
		part.material_override = mat
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if i<14:
			mat.albedo_color = Color("fff096") if i%2 else Color("ff691e")
			var shader := Shader.new()
			shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float time;
uniform float seed;
void vertex(){
	float h = clamp(VERTEX.y+.5,0.,1.);
	VERTEX.xz *= (1.-.84*h*h);
	VERTEX.x += h*h*(.28*sin(time*4.+seed+4.*h)-.35);
	VERTEX.z += h*h*.26*cos(time*6.+seed+6.*h);
}
void fragment(){
	float v=clamp(UV.y,0.,1.);
	ALBEDO=mix(vec3(1.,.19,.018),vec3(1.,.98,.5),smoothstep(.15,.83,v+sin(seed)*.23));
}"""
			var fire := ShaderMaterial.new()
			fire.shader = shader
			fire.set_shader_parameter("seed",i*1.65)
			part.material_override = fire
			flames.append(part)
		else:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smoke.append(part)
		stage.add_child(part)
	return true


func light(dark: bool) -> void:
	night = dark
	sun.light_energy = .23 if night else .69
	sun.light_color = Color("91afff") if night else Color("ffe2b6")
	environment.ambient_light_color = Color("6784bf") if night else Color("d2e0f9")
	environment.ambient_light_energy = .29 if night else .38


func set_view() -> void:
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE if projection else Camera3D.PROJECTION_ORTHOGONAL
	camera.size = width
	camera.fov = rad_to_deg(2*atan(width/34.4))
	camera.position = Vector3(0,10,14)
	camera.look_at(Vector3.ZERO)


func frame(t: float) -> void:
	var x := pingpong(3.2+t*.833333,7.0)-3.5
	for k in 2:
		var actor := motion.actors[k]
		actor.visible = k == active
		if not actor.visible:
			continue
		actor.position = Vector3(x,.0077-stats[k].floor_y,0)
		actor.rotation.y = PI*.5 if fmod(3.2+t*.833333,14.0)<7 else -PI*.5
		motion.pose(k,fposmod(.08+t*.833333/stats[k].cycle_m,1))
	update_shadows()
	lamp.light_energy = (3.1 if night else .19)*(1+.08*sin(11*t)+.06*sin(17*t))
	var base := lamp.position - Vector3.UP*.49
	for i in flames.size():
		(flames[i].material_override as ShaderMaterial).set_shader_parameter("time",t)
		var a := i*2.4
		var r := .18 if i%2==0 else .128
		var h := .37+.08*sin(8*t+i*3)+.09*sin(13*t-i)
		flames[i].position = base + Vector3(cos(a)*r,h*.46,sin(a)*r)
		flames[i].scale = Vector3(.196,h*1.37,.19)
		flames[i].rotation.z = .24*sin(a+t*4)+.14
	for i in smoke.size():
		var u := fposmod(t*.38+i/9.0,1)
		smoke[i].position = base+Vector3(-u*.87+.09*sin(i+t),.6+u*2.2,.09*cos(i+t))
		smoke[i].scale = Vector3.ONE*(.19+u*.58)
		var mat := smoke[i].material_override as StandardMaterial3D
		mat.albedo_color = Color(.72,.74,.8,.125*sin(PI*u))


func _process(delta: float) -> bool:
	if live and ready_to_play:
		time += delta
		frame(time)
		if Input.is_action_just_pressed("ui_cancel"):
			return true
		if Input.is_action_just_pressed("ui_accept"):
			light(not night)
		if Input.is_action_just_pressed("ui_right"):
			active = 1-active
		if Input.is_action_just_pressed("ui_left"):
			projection = not projection
		width = clampf(width+delta*5*Input.get_axis("ui_up","ui_down"),4,18)
		set_view()
	return false

func record() -> void:
	root.size = Vector2i(1024,640)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var caption := Label.new()
	layer.add_child(caption)
	caption.position = Vector2(26,19)
	caption.add_theme_font_size_override("font_size",21)
	caption.add_theme_constant_override("outline_size",7)
	caption.add_theme_color_override("font_outline_color",Color("182619"))
	var path := OUT+"frames/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	for i in 360:
		var t := i/24.0
		night = i>=216 and i<288
		projection = i>=288
		width = 7.3 if i<144 else 14.5
		set_view()
		light(night)
		frame(t if i<144 else fmod(t,3.0)+1.2)
		if i<144:
			caption.text = "Слева — текущий шаг    /    Справа — Quaternius    ·    0,83 м/с"
			for k in 2:
				var actor := motion.actors[k]
				actor.show()
				actor.rotation.y = 0
				actor.position = Vector3(-1.12+k*2.24, .0077-stats[k].floor_y, t*.833333-2.5)
				motion.pose(k,fposmod(.08+t*.833333/stats[k].cycle_m,1))
			camera.position.z += t*.833333-2.5
			update_shadows()
		else:
			caption.text = ["День   /   Ортографическая камера","Ночь   /   Свет очага","День   /   Перспективная камера"][floori((i-144)/72.0)]
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot.save_png(path+"%04d.png"%i)!=OK:
			quit(1)
			return
	print("MOVIE frames 360")
	quit()

func update_shadows() -> void:
	for i in 4:
		var k := i >> 1
		var actor := motion.actors[k]
		var shadow := shadows[i]
		shadow.visible = actor.visible
		if not actor.visible:
			continue
		var side := "_l" if i%2 == 0 else "_r"
		var point := actor.to_global(motion.joint(k,"ball"+side).lerp(motion.joint(k,"foot"+side),.45))
		shadow.position = Vector3(point.x,-.012,point.z)
		shadow.rotation.y = actor.rotation.y
		var strength := .64 - .52*smoothstep(.04,.18,point.y)
		(shadow.material_override as ShaderMaterial).set_shader_parameter("strength",strength)

