extends RefCounted

# A deterministic, isolated set for comparing the camera and character.
# One mesh per family so that the foliage can be hidden for diagnosis.
var rng := RandomNumberGenerator.new()
var st := SurfaceTool.new()
var root := Node3D.new()

static func build() -> Node3D:
	var grove := RefCounted.new()
	grove.set_script(load("res://tools/probe030/grove.gd"))
	return grove.call("_generate")


func _generate() -> Node3D:
	rng.seed = 302109
	root.name = "Woodland"
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ground()
	_finish("Meadow", false)
	_plants()
	_finish("Wildflowers", false)
	_shelter(Vector3(-3,0,-2.6))
	_finish("ReedShelter")
	for point: Vector2 in [Vector2(-6,-3.3),Vector2(-7.1,2.4),Vector2(-5.3,-6),Vector2(1.7,-6.8),
			Vector2(5,-4.3),Vector2(7,-1.7),Vector2(7.5,3.8),Vector2(-.8,-7.3),Vector2(8,-6)]:
		_tree(Vector3(point.x,0,point.y),rng.randf_range(.8,1.2))
	for i in 12:
		_tree(Vector3(i*1.9-10,0,rng.randf_range(-12,-9)),rng.randf_range(.8,1.4))
	_finish("Canopy")
	return root


func _finish(title: String, shadows := true) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .93
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = st.commit()
	if not shadows:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _tri(a: Vector3,b: Vector3,c: Vector3,col: Color) -> void:
	st.set_normal((c-a).cross(b-a).normalized())
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _stick(a: Vector3,b: Vector3,r: float,s: float,col: Color,n := 6) -> void:
	if a.is_equal_approx(b):
		return
	var axis := (b-a).normalized()
	var ortho := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	for i in n:
		var u := ortho.rotated(axis,TAU*i/n)
		var v := ortho.rotated(axis,TAU*(i+1)/n)
		var shade := col.darkened(rng.randf()*.13)
		_tri(a+r*u,b+s*u,b+s*v,shade)
		_tri(a+r*u,b+s*v,a+r*v,shade)
		if s > .015:
			_tri(b,b+s*v,b+s*u,col.lightened(.12))


func _clump(p: Vector3,scale: Vector3,col: Color,n := 7) -> void:
	var prev: Array[Vector3] = []
	for j in 5:
		var ring: Array[Vector3] = []
		var angle := PI*(j*.25-.5)
		for i in n:
			var a := TAU*(i+.22*(j%2))/n
			var d := Vector3(cos(a)*cos(angle),sin(angle),sin(a)*cos(angle))
			ring.append(p+d*scale*(rng.randf_range(.86,1.13) if j>0 and j<4 else 1.0))
		if j>0:
			for i in n:
				var k := (i+1)%n
				var tint := col.darkened((4-j)*.079+rng.randf()*.066)
				if j<4:
					_tri(prev[i],ring[k],ring[i],tint)
				if j>1:
					_tri(prev[i],prev[k],ring[k],tint)
		prev = ring


func _path(x: float,z: float) -> float:
	var lane := absf(z-.42*sin(x*.85)-.12*sin(2*x))-.81
	var clearing := Vector2(x-2,z-1.8).length()-1.36
	var door := Vector2(x+3,z+1.12).length()-1.0
	return minf(minf(lane,clearing),door)+.12*sin(8*x+2*z)*cos(4*z)


func _ground() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = .43
	var prev: Array[Color] = []
	for j in 241:
		var line: Array[Color] = []
		for i in 241:
			var x := .2*i-24
			var z := .2*j-24
			var d := _path(x,z)
			var m := noise.get_noise_2d(x,z)
			var grass := Color("587639").lerp(Color("acb94f"),clampf(.55+1.25*m,0,1))
			var clay := Color("af7848").lerp(Color("dfb477"),.55+m)
			var edge := smoothstep(-.2,.27,d)
			var shade := clay.lerp(grass,edge).darkened(.035*rng.randf())
			if x < -1.6 and x > -4.4 and z < -1.2 and z > -4:
				shade = shade.darkened(.29)
			line.append(shade)
			if i>0 and j>0:
				var p := Vector3(x,-.018,z)
				st.set_normal(Vector3.UP)
				st.set_color(line[i])
				st.add_vertex(p)
				st.set_color(line[i-1])
				st.add_vertex(p+Vector3.LEFT*.2)
				st.set_color(prev[i-1])
				st.add_vertex(p+Vector3(-.2,0,-.2))
				st.add_vertex(p+Vector3(-.2,0,-.2))
				st.set_color(prev[i])
				st.add_vertex(p+Vector3.FORWARD*.2)
				st.set_color(line[i])
				st.add_vertex(p)
		prev = line


func _plants() -> void:
	for i in 8500:
		var p := Vector3(rng.randf_range(-10,10),-.015,rng.randf_range(-11,9))
		var d := _path(p.x,p.z)
		if d < .04:
			if rng.randf()<.1:
				_clump(p,Vector3(.058,.024,.044),Color("ad855a"),4)
			continue
		if absf(p.x+3)<1.36 and absf(p.z+2.6)<1.36:
			continue
		var h := rng.randf_range(.06,.31)*smoothstep(-.15,.85,d)
		var col := Color("66873a").lerp(Color("c4c759"),rng.randf())
		for j in 5:
			var dir := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)
			var a := p+dir*.035
			var width := dir.cross(Vector3.UP)*h*.11
			var tip := a+(dir*.48+Vector3.UP)*h*rng.randf_range(.75,1.25)
			_tri(a-width,tip,a+width,col)
		if i%23==0:
			var tip := p+Vector3.UP*h*1.2
			_stick(p,tip,.008,.004,Color("548039"),3)
			_clump(tip,Vector3(.04,.027,.04),Color("ffce56") if i%3 else Color("fff3db"),4)
		if i%79==0 and d>.6:
			var radius := rng.randf_range(.12,.46)
			if absf(absf(p.x)-1.12)<.77 and absf(p.z)<3.05:
				p.x += signf(p.x)*2.1
			_clump(p,Vector3(1,.75,.83)*radius,Color("898578") if i%2 else Color("879f42"))


func _tree(p: Vector3,s: float) -> void:
	var bark := Color("815037")
	var trunk := p+Vector3(.16,2.35,.04)*s
	_stick(p,trunk,.26*s,.15*s,bark,9)
	for i in 7:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/7)
		_stick(p+Vector3.UP*.52*s,p+dir*.65*s,.142*s,.036*s,bark)
		var end := trunk+(dir*1.03+Vector3.UP*rng.randf_range(.23,1.3))*s
		_stick(trunk-Vector3.UP*.62,end,.112*s,.05*s,bark)
		var green := Color("347240").lerp(Color("91ab3c"),rng.randf()*.8)
		_clump(end,Vector3(1.25,.95,1.19)*s,green,9)
		for k in 6:
			var offset := Vector3.RIGHT.rotated(Vector3.UP,k*TAU/6)*.94
			_clump(end+(offset+Vector3.UP*rng.randf_range(-.24,.53))*s,Vector3(.59,.47,.54)*s,green.lightened(rng.randf()*.09))
	_clump(trunk+Vector3.UP*1.84*s,Vector3(1.38,1.22,1.46)*s,Color("85a641"),10)


func _shelter(p: Vector3) -> void:
	var wood := Color("91603c")
	var rope := Color("d3ab64")
	var apex := p+Vector3.UP*2.15
	var front := Vector3.BACK*1.24
	_tri(p-front-Vector3.RIGHT*1.43,p-front+Vector3.RIGHT*1.43,apex-front,Color("38251a"))
	_stick(apex-front*1.22,apex+front*1.24,.095,.086,wood)
	for side: int in [-1,1]:
		var bottom := p+Vector3.RIGHT*side*1.4
		for i in 5:
			var delta := front*(i*.5-1)
			_stick(bottom+delta,apex.lerp(bottom,-.13)+delta,.076,.057,wood)
		_tri(bottom-front,bottom+front,apex+front,Color("815129"))
		_tri(bottom-front,apex+front,apex-front,Color("815129"))
		for j in 5:
			var f := j*.2
			var normal := Vector3(side,.65,0)
			var start := bottom.lerp(apex,f)+normal*.15
			var end := bottom.lerp(apex,f+.215)+normal*.065
			for i in 67:
				var delta := front*(i/32.0-1.03)
				var tail := start+delta+Vector3.DOWN*rng.randf_range(.06,.21)
				var straw := Color("b47235").lerp(Color("eed482"),rng.randf())
				_stick(end+delta,tail,.037,.048,straw,5)
				_stick(tail+normal*.045,end+delta+normal*.034,.007,.006,rope,3)
			var rail := start.lerp(end,.48)+normal*.064
			_stick(rail-front*1.12,rail+front*1.12,.025,.023,wood)
			for k in 5:
				var knot := rail+front*(k*.5-1)
				_stick(knot-Vector3.BACK*.025,knot+Vector3.BACK*.025,.034,.034,rope)
		_stick(bottom+front*1.12,apex.lerp(bottom,-.12)+front*1.12,.076,.055,wood)
		for i in 17:
			var f := i*.037
			var base := bottom.lerp(p,f)+front
			_stick(base,base+Vector3.UP*2.15*f,.037,.039,wood.lightened(rng.randf()*.25))
	_stick(apex+front*.98,apex+front*1.17,.142,.135,rope)
