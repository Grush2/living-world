extends "res://family_view.gd"

func run() -> void:
    root.size=Vector2i(640,640)
    root.msaa_3d=Viewport.MSAA_4X
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    root.add_child(camera)
    camera.environment=Environment.new()
    camera.environment.background_mode=Environment.BG_COLOR
    camera.environment.background_color=Color("c6cfd7")
    var shader := Shader.new()
    shader.code=LIGHT
    var frames: Dictionary=data("build/motion").frames
    var curve := data("loose/curve")
    for id: String in ["Abase","Bbase","Cbase","rigidBbase","looseBbase","dropAbase","dropBbase","dropCbase"]:
        var scene := load("res://"+id+".glb") as PackedScene
        var model := scene.instantiate() as Node3D
        root.add_child(model)
        await process_frame
        var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
        var order: Array[int]=[]
        order.append_array(rig.get_parentless_bones())
        for i in rig.get_bone_count():
            order.append_array(rig.get_bone_children(order[i]))
        assert(order.size()==53)
        var meshes := {}
        for node: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var mat := ShaderMaterial.new()
            mat.shader=shader
            mat.set_shader_parameter("style",.5)
            if node.name==&"EyeMesh":
                var eye := node.mesh.surface_get_material(0) as StandardMaterial3D
                mat.set_shader_parameter("eyes",true)
                mat.set_shader_parameter("iris",eye.albedo_texture)
            node.material_override=mat
            var arr := node.mesh.surface_get_arrays(0)
            var w: PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
            assert(w.size()==arr[Mesh.ARRAY_VERTEX].size()*4)
            for i in range(0,w.size(),4):
                assert(absf(w[i]+w[i+1]+w[i+2]+w[i+3]-1.)<.0001)
            meshes[node.name]=[arr[Mesh.ARRAY_VERTEX].size(),arr[Mesh.ARRAY_INDEX].size()/3]
        report[id]=meshes
        var rear := id.begins_with("drop")
        if id in ["Bbase","dropBbase"]:
            var wrap := model.find_child("Wrap",true,false) as MeshInstance3D
            var times: Array[int]=[]
            var cost := 0
            for i in 150:
                var start := Time.get_ticks_usec()
                var t := (i%32)/32.
                wrap.set_blend_shape_value(1,t)
                if rear:
                    wrap.set_blend_shape_value(2,t)
                var spent := Time.get_ticks_usec()-start
                await RenderingServer.frame_post_draw
                if i>=30:
                    cost+=spent
                    times.append(Time.get_ticks_usec()-start)
            times.sort()
            report[id+"_us"]=[cost/120.,times[59],times[113]]
        for key: String in frames:
            if key!="rise06" and (not id.ends_with("Bbase") or id.begins_with("rigid")):
                continue
            if not (key.begins_with("rise") or key.begins_with("walk") or key in ["reference","stride","turn5","raise120","elbow","knee_up5","diagonal5","squat_twist08"]):
                continue
            var frame: Dictionary=frames[key]
            for part: String in ["Wrap","Cord"]:
                var cloth := model.find_child(part,true,false) as MeshInstance3D
                if rear and part=="Wrap":
                    assert(cloth.find_blend_shape_by_name("RearDrop")==2)
                    cloth.set_blend_shape_value(2,curve[key])
                else:
                    assert(cloth.get_blend_shape_count()==2)
                for j in 2:
                    cloth.set_blend_shape_value(j,frame.bend[j])
            model.position.y=frame.offset
            for index in order:
                var c: Array=frame.transforms[rig.get_bone_name(index)]
                rig.set_bone_global_pose(index,Transform3D(vec(c[0]),vec(c[1]),vec(c[2]),vec(c[3]))*rig.get_bone_global_rest(index))
            var tag := "cloth_"+id+key
            await shot(tag,112,0,.81,1.98)
            if key=="rise06" or key=="reference":
                await shot(tag+"iso",45,35,.78,1.98)
                for angle: int in [0,90,180]:
                    await shot(tag+str(angle),angle,0,.872+model.position.y,.83)
            if key=="reference":
                for angle in range(0,360,15):
                    await shot(tag+"turn"+str(angle),angle,0,.91,1.98)
        model.queue_free()
        await process_frame
    FileAccess.open(target+"../loose/import.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    quit()
