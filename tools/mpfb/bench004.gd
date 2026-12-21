extends "res://library004.gd"

func run() -> void:
    setup()
    root.size=Vector2i(1280,1280)
    camera.position=Vector3(0,0,9)
    var vp := root.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(vp,true)
    var rows := {}
    for count: int in [1,10,100,500,1000]:
        if count>100 and "--hands" in OS.get_cmdline_user_args() and not "--large" in OS.get_cmdline_user_args():
            break
        var cols := ceili(sqrt(count))
        camera.size=cols*2.
        var modes := ["sync","phase","mixed","blend","panel","vat"]
        if "--large" in OS.get_cmdline_user_args():
            modes=["phase"] if count>100 else ["sync","phase","blend","vat","profiles"]
        for mode: String in modes:
            var crowd: Array[Dictionary]=[]
            for j in count:
                var id: String=["Afitted","Btunic","Ccloak"][j%3] if mode=="profiles" else ("Bskirt" if mode in ["panel","vat"] else "Bfitted")
                var a := actor(id)
                a.node.position+=Vector3(2.*(j%cols)-cols+1,2.*floori(j/float(cols))-cols+.12,0)
                if mode=="panel":
                    (a.node.find_child("Hem",true,false) as MeshInstance3D).material_override=plain
                    a.vat=null
                a.player.play(["walk","run","idle"][j%3] if mode=="mixed" else "walk")
                if mode!="sync":
                    a.player.seek((j%24)/24.*a.player.current_animation_length,true)
                crowd.append(a)
            var samples: Array=[]
            for i in 20:
                var begin := Time.get_ticks_usec()
                for a: Dictionary in crowd:
                    var player: AnimationPlayer=a.player
                    if mode=="blend" and i==4:
                        player.play("run",.8)
                    player.advance(1./24.)
                    var k := String(player.current_animation)
                    var idx := roundi(player.current_animation_position*24.)
                    var key: String=registry.clips[k].keys[idx]
                    if a.vat:
                        a.vat.set_shader_parameter("sample_row",a.row.samples[key])
                    for s: Array in a.shapes:
                        s[0].set_blend_shape_value(s[1],a.profile.channels[key][s[2]])
                var submit := Time.get_ticks_usec()-begin
                await RenderingServer.frame_post_draw
                if i>=4:
                    samples.append([(Time.get_ticks_usec()-begin)/1000.,submit/1000.,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp)])
            rows[mode+str(count)]={"samples":samples,"static":OS.get_static_memory_usage(),"gpu":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
            FileAccess.open(target+"../cost.json",FileAccess.WRITE).store_string(JSON.stringify(rows))
            print(count,mode)
            for a: Dictionary in crowd:
                a.node.free()
            await process_frame
    quit()
