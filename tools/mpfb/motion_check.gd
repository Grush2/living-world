extends SceneTree

var results: Dictionary = {}

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    root.size = Vector2i(640, 800)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.2
    root.add_child(camera)
    camera.position = Vector3(0.08, 1.02, 4)
    var light := DirectionalLight3D.new()
    root.add_child(light)
    light.rotation_degrees = Vector3(-28, -32, 0)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("dce3ed")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color.WHITE
    env.ambient_light_energy = 0.58
    camera.environment = env
    for id: String in ["A", "B", "C", "A04", "B04", "C04"]:
        var scene := load("res://%s.glb" % id) as PackedScene
        var model := scene.instantiate() as Node3D
        root.add_child(model)
        await process_frame
        var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
        for item: MeshInstance3D in model.find_children("Rod*","MeshInstance3D"):
            item.hide()
        var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://"+id+".motion.json"))
        var frames: Dictionary = source.frames
        var indices := {}
        var weight_error := 0.0
        for part: String in ["Suit","Body"]:
            var node := model.find_child(part,true,false) as MeshInstance3D
            var arrays := node.mesh.surface_get_arrays(0)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
            assert(weights.size()==vertices.size()*4)
            for i in range(0,weights.size(),4):
                weight_error = maxf(weight_error,absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.0))
            var ids: Array[int] = []
            for point: Array in source.rest[part]:
                var target := vec(point)
                var nearest := -1
                var distance := INF
                for i in vertices.size():
                    var d := target.distance_squared_to(vertices[i])
                    if d < distance:
                        nearest = i
                        distance = d
                assert(distance < 0.000001)
                ids.append(nearest)
            indices[part]=ids
        var order: Array[int] = []
        order.append_array(rig.get_parentless_bones())
        var pos := 0
        while pos < order.size():
            order.append_array(rig.get_bone_children(order[pos]))
            pos += 1
        results[id] = {"weights":weight_error,"bones":rig.get_bone_count(),"frames":{}}
        for label: String in frames:
            var frame: Dictionary = frames[label]
            model.position.y = frame.offset
            for index in order:
                var columns: Array = frame.transforms[rig.get_bone_name(index)]
                var delta := Transform3D(vec(columns[0]),vec(columns[1]),vec(columns[2]),vec(columns[3]))
                rig.set_bone_global_pose(index,delta*rig.get_bone_global_rest(index))
            await process_frame
            await RenderingServer.frame_post_draw
            var errors := {}
            for part: String in ["Suit","Body"]:
                var mesh := model.find_child(part,true,false) as MeshInstance3D
                var baked := mesh.bake_mesh_from_current_skeleton_pose()
                var actual: PackedVector3Array = baked.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
                var peak := 0.0
                for j in indices[part].size():
                    peak=maxf(peak,actual[indices[part][j]].distance_to(vec(frame.points[part][j])))
                errors[part]=peak
            results[id].frames[label] = errors
            if label in ["reference","lift5","walk04","rise06","reach5","cross08","carry08","side08","squat_twist08"]:
                root.get_texture().get_image().save_png("res://motion_"+id+"_"+label+".png")
        model.free()
    var file := FileAccess.open("res://comparison.json",FileAccess.WRITE)
    file.store_string(JSON.stringify(results,"  "))
    file.close()
    quit()

func vec(a: Array) -> Vector3:
    return Vector3(a[0],a[1],a[2])
