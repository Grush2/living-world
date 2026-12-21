extends "res://identity0453.gd"

func save453(file: String, data453: Variant) -> void:
    FileAccess.open(out_dir+file+".json",FileAccess.WRITE).store_string(JSON.stringify(data453))

func budget() -> Dictionary:
    var tex: Dictionary={palette.get_rid():palette}
    var amount:=0
    var mem:=0
    var geo:=0
    var mats: Dictionary={}
    for key: String in table:
        var s: Dictionary=surfaces[key]
        for x: Texture2D in s.inputs:tex[x.get_rid()]=x
        geo+=s.bytes
        mats[s.mat.get_rid()]=true
        amount+=table[key].size()*64
    for kind: String in gear_batches:
        amount+=gear_batches[kind].entries.size()*48
        geo+=var_to_bytes(meshes[kind].surface_get_arrays(0)).size()
        mats[meshes[kind].surface_get_material(0).get_rid()]=true
    for x: Texture2D in tex.values():mem+=x.get_image().get_data_size()
    return {"textures":tex.size(),"texture_bytes":mem,"array_bytes":geo,"materials":mats.size(),"groups":group.get_child_count(),"meshes":table.size()+gear_batches.size(),"buffer":amount,"state":packed.size()}

func verify453() -> void:
    generate(100,"D")
    var original:=encode453()
    generate(100,"D")
    test(original==encode453() and original.size()==3600,"seed and record")
    generate(100,"A")
    rebuild()
    var same:=budget()
    var node_ref: WeakRef=weakref(group.get_child(0))
    var mm_ref: WeakRef=weakref(draws[0].node.multimesh)
    generate(100,"B")
    rebuild()
    test(not node_ref.get_ref() and not mm_ref.get_ref(),"released batches")
    test(same==budget(),"colors reuse")
    for id: String in catalogue:
        var a:=actor(id)
        for node: MeshInstance3D in a.node.find_children("*","MeshInstance3D"):
            var s: Dictionary=surfaces[catalogue[id][String(node.name)]]
            test(node.mesh.surface_get_arrays(0)[0]==s.mesh.surface_get_arrays(0)[0],id+" base")
            if node.get_blend_shape_count():
                test(s.mat.shader==correction_shader and s.mat.get_shader_parameter("channels")==node.get_blend_shape_count(),id+" corrections")
                var factors: Image=s.mat.get_shader_parameter("factors").get_image()
                for j in node.get_blend_shape_count():
                    var channel: StringName=node.mesh.get_blend_shape_name(j)
                    for i in capacity:
                        test(absf(factors.get_pixel(j,i).r-a.profile.channels[extended_keys[i]][channel])<.00001,id+" coefficient")
            if node.name in [&"Hem",&"Cape"]:
                test(not s.mat.shader.code.contains("mat4 pose") and s.mat.get_shader_parameter("cache")==a.vat.get_shader_parameter("surface_cache"),id+" VAT")
                var map: Image=s.mat.get_shader_parameter("mapping").get_image()
                for i in capacity:test(map.get_pixel(i,0).r==a.row.samples[extended_keys[i]],id+" VAT row")
        a.node.free()
    generate(24,"D")
    rebuild()
    var refs: Dictionary={}
    for u in units:
        if not refs.has(u.id):
            refs[u.id]=actor(u.id)
            refs[u.id].node.hide()
    for t in 24:
        step453(t)
        var seen: Dictionary={}
        for k: String in gear_batches:
            var b: Dictionary=gear_batches[k]
            for j in b.entries.size():
                var u: Dictionary=b.entries[j][0]
                var side: String=b.entries[j][1]
                var a: Dictionary=refs[u.id]
                sample(a,u.clip,step_index(u,t))
                a.rig.force_update_all_bone_transforms()
                var actual: Transform3D=b.mm.get_instance_transform(j)
                var goal: Transform3D=u.world*contact(a,side,ITEMS[k][0])
                if u.gear==4:
                    var support: Vector3=u.world*contact(a,"l","bar").origin
                    var sec:=mount_from_palette("r",k,slots.bar,true).affine_inverse()*mount_from_palette("l",k,slots.bar,true).origin
                    var diff: Vector3=support-goal.origin
                    goal.basis=Basis(Quaternion((goal.basis*sec).normalized(),diff.normalized()))*goal.basis
                    goal*=Transform3D(Basis(Quaternion(Vector3.UP,sec.normalized())),sec*.5)
                    test((actual*(Vector3.UP*(sec.length()*.5))).distance_to(support)<=POSITION_LIMIT,"support")
                else:goal*=local_item(k)
                measure(actual,goal,u.id+k)
                seen[u.index]=seen.get(u.index,0)+1
        for u in units:test(seen.get(u.index,0)==2-GEAR[u.gear].count(""),"item count")
    for a: Dictionary in refs.values():a.node.free()
    var snapshot:=packed.duplicate()
    var first: Dictionary=units[0]
    var before:=step_index(first,13)
    for change in [{"skin":2},{"suit":3},{"gear":3},{"cap":true},{"gear":0},{"cap":false}]:
        first.merge(change,true)
        rebuild()
        step453(13)
        test(snapshot.slice(36)==packed.slice(36) and snapshot.slice(10,36)==packed.slice(10,36),"independence")
        test(step_index(first,13)==before and step_index(first,14)!=before,"continuous clock")
        test((gear_batches.get("axe",{}).get("entries",[]) as Array).size()==(4 if first.gear==3 else 3),"swap count")
        for j in draws.size():
            var key: String=table.keys()[j]
            var mm: MultiMesh=draws[j].node.multimesh
            for i in mm.instance_count:
                var u: Dictionary=table[key][i]
                var c:=mm.get_instance_custom_data(i)
                test(c.r==slots[u.clip] and c.b==u.offset and c.g==u.length and floorf(c.a/4.)==u.speed*8 and roundi(fposmod(c.a,4.)*4)==tint(u,surfaces[key].label),"clock and color")
                test(mm.get_instance_transform(i).is_equal_approx(u.world),"world")
    clear453()
    test(group.get_child_count()==0,"clean")
    statistics.total=check_count
    save453("tests",statistics)
    print("tests ",check_count," failures ",statistics.failures.size(),statistics.failures.slice(0,5))

func vary() -> void:
    for u in units:
        if u.index%10:continue
        u.main=8+(u.main-7)%5
        u.skin=(u.skin+1)%5
        u.suit=(u.suit+1)%5
        u.gear=0 if u.gear else 3
    rebuild()

func benchmark453() -> void:
    var records: Array=[]
    for n: int in [1,100,500,1000]:
        for trial in 3:
            for scenario: String in (["A","B","C","D","E"] if trial!=1 else ["E","D","C","B","A"]):
                var start:=Time.get_ticks_usec()
                generate(n,scenario)
                rebuild()
                var prep: float=(Time.get_ticks_usec()-start)*.001
                var info:=budget()
                var epoch:=Time.get_unix_time_from_system()
                var frames: Array=[]
                var update_ms: Array=[]
                var previous:=Time.get_ticks_usec()
                for t in 108:
                    if scenario=="E" and t>=18 and (t-18)%15==0:
                        var began:=Time.get_ticks_usec()
                        vary()
                        update_ms.append((Time.get_ticks_usec()-began)*.001)
                    var cpu:=Time.get_ticks_usec()
                    step453(t)
                    var us:=Time.get_ticks_usec()-cpu
                    await RenderingServer.frame_post_draw
                    var now:=Time.get_ticks_usec()
                    if t>=18:frames.append([(now-previous)*.001,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp),us*.001])
                    previous=now
                info.merge({"begin":epoch,"end":Time.get_unix_time_from_system(),"n":n,"case":scenario,"trial":trial,"prep":prep,"frames":frames,"updates":update_ms,"draw":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"static":OS.get_static_memory_usage()})
                records.append(info)
                print(scenario,n," ",trial)
            save453("bench453",records)
    clear453()

func run() -> void:
    prepare453()
    save453("init453",notes)
    verify453()
    if OS.get_cmdline_user_args().has("bench"):await benchmark453()
    quit()
