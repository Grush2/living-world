extends SceneTree

var results: Dictionary = {}

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    root.size = Vector2i(640, 800)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.05
    root.add_child(camera)
    camera.position = Vector3(0, 0.9, 4)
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
    for id: String in ["A", "B", "C", "low"]:
        var scene := load("res://%s.glb" % id) as PackedScene
        var model := scene.instantiate() as Node3D
        root.add_child(model)
        await process_frame
        var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
        var data := {"bones":rig.get_bone_count(),"meshes":{},"mapping":{},"attachments":{}}
        results[id] = data
        var mapping := {"Root":"Root","Hips":"pelvis","Spine":"spine_01","Chest":"spine_02","UpperChest":"spine_03","Neck":"neck_01","Head":"head"}
        for side: String in ["Left","Right"]:
            var suffix := "_l" if side=="Left" else "_r"
            for pair: String in ["Shoulder:clavicle","UpperArm:upperarm","LowerArm:lowerarm","Hand:hand","UpperLeg:thigh","LowerLeg:calf","Foot:foot","Toes:ball"]:
                mapping[side+pair.get_slice(":",0)] = pair.get_slice(":",1)+suffix
        var map := BoneMap.new()
        map.profile = SkeletonProfileHumanoid.new()
        for key: String in mapping:
            if rig.find_bone(mapping[key]) >= 0 and map.profile.find_bone(key) >= 0:
                map.set_skeleton_bone_name(key,mapping[key])
                data.mapping[key] = map.get_skeleton_bone_name(key)
        for obj: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var mat := obj.mesh.surface_get_material(0) as BaseMaterial3D
            var arr := obj.mesh.surface_get_arrays(0)
            var err := 0.0
            if arr[Mesh.ARRAY_WEIGHTS] != null:
                var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
                for i in range(0,weights.size(),4):
                    err = maxf(err,absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.0))
            var box := obj.global_transform * obj.get_aabb()
            data.meshes[obj.name] = {"material":mat.resource_name,"texture":mat.albedo_texture!=null,"weight_error":err,
                "binds":obj.skin.get_bind_count() if obj.skin else 0,"height":box.size.y,"floor":box.position.y,"z":box.get_center().z}
        var items: Array[Node] = model.find_children("Rod*","MeshInstance3D")
        var origins: Dictionary = {}
        for item: MeshInstance3D in items:
            origins[item.name] = item.global_position
        if id=="B":
            await photo("stand")
        for side: String in ["l","r"]:
            var i := rig.find_bone("lowerarm_"+side)
            rig.set_bone_pose_rotation(i,rig.get_bone_rest(i).basis.get_rotation_quaternion()*Quaternion(Vector3.RIGHT,0.65))
        await process_frame
        await process_frame
        for item: MeshInstance3D in items:
            var parent := item.get_parent() as BoneAttachment3D
            data.attachments[item.name] = [str(parent.bone_name) if parent else "",item.global_position.distance_to(origins[item.name])]
        if id=="B":
            await photo("flex")
        if items.size()==2:
            items[0].free()
            data.independent = is_instance_valid(items[1]) and rig.get_bone_count()==53
        model.free()
    var file := FileAccess.open("res://results.json",FileAccess.WRITE)
    file.store_string(JSON.stringify(results,"  "))
    file.close()
    quit()

func photo(label: String) -> void:
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png("res://"+label+".png")

