extends "res://family_view.gd"

func cache_material(id: String,row: Dictionary) -> ShaderMaterial:
    var code := Shader.new()
    code.code=LIGHT.replace("void fragment()", """
uniform sampler2D surface_cache : filter_nearest, repeat_disable;
uniform int sample_row;
void vertex(){
    int col=2*int(UV.x*1600.0);
    VERTEX=texelFetch(surface_cache,ivec2(col,sample_row),0).xyz;
    NORMAL=texelFetch(surface_cache,ivec2(col+1,sample_row),0).xyz;
}
void fragment()""")
    var material := ShaderMaterial.new()
    material.shader=code
    var bytes := FileAccess.get_file_as_bytes(target+"../"+id+".bin")
    assert(bytes.size()==row.cache_bytes)
    var img := Image.create_from_data(3200,bytes.size()/25600,false,Image.FORMAT_RGBAH,bytes)
    material.set_shader_parameter("surface_cache",ImageTexture.create_from_image(img))
    material.set_shader_parameter("style",.5)
    return material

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
    var frames: Dictionary=data("motion").frames
    var contract := data("contract")
    var dataset := data("B")
    for p: String in ["A","C"]:
        if FileAccess.file_exists(target+"../"+p+".json"):
            dataset.models.merge(data(p).models)
    var fit := frames.has("left5")
    var hybrid := frames.has("armsR12")
    var layers := frames.has("novel000")
    var cached := frames.has("blind000")
    if fit:
        for src: String in dataset.models.keys():
            if FileAccess.file_exists("res://old"+src+".glb"):
                var previous := data(("../MPFB-003.5/" if cached else "../MPFB-003.4/" if layers else "../MPFB-003.3/" if hybrid else "../MPFB-003.2/")+src.left(1))
                var old: Dictionary=previous.models[src]
                if not layers:
                    old.frames=dataset.models[src].frames
                dataset.models["old"+src]=old
    if hybrid and not layers:
        var sample: Dictionary=data("local").models.Bskirt
        sample.frames={"pace024":{}}
        dataset.models["local"]=sample
        dataset.models["cloth"]=sample.duplicate(true)
        dataset.models.cloth["keys"]={}
    for id: String in dataset.models:
        if "--heads-only" in OS.get_cmdline_user_args() and not (id.ends_with("hat") or id.ends_with("crop")):
            continue
        var row: Dictionary=dataset.models[id]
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
        var playback: ShaderMaterial
        for node: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var mat := ShaderMaterial.new()
            assert(node.mesh.surface_get_material(0)!=null)
            mat.shader=shader
            mat.set_shader_parameter("style",.5)
            if node.name==&"EyeMesh":
                var eye := node.mesh.surface_get_material(0) as StandardMaterial3D
                mat.set_shader_parameter("eyes",true)
                mat.set_shader_parameter("iris",eye.albedo_texture)
            node.material_override=mat
            if row.has("samples") and node.name in [&"Hem",&"Cape"]:
                playback=cache_material(id,row)
                node.material_override=playback
                node.extra_cull_margin=1.
            var arr := node.mesh.surface_get_arrays(0)
            if row.has("samples") and node.name in [&"Hem",&"Cape"]:
                var ids := {}
                for uv: Vector2 in arr[Mesh.ARRAY_TEX_UV]:
                    ids[int(uv.x*1600.)]=true
                assert(ids.size()==1600 and ids.has(0) and ids.has(1599))
            var w: PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
            assert(w.size()==arr[Mesh.ARRAY_VERTEX].size()*4)
            for i in range(0,w.size(),4):
                assert(absf(w[i]+w[i+1]+w[i+2]+w[i+3]-1.)<.0001)
            meshes[node.name]=[arr[Mesh.ARRAY_VERTEX].size(),arr[Mesh.ARRAY_INDEX].size()/3]
        report[id]=meshes
        assert(meshes.size()==row.mesh.size())
        for part: String in meshes:
            assert(meshes[part][1]==row.mesh[part][1])
        var cap := model.find_child("Cap",true,false) as MeshInstance3D
        var hair := model.find_child("Hair",true,false) as MeshInstance3D
        var short := model.find_child("Short",true,false) as MeshInstance3D
        if cap:
            assert((meshes as Dictionary).has("Hair"))
            var weights := cap.mesh.surface_get_arrays(0)
            var binds: PackedInt32Array=weights[Mesh.ARRAY_BONES]
            var values: PackedFloat32Array=weights[Mesh.ARRAY_WEIGHTS]
            for i in binds.size():
                if values[i]>0.:
                    assert(cap.skin.get_bind_name(binds[i])==&"head" or cap.skin.get_bind_bone(binds[i])==rig.find_bone("head"))
            hair.hide()
        var player := id.begins_with("B")
        var panels: Dictionary={}
        if layers and id.ends_with("cloak") and not id.begins_with("old"):
            for kind: String in ["tunic","skirt","fitted"]:
                var source_id := id.left(1)+kind
                var donor := (load("res://"+source_id+".glb") as PackedScene).instantiate()
                for part: MeshInstance3D in donor.find_children("*","MeshInstance3D"):
                    if part.name not in [&"Hem",&"Vest"]:
                        continue
                    var copy := part.duplicate() as MeshInstance3D
                    copy.name=kind+str(part.name)
                    copy.material_override=hair.material_override
                    if cached and part.name==&"Hem":
                        copy.material_override=cache_material(source_id,dataset.models[source_id])
                    rig.add_child(copy)
                    copy.skeleton=copy.get_path_to(rig)
                    copy.hide()
                    panels[copy.name]=copy
                donor.free()
        if layers and not cached and id in ["Bskirt","oldBskirt","Bcloak","oldBcloak"]:
            await crowd(id,scene,row,model)
        if hybrid and not cached and id in ["Bskirt","oldBskirt","Bcloak","oldBcloak"]:
            camera.size=1.98
            camera.position=Vector3(0,.865,4)
            camera.look_at(Vector3(0,.865,0))
            var part_name := "Hem" if id.ends_with("skirt") else "Cape"
            var panel := model.find_child(part_name,true,false) as MeshInstance3D
            var costs: Array[int]=[]
            var cpu := 0
            for i in 120:
                var code := "pace%03d"%(i%48)
                var values: Dictionary=row.tracks[code] if row.has("tracks") else dataset.channels[code]
                var begin := Time.get_ticks_usec()
                for j in panel.get_blend_shape_count():
                    panel.set_blend_shape_value(j,values[panel.mesh.get_blend_shape_name(j)])
                var submitted := Time.get_ticks_usec()-begin
                await RenderingServer.frame_post_draw
                if i>=24:
                    costs.append(Time.get_ticks_usec()-begin)
                    cpu+=submitted
            costs.sort()
            report[id+"_us"]=[costs[47],costs[91],cpu/96.]
        for key: String in row.frames:
            if playback:
                playback.set_shader_parameter("sample_row",row.samples[key])
            var frame: Dictionary=frames[key]
            for part: String in row["keys"]:
                var cloth := model.find_child(part,true,false) as MeshInstance3D
                assert(cloth.get_blend_shape_count()==row["keys"][part].size())
                for shape: String in row["keys"][part]:
                    var idx := cloth.find_blend_shape_by_name(shape)
                    assert(idx>=0)
                    var value: float=row.tracks[key][shape] if shape.begins_with("Drape") else dataset.channels[key][shape]
                    cloth.set_blend_shape_value(idx,value)
                    assert(is_equal_approx(cloth.get_blend_shape_value(idx),value))
            model.position.y=frame.offset
            for index in order:
                var c: Array=frame.transforms[rig.get_bone_name(index)]
                rig.set_bone_global_pose(index,Transform3D(vec(c[0]),vec(c[1]),vec(c[2]),vec(c[3]))*rig.get_bone_global_rest(index))
            for side: String in ["l","r"]:
                var grip: Array=contract.grips[side]
                var local := Vector3(grip[0][3],grip[1][3],grip[2][3])
                var hand := rig.get_bone_global_pose(rig.find_bone("hand_"+side))
                assert((hand*local).distance_to(vec(dataset.anchors[key][side]))<.0001)
            var tag := id+"_"+key
            if fit:
                var source := id.trim_prefix("old")
                if layers and source in ["Btunic","Bskirt","Bcloak"] and key=="reference":
                    for a: int in [0,90,180,270]:
                        await shot(tag+"zone"+str(a),a if a!=270 else 35,78 if a==270 else 0,1.43 if source=="Bcloak" else .99,.61)
                if not panels.is_empty() and key in ["reference","rise06","walk00","novel018","knee_up5"]:
                    var wrap := model.find_child("Wrap",true,false) as MeshInstance3D
                    var cord := model.find_child("Cord",true,false) as MeshInstance3D
                    for kind: String in ["wrap","tunic","skirt"]:
                        wrap.visible=kind=="wrap"
                        cord.visible=wrap.visible
                        for item: String in panels:
                            var piece: MeshInstance3D=panels[item]
                            piece.visible=item.begins_with(kind) or (kind=="skirt" and item=="fittedVest")
                            if piece.visible and item.ends_with("Hem"):
                                if cached:
                                    (piece.material_override as ShaderMaterial).set_shader_parameter("sample_row",dataset.models[id.left(1)+kind].samples[key])
                                for j in piece.get_blend_shape_count():
                                    piece.set_blend_shape_value(j,dataset.models[id.left(1)+kind].tracks[key][piece.mesh.get_blend_shape_name(j)])
                        await shot(tag+kind,132,0,.865,1.98)
                    for item: MeshInstance3D in panels.values():
                        item.hide()
                    wrap.show()
                    cord.show()
                if hybrid and key=="pace024" and id in ["local","cloth","Bskirt"]:
                    await shot(id+"method",30,0,.865,1.98)
                if key.begins_with("look"):
                    if source=="Bhat" or source=="Bcrop":
                        var phase := key.right(3).to_int()
                        short.visible=phase<18 or phase>=54
                        cap.visible=phase<36 or phase>=54
                        hair.visible=not cap.visible
                        await shot(tag,25,0,1.63,.43)
                    continue
                if key.begins_with("blind") and id=="Bflared":
                    await shot(tag,24,0,.86,1.98)
                if key.begins_with("pace") or key.begins_with("sit") or key.begins_with("knees") or key.begins_with("blend") or key.begins_with("novel") or key.begins_with("blind"):
                    if hybrid and id in ["Btunic","Bskirt","Bcloak"]:
                        await shot(tag,145 if source=="Bcloak" else 24,0,.86,1.98)
                        await shot(tag+"alt",-100 if source=="Bcloak" else 90,0,.86,1.98)
                    elif not hybrid and source in ["Btunic","Bskirt","Bcloak"]:
                        await shot(tag,142 if source=="Bcloak" else (76 if source=="Btunic" else 14),0,.86,1.98)
                    continue
                if key in ["reference","raise120","turn5"] and source in ["Bfitted","Btunic","Bcloak","Ccloak"]:
                    var rear := source.ends_with("cloak")
                    await shot(tag+"fit",165 if rear else 18,0,1.384,.545)
                if key=="rise06" and source in ["Bskirt","Btunic","Bcloak"]:
                    for angle: int in [0,90,180]:
                        await shot(tag+"at"+str(angle),angle,0,.76,1.76)
                if key=="reference" and not id.begins_with("old"):
                    await shot(tag+"full",145 if source.ends_with("cloak") else 38,0,.865,1.98)
                if source.begins_with("B") and key in ["reference","rise06","walk00","knee_up5","left5"]:
                    await shot(tag+"pair",145 if source.ends_with("cloak") else 38,0,.865,1.98)
            if player or key in ["rise06","reference","knee_up5","turn5"]:
                await shot(tag,145 if id.ends_with("cloak") else 38,0,.865,1.98)
            if player and key=="reference":
                await shot(tag+"iso",45,35,.86,1.99)
            if id.ends_with("loose") and key=="rise06":
                await shot(tag+"match",112,0,.81,1.98)
            if id=="Ccloak" and key=="turn5":
                await shot(tag+"detail",165,0,1.399,.56)
            if id=="Cfitted" and key=="rise06":
                await shot(tag+"detail",38,0,1.14+model.position.y,.75)
            if id=="Cskirt" and key=="turn5":
                await shot(tag+"detail",38,0,1.02,.65)
            if key in ["rise06","knee_up5","reference"]:
                await shot(tag+"side",94,0,.86,1.98)
            if cap and key in ["reference","head"]:
                short.hide()
                cap.hide()
                hair.show()
                await shot(tag+"start",32,0,1.63,.43)
                short.show()
                cap.show()
                hair.hide()
                await shot(tag+"short",32,0,1.63,.43)
                short.hide()
                await shot(tag+"hide",32,0,1.63,.43)
                cap.hide()
                hair.show()
                await shot(tag+"off",32,0,1.63,.43)
                hair.hide()
                cap.show()
                short.show()
                await shot(tag+"again",32,0,1.63,.43)
        model.queue_free()
        await process_frame
    var file := "heads.json" if "--heads-only" in OS.get_cmdline_user_args() else "import.json"
    FileAccess.open(target+"../"+file,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    quit()

func crowd(id: String,scene: PackedScene,row: Dictionary,model: Node3D) -> void:
    model.hide()
    camera.position=Vector3(0,0,10)
    camera.look_at(Vector3.ZERO)
    camera.size=20.
    for count: int in [10,100]:
        var group := Node3D.new()
        root.add_child(group)
        var pieces: Array[MeshInstance3D]=[]
        for i in count:
            var other := scene.instantiate() as Node3D
            group.add_child(other)
            other.position=Vector3((i%10-4.5)*1.85,floori(i/10.)*1.95-9.7,0)
            pieces.append(other.find_child("Hem" if id.ends_with("skirt") else "Cape",true,false))
        var times: Array[int]=[]
        var cost := 0
        for i in 60:
            var vals: Dictionary=row.tracks["pace%03d"%(i%48)]
            var start := Time.get_ticks_usec()
            for piece in pieces:
                for j in piece.get_blend_shape_count():
                    piece.set_blend_shape_value(j,vals[piece.mesh.get_blend_shape_name(j)])
            var submitted := Time.get_ticks_usec()-start
            await RenderingServer.frame_post_draw
            if i>=12:
                times.append(Time.get_ticks_usec()-start)
                cost+=submitted
        times.sort()
        report[id+str(count)+"_us"]=[times[23],times[45],cost/48.]
        group.queue_free()
        await process_frame
    model.show()
