extends "res://garment_view.gd"

# Shared static body, independent animated panels. Same cameras and materials.
func run() -> void:
    root.size=Vector2i(1280,1280)
    root.msaa_3d=Viewport.MSAA_4X
    root.add_child(camera)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.position=Vector3(0,0,8)
    camera.look_at(Vector3.ZERO)
    var vp := root.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(vp,true)
    var results := {}
    var shader := Shader.new()
    shader.code=LIGHT
    var plain := ShaderMaterial.new()
    plain.shader=shader
    plain.set_shader_parameter("style",.5)
    for count: int in [1,10,100,500,1000]:
        var cols := ceili(sqrt(count))
        camera.size=cols*2.
        for mode: String in ["cache","old","off"]:
            var old := mode=="old"
            var animated := mode=="cache"
            var row: Dictionary=data("../MPFB-003.5/B" if old else "B").models.Bskirt
            var scene := load("res://oldBskirt.glb" if old else "res://Bskirt.glb") as PackedScene
            var model := scene.instantiate()
            var group := Node3D.new()
            root.add_child(group)
            var panels: Array[MeshInstance3D]=[]
            var materials: Array[ShaderMaterial]=[]
            var base := cache_material("Bskirt",row) if animated else plain
            var transforms: Array[Transform3D]=[]
            for i in count:
                transforms.append(Transform3D(Basis.IDENTITY,Vector3(2.*(i%cols)-cols+1,2.*floori(i/float(cols))-cols+.12,0)))
            for part: MeshInstance3D in model.find_children("*","MeshInstance3D"):
                if part.name==&"Hem":
                    for i in count:
                        var panel := MeshInstance3D.new()
                        panel.mesh=part.mesh
                        panel.transform=transforms[i]
                        panel.material_override=base.duplicate() if animated else plain
                        group.add_child(panel)
                        panels.append(panel)
                        materials.append(panel.material_override)
                else:
                    var node := MultiMeshInstance3D.new()
                    var batch := MultiMesh.new()
                    batch.transform_format=MultiMesh.TRANSFORM_3D
                    batch.mesh=part.mesh
                    batch.instance_count=count
                    node.multimesh=batch
                    node.material_override=plain
                    for i in count:
                        batch.set_instance_transform(i,transforms[i])
                    group.add_child(node)
            model.free()
            var samples: Array=[]
            var total := 16 if count>=500 else 40
            for i in total:
                var t := Time.get_ticks_usec()
                for j in panels.size():
                    var code := "pace%03d"%((i+j)%48)
                    if old:
                        var panel := panels[j]
                        for index in panel.get_blend_shape_count():
                            panel.set_blend_shape_value(index,row.tracks[code][panel.mesh.get_blend_shape_name(index)])
                    elif animated:
                        materials[j].set_shader_parameter("sample_row",row.samples[code])
                var submit := Time.get_ticks_usec()-t
                await RenderingServer.frame_post_draw
                if i>=4:
                    samples.append([(Time.get_ticks_usec()-t)/1000.,submit/1000.,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp)])
            results[mode+str(count)]={"samples_ms":samples,"static":OS.get_static_memory_usage(),"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
            FileAccess.open(target+"../bench.json",FileAccess.WRITE).store_string(JSON.stringify(results))
            if count==1000:
                assert(root.get_texture().get_image().save_png(target+mode+"_crowd.png")==OK)
            print(mode,count)
            group.queue_free()
            await process_frame
    quit()
