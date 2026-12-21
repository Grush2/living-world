extends "res://batch044.gd"

const ITEMS := {
	"baton": ["thick", 0.0, 0.08, Vector3(.045,.28,.045), Color("7c4518")],
	"sword": ["thin", 0.0, .22, Vector3(.044,.54,.018), Color("257db3")],
	"axe": ["medium", .12, .13, Vector3(.04,.40,.04), Color("bf5823")],
	"hammer": ["check32", -.10, .12, Vector3(.04,.36,.04), Color("8348a6")],
	"spear": ["check42", .05, .2, Vector3(.025,.85,.025), Color("2c8196")],
	"staff": ["bar", 0.0, 0.0, Vector3(.029,.78,.029), Color("9a5329")],
	"shield": ["box", PI / 2., .045, Vector3(.21,.32,.045), Color("168554")],
	"orb": ["orb", -.18, .017, Vector3(.10,.10,.10), Color("ab3265")],
}
const POSITION_LIMIT := .0002
const ANGLE_LIMIT := .002
var palette_pixels: Image
var rests := {}
var meshes := {}
var actors: Array[Dictionary] = []
var review_dir: String
var statistics := {"mounts": 0, "equip_states": 0, "failures": [], "position_m": 0., "orientation_rad": 0.,
	"two_hand": {}, "profiles": {}, "limits": [POSITION_LIMIT, ANGLE_LIMIT]}
var check_count := 0

func matrix_rows(rows: Array) -> Transform3D:
	return Transform3D(Basis(vec(rows[0]),vec(rows[1]),vec(rows[2])).transposed(),
		Vector3(rows[0][3],rows[1][3],rows[2][3]))

func palette_pose(side: String, frame: int) -> Transform3D:
	var name := "hand_" + side
	var start := 3 * names.find(name)
	var a := palette_pixels.get_pixel(start,frame)
	var b := palette_pixels.get_pixel(start+1,frame)
	var c := palette_pixels.get_pixel(start+2,frame)
	var pose := Transform3D(Basis(Vector3(a.r,b.r,c.r),Vector3(a.g,b.g,c.g),Vector3(a.b,b.b,c.b)),
		Vector3(a.a,b.a,c.a))
	return pose * rests[name]

func local_item(kind: String) -> Transform3D:
	var spec: Array = ITEMS[kind]
	return Transform3D(Basis(Vector3.BACK,spec[1]),Vector3(0,spec[2],0))

func mount_from_palette(side: String, kind: String, frame: int, two: bool) -> Transform3D:
	var tag: String = "bar" if two else ITEMS[kind][0]
	return palette_pose(side,frame) * matrix_rows(sockets[side]) * matrix_rows(mounts[side][tag])

func test(condition: bool, message: String) -> void:
	check_count += 1
	if not condition:
		statistics.failures.append(message)

func make_mesh(kind: String) -> Mesh:
	var spec: Array = ITEMS[kind]
	var shape: PrimitiveMesh
	if kind == "orb":
		var ball := SphereMesh.new()
		ball.radius = .05
		ball.height = .10
		shape = ball
	else:
		var box := BoxMesh.new()
		box.size = spec[3]
		shape = box
	var material := StandardMaterial3D.new()
	material.albedo_color = spec[4]
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shape.material = material
	var head_sizes := {"axe":Vector3(.13,.11,.027),"hammer":Vector3(.135,.065,.060),
		"spear":Vector3(.055,.105,.023),"sword":Vector3(.105,.029,.028)}
	if not head_sizes.has(kind):
		return shape
	var head := BoxMesh.new()
	head.size = head_sizes[kind]
	var tip := float(spec[3].y)*.39
	var position := Vector3(0,-tip if kind=="sword" else tip,0)
	if kind=="axe": position.x = .055
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(shape,0,Transform3D.IDENTITY)
	surface.append_from(head,0,Transform3D(Basis.IDENTITY,position))
	surface.set_material(material)
	return surface.commit()

func make_actor(id: String) -> Dictionary:
	var ref := actor(id)
	var rig: Skeleton3D = ref.rig
	for side: String in ["r","l"]:
		var name := "hand_" + side
		rests[name] = rig.get_bone_global_rest(rig.find_bone(name))
	ref.node.hide()
	var before := draws.size()
	count = 1
	batches("B",[{"index":0,"id":id,"pos":Vector3.ZERO,"d":0,"offset":0,"speed":1.,"clip":"idle","length":1}])
	# Клиповое снаряжение 004.4 не создаётся для idle. Слот тела задаётся явно ниже.
	var body := draws.slice(before)
	var parts := {}
	var reference_parts := {}
	for side in ["r","l"]:
		parts[side] = add_item_node()
		reference_parts[side] = add_item_node()
	var markers := []
	for color in [Color("22a3ff"),Color("ffe20b"),Color("ff3686")]:
		var marker := add_item_node()
		var sphere := SphereMesh.new()
		sphere.radius = [.020,.025,.010][markers.size()]
		sphere.height = sphere.radius*2.
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		material.no_depth_test = true
		material.render_priority = markers.size()
		sphere.material = material
		marker.mesh = sphere
		markers.append(marker)
	return {"ref":ref,"balls":markers,"body":body,"parts":parts,"reference_parts":reference_parts,"id":id}

func add_item_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	group.add_child(node)
	node.hide()
	return node

func set_item(node: MeshInstance3D, kind: String, transform: Transform3D) -> void:
	node.mesh = meshes.get(kind)
	node.visible = node.mesh != null
	if node.visible:
		node.global_transform = transform

func measure(actual: Transform3D, ref: Transform3D, id: String) -> void:
	var position := actual.origin.distance_to(ref.origin)
	var delta := actual.basis.inverse() * ref.basis
	var skew := Vector3(delta.y.z-delta.z.y,delta.z.x-delta.x.z,delta.x.y-delta.y.x)
	var angle := atan2(skew.length(),delta.x.x+delta.y.y+delta.z.z-1.)
	test(actual.is_finite() and absf(actual.basis.determinant()-1.) < .001,id+" transform")
	test(position <= POSITION_LIMIT and angle <= ANGLE_LIMIT,id+" reference")
	statistics.mounts += 1
	statistics.position_m = maxf(statistics.position_m,position)
	statistics.orientation_rad = maxf(statistics.orientation_rad,angle)
	var profile: String = id.left(1)
	var row: Dictionary = statistics.profiles.get(profile,{"position_m":0.,"orientation_rad":0.,"samples":0})
	row.samples += 1
	row.position_m = maxf(row.position_m,position)
	row.orientation_rad = maxf(row.orientation_rad,angle)
	statistics.profiles[profile] = row

func pose(a: Dictionary, world: Transform3D, clip: String, key: int, right: String, left: String,
		two := false, show_ref := false, show_balls := false) -> void:
	var frame: int = slots[clip]+key
	var ref: Dictionary = a.ref
	var separation := screen.x * 2.45 if show_ref else Vector3.ZERO
	var skeleton: Node3D = ref.node
	skeleton.global_transform = world
	sample(ref,clip,key)
	ref.rig.force_update_all_bone_transforms()
	for draw in a.body:
		var mm: MultiMesh = draw.node.multimesh
		mm.set_instance_transform(0,world)
		mm.set_instance_custom_data(0,Color(frame,1,0,0))
		test(roundi(mm.get_instance_custom_data(0).r)==frame,a.id+" animation slot")
	for ball: MeshInstance3D in a.balls:
		ball.hide()
	var active := 0
	for side: String in ["r","l"]:
		var kind := right if side=="r" else left
		var node: MeshInstance3D = a.parts[side]
		var comparison: MeshInstance3D = a.reference_parts[side]
		if kind.is_empty():
			set_item(node,"",Transform3D.IDENTITY)
			set_item(comparison,"",Transform3D.IDENTITY)
			test(not node.visible and node.mesh==null,a.id+" empty "+side)
			continue
		active += 1
		var tag: String = "bar" if two else ITEMS[kind][0]
		var item_world := world * mount_from_palette(side,kind,frame,two)
		var reference := world * contact(ref,side,tag)
		var offset := local_item(kind)
		if two:
			var support := "l" if side=="r" else "r"
			var base := mount_from_palette(side,kind,slots.bar,true)
			var secondary := base.affine_inverse() * mount_from_palette(support,kind,slots.bar,true).origin
			var target_point := world * mount_from_palette(support,kind,frame,true).origin
			var uncorrected := (item_world * secondary).distance_to(target_point)
			var reference_target: Vector3 = (world * contact(ref,support,"bar")).origin
			test(target_point.distance_to(reference_target)<=POSITION_LIMIT,a.id+" support reference")
			# Поворачиваем жёсткий предмет вокруг ведущей точки. Поза кистей сохраняется.
			var object_line := item_world.basis * secondary
			var hand_line := target_point - item_world.origin
			if uncorrected>0.000001 and object_line.length_squared()>0.000001 and hand_line.length_squared()>0.000001:
				var turn := Basis(Quaternion(object_line.normalized(),hand_line.normalized()))
				item_world.basis = turn * item_world.basis
				var ref_line := reference.basis * secondary
				var ref_target_line := reference_target - reference.origin
				reference.basis = Basis(Quaternion(ref_line.normalized(),ref_target_line.normalized())) * reference.basis
			var corrected := (item_world * secondary).distance_to(target_point)
			test(corrected<=POSITION_LIMIT,a.id+" support distance")
			var label := "%s %s %s" % [a.id.left(1),kind,side]
			var data_row: Dictionary = statistics.two_hand.get(label,{"before_m":0.,"after_m":0.,"count":0})
			data_row.before_m = maxf(data_row.before_m,uncorrected)
			data_row.after_m = maxf(data_row.after_m,corrected)
			data_row.count += 1
			statistics.two_hand[label] = data_row
			if show_balls:
				var points := [item_world.origin,target_point,item_world*secondary]
				for i in points.size():
					a.balls[i].global_position = points[i]
					a.balls[i].show()
			# Центрируем геометрию по линии двуручного хвата.
			offset = Transform3D(Basis(Quaternion(Vector3.UP,secondary.normalized())),secondary*.5)
		set_item(node,kind,item_world*offset)
		test(node.visible and node.mesh==meshes[kind],a.id+" item mesh "+kind+" "+side)
		measure(node.global_transform,reference*offset,a.id+" "+kind+" "+side+" "+clip+str(key))
		var shifted := reference * offset
		shifted.origin -= separation
		set_item(comparison,kind if show_ref else "",shifted)
	var visible := 0
	for side in a.parts:
		if a.parts[side].visible: visible += 1
	test(visible==active and (not two or visible==1),a.id+" item count")
	for draw in a.body:
		test(roundi(draw.node.multimesh.get_instance_custom_data(0).r)==frame,a.id+" animation slot after equipment")
	statistics.equip_states += 1
	skeleton.position -= separation
	skeleton.visible = show_ref

func save_frame(name: String) -> void:
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(review_dir+"frames/"+name+".png")
	test(result==OK,"save "+name)

func run() -> void:
	initialize_lab()
	root.size = Vector2i(1280,720)
	root.msaa_3d = Viewport.MSAA_4X
	review_dir = target+"../equipment_review/"
	DirAccess.make_dir_recursive_absolute(review_dir+"frames/")
	bake_palette()
	palette_pixels = palette.get_image()
	for kind: String in ITEMS:
		meshes[kind] = make_mesh(kind)
	for id in ["Afitted","Bfitted","Cfitted"]:
		actors.append(make_actor(id))
	advance_frame(0)
	camera.size = 2.7
	camera.position = look*9.+Vector3.UP*.85
	var positions := [-1.6,0.,1.6]
	var kinds := ITEMS.keys()
	for i in kinds.size():
		for side in ["r","l"]:
			for j in actors.size():
				var kind: String = kinds[i]
				pose(actors[j],Transform3D(Basis(Vector3.UP,.25+j*.4),screen.x*positions[j]+Vector3.UP*.009),
					"walk",(i*3+j*4)%24,kind if side=="r" else "",kind if side=="l" else "")
			await save_frame("one_%02d_%s"%[i,side])
	# Техническая матрица прогоняет каждый тип и каждую руку по всем ключам ходьбы.
	for a in actors:
		for kind: String in ITEMS:
			for i in 25:
				var w := Transform3D(Basis(Vector3.UP,i*.263),Vector3(3.1,-.1,-2.7)+screen.x*i*.07)
				pose(a,w,"walk",i,kind,kind)
		for kind: String in ["staff","spear"]:
			for side in ["r","l"]:
				for i in 25:
					pose(a,Transform3D(Basis(Vector3.UP,i*.22),Vector3(3.,.009,-4.)),"bar",i,
						kind if side=="r" else "",kind if side=="l" else "",true)
	# Обновление одного владельца проверяем при занятых руках другого.
	var other := actors[1]
	pose(other,Transform3D.IDENTITY,"walk",11,"axe","shield")
	var unchanged: Transform3D = other.parts.l.global_transform
	pose(actors[0],Transform3D.IDENTITY,"walk",7,"orb","")
	test(other.parts.r.mesh==meshes.axe and other.parts.l.mesh==meshes.shield
		and other.parts.l.global_transform==unchanged,"independent equipment: change")
	pose(actors[0],Transform3D.IDENTITY,"walk",8,"","")
	test(other.parts.r.visible and other.parts.l.visible and other.parts.l.global_transform==unchanged,
		"independent equipment: remove")
	camera.size = 2.7
	for sequence_name in ["switch","two","independent"]:
		for tick in 96:
			var phase := tick/24
			for j in actors.size():
				var yaw := float(tick)*.031+j*.49
				var w := Transform3D(Basis(Vector3.UP,yaw),
					screen.x*(positions[j]+.24*sin(tick*.094+j))+Vector3.UP*.009)
				var key := (tick+j*7)%24
				if sequence_name=="switch":
					var pair: Array = [["sword","shield"],["hammer","orb"],["","orb"],["",""]][phase]
					pose(actors[j],w,"walk",key,pair[0],pair[1])
				elif sequence_name=="two":
					var right := (phase+j)%2==0
					var kind := "staff" if j%2==0 else "spear"
					pose(actors[j],w,"bar",key,kind if right else "",kind if not right else "",true,false,true)
				else:
					var pair: Array = [["axe","shield"],["baton","orb"],["spear","hammer"]][(phase+j)%3]
					pose(actors[j],w,["walk","run","idle"][j],(tick+j*7)%[24,16,60][j],pair[0],pair[1])
			await save_frame("%s_%03d"%[sequence_name,tick])
	for j in actors.size():
		var a := actors[j]
		for draw in a.body: draw.node.hide()
		for side in a.parts: a.parts[side].hide()
	var b := actors[1]
	for draw in b.body: draw.node.show()
	for i in 3:
		pose(b,Transform3D(Basis(Vector3.UP,.7*i),screen.x*1.225+Vector3.UP*.009),"walk",i*7,"sword","shield",false,true)
		await save_frame("compare_%d"%i)
	statistics.checks = check_count
	var output := FileAccess.open(review_dir+"equipment_checks.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(statistics,"  "))
	print("ATTACHMENTS ",statistics.mounts," CHECKS ",check_count," FAILURES ",statistics.failures.size())
	print("MAX ",statistics.position_m," m ",statistics.orientation_rad," rad")
	quit(0 if statistics.failures.is_empty() else 1)
