extends SkeletonModifier3D

# Right palm, in the bind coordinates of hand_r. Only applied during rendering.
var joints: Array[int] = []
var rotations: Array[Quaternion] = []
static var shared_mesh: ArrayMesh

func prepare(rig: Skeleton3D) -> void:
	for finger in ["index", "middle", "ring", "pinky", "thumb"]:
		var angles: Array = [43, 48, 23]
		if finger == "thumb":
			angles = [23, 12, 16]
		for segment in 3:
			var joint := rig.find_bone("%s_0%d_r" % [finger, segment + 1])
			if joint < 0:
				continue
			joints.append(joint)
			var rest := rig.get_bone_rest(joint).basis.get_rotation_quaternion()
			rotations.append(rest * Quaternion(Vector3.RIGHT, deg_to_rad(angles[segment])))


func _process_modification() -> void:
	var rig := get_skeleton()
	if rig != null:
		for i in joints.size():
			rig.set_bone_pose_rotation(joints[i], rotations[i])


static func stone() -> MeshInstance3D:
	if shared_mesh == null:
		# Asymmetric bifacial flint. The rounded end sits between thumb and fingers.
		var outline := PackedVector2Array([Vector2(-45,0), Vector2(-40,23), Vector2(-22,33),
			Vector2(2,34),Vector2(29,30),Vector2(48,22),Vector2(61,20),Vector2(99,2),
			Vector2(74,-13),Vector2(59,-15),Vector2(42,-25),Vector2(12,-32),
			Vector2(-16,-32),Vector2(-35,-24)])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = .86
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(material)
		st.set_smooth_group(-1)
		for side in [-1,1]:
			var center := Vector3(.009, .019 * side, .003)
			for i in outline.size():
				var a := Vector3(outline[i].x, 0, outline[i].y) * .001
				var b := Vector3(outline[(i+1)%outline.size()].x, 0, outline[(i+1)%outline.size()].y) * .001
				var p := a.lerp(center,.39)
				var q := b.lerp(center,.39)
				p.y *= 1.4
				q.y *= 1.4
				var points := [a,b,p,p,b,q,p,q,center]
				if side > 0:
					points.reverse()
				for k in 9:
					st.set_color(Color("6b5550").lerp(Color("e5c595"),.12 * ((i * 3 + floori(k/3.0)) % 6)))
					st.add_vertex(points[k])
		st.generate_normals()
		shared_mesh = st.commit()
	var item := MeshInstance3D.new()
	item.mesh = shared_mesh
	var axis := Vector3(.62,.27,.737).normalized()
	var normal := Vector3(-.77,0,.64).normalized()
	item.transform = Transform3D(Basis(axis,normal,axis.cross(normal)).orthonormalized(),Vector3(-.029,.099,.011))
	return item
