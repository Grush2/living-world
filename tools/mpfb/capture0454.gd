extends "res://lod0454.gd"

func grab(tag: String,t: int) -> void:
    step453(t)
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    assert(image.get_size()==root.size)
    assert(image.save_png(lod_path+"frames/"+tag+".png")==OK)

func strip454(n: int,px: int,diag: bool=false) -> void:
    generate(n,"D")
    root.size=Vector2i(n*px,2*px)
    camera.size=3.6
    camera.basis=screen if diag else Basis.IDENTITY
    camera.position=Vector3.UP*.9+camera.basis.z*10.
    for u in units:
        u.pos=camera.basis.x*(u.index-(n-1)*.5)*1.8
        u.d=0

func set_clip(u: Dictionary,clip: String) -> void:
    u.clip=clip
    u.length=registry.clips[clip].keys.size()
    u.offset=0
    u.speed=1.

func sheet(label: String,n: int,px: int,diag: bool=false) -> void:
    strip454(n,px,diag)
    for u in units:
        if label=="profiles":
            u.suit=1
            u.crop=false
            u.main=8
            u.skin=0
            u.hair=0
        if label=="outfits":
            u.suit=u.index
            u.p="B"
        if label=="joints":
            u.suit=[1,2,3,4,0][u.index]
            set_clip(u,["down","pickup","walk","run","use"][u.index])
        if label!="equipment" and label!="individuality":
            u.cap=false
            u.gear=0
            if label!="joints":set_clip(u,"walk")
    for level in 3:
        assign_lod("ABC"[level])
        await grab(label+str(level),12 if label=="joints" else 6)

func item_snapshot() -> Dictionary:
    var snapshot: Dictionary={}
    for k: String in gear_batches:
        var batch: Dictionary=gear_batches[k]
        for j in batch.entries.size():
            var entry: Array=batch.entries[j]
            snapshot[str(entry[0].index)+entry[1]+k]=batch.mm.get_instance_transform(j)
    return snapshot

func diagnostic_keys() -> void:
    strip454(5,360,true)
    var labels:=["raise120","elbow","rise06","pickup_16","up_8"]
    for u in units:
        u.suit=u.index
        u.gear=0
    for level in 3:
        assign_lod("ABC"[level])
        for j in draws.size():
            var mm: MultiMesh=draws[j].node.multimesh
            for i in mm.instance_count:
                var u: Dictionary=table[table.keys()[j]][i]
                var idx:=extended_keys.find(labels[u.index])
                assert(idx>=0)
                mm.set_instance_custom_data(i,Color(idx,1,0,0))
        await grab("diag"+str(level),0)

func validate_levels() -> void:
    for px: int in [256,185,170,165,184,100,81,79,90,95,96,180,192,64,256]:
        var previous:=current_level
        current_level=level_for(px,previous)
        transitions.append([px,current_level])
    test(transitions.map(func(x: Array)->int:return x[1])==[0,0,0,1,1,1,1,2,2,2,1,1,0,2,0],"hysteresis")
    generate(100,"D")
    var record:=encode453()
    for tick in [0,5,12,17]:
        assign_lod("A")
        step453(tick)
        var snapshot:=item_snapshot()
        for level in [1,2,0,2,1,0]:
            var ref: WeakRef=weakref(draws[0].node)
            assign_lod("ABC"[level])
            step453(tick)
            test(ref.get_ref()==null,"release")
            test(snapshot==item_snapshot(),"attachments")
            test(record==packed,"state")
            for j in draws.size():
                var key: String=table.keys()[j]
                var mm: MultiMesh=draws[j].node.multimesh
                test(mm.mesh==surfaces[key].mesh,"shared")
                for i in mm.instance_count:
                    var u: Dictionary=table[key][i]
                    var custom:=mm.get_instance_custom_data(i)
                    var idx: int=int(custom.r)+int(tick*floorf(custom.a/4.)*.125+custom.b)%int(custom.g)
                    test(idx==slots[u.clip]+step_index(u,tick),"phase")
                    test(mm.get_instance_transform(i).is_equal_approx(u.world),"position")
                    test(roundi(fposmod(custom.a,4.)*4)==tint(u,surfaces[key].label),"tint")
    clear453()
    save_lod("switches",{"tests":check_count,"failures":statistics.failures,"steps":transitions})

func movie(series: int) -> void:
    strip454(3,360,true)
    root.size=Vector2i(1280,720)
    if series==17:
        root.msaa_3d=Viewport.MSAA_DISABLED
        generate(100,"D")
        camera.basis=screen
    if series==14:
        for u in units:
            u.p="B"
            u.suit=2
            u.gear=0
            u.skin=1
            u.hair=6
            u.main=9
            u.trim=11
            u.crop=false
            u.level=u.index
            set_clip(u,"walk")
    if series==15:
        units[0].gear=3
        units[2].gear=4
        set_clip(units[2],"bar")
    if series==16:
        units[1].cap=true
        units[2].suit=4
    var trace: Array=[]
    for tick in 120:
        var px:=160.+103.*cos(TAU*tick/60.)
        if series==17:px=64.+16.*sin(TAU*tick/60.)
        if series==14:px=320.
        if series in [15,16]:px=264.
        camera.size=1.8*720./px
        var dirty:=tick==0
        if series==15 and tick%24==0:
            units[1].gear=[0,1,2,3,0][tick/24]
            units[1].suit=tick/24
            dirty=true
        for u in units:
            if series==14:continue
            var old: int=u.get("level",0)
            var level:=level_for(px,old)
            if series in [15,16]:level=[0,1,2,1,0][tick/24]
            if series==17:level=level_for(px*[1.,1.65,3.][u.index%3],old)
            if old!=level:dirty=true
            u.level=level
        if dirty:rebuild()
        trace.append([px,units[0].level,units[1].level,units[2].level])
        await grab("%d_%03d"%[series,tick],tick)
    save_lod("trace"+str(series),trace)

func run() -> void:
    init_lod()
    root.unresizable=true
    validate_levels()
    root.size=Vector2i(1280,768)
    generate(15,"D")
    camera.basis=screen
    camera.size=6.9
    for u in units:
        u.gear=0
        u.cap=false
        u.d=0
        u.pos=screen.x*(u.index/3-2)*2.3+screen.y*(1-u.index%3)*2.3
    var labels: Array=JSON.parse_string(FileAccess.get_file_as_string(target+"../individuality_review/geometry.json")).tests
    for level in 3:
        assign_lod("ABC"[level])
        for label: String in labels:
            var idx:=extended_keys.find(label)
            assert(idx>=0)
            for draw in draws:
                var mm: MultiMesh=draw.node.multimesh
                for j in mm.instance_count:
                    var c:=mm.get_instance_custom_data(j)
                    mm.set_instance_custom_data(j,Color(idx,1,0,fposmod(c.a,4.)))
            await grab(label+"_"+str(level),0)
    root.msaa_3d=Viewport.MSAA_4X
    await sheet("profiles",3,320)
    await sheet("outfits",5,300,true)
    await sheet("equipment",5,300)
    await sheet("individuality",5,300,true)
    await sheet("joints",5,384)
    await diagnostic_keys()
    for px in [64,128,256]:await sheet("scale"+str(px),5,px,true)
    root.size=Vector2i(1280,1280)
    generate(500,"D")
    assign_lod("D")
    await grab("crowd",10)
    for series in range(13,18):
        await movie(series)
        print(series)
    clear453()
    quit()
