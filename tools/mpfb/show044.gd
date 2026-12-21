extends "res://batch044.gd"

func save_frame(label: String) -> void:
    await RenderingServer.frame_post_draw
    assert(root.get_texture().get_image().save_png(target+label+".png")==OK)

func strip(clip: String, prefix: String, index: int) -> int:
    configure(4,"phase")
    camera.size=span
    for u in units:
        u.pos=screen.x*span*(u.index-1.5)
        u.clip=clip
        u.length=registry.clips[clip].keys.size()
        u.offset=0
    var a := actor("Bfitted")
    a.node.position+=units[0].pos
    batches("B",[units[1]])
    batches("C",[units[2]])
    version="D"
    var saved := units
    units=[units[3]]
    populate()
    units=saved
    for i in units[0].length:
        sample(a,clip,i)
        show_handles(a,clip,i)
        advance_frame(i)
        await save_frame("%s%04d"%[prefix,index])
        index+=1
    a.node.free()
    for item: MeshInstance3D in objects.values():item.hide()
    clear_lab()
    return index

func run() -> void:
    initialize_lab()
    root.size=Vector2i(1280,320)
    await process_frame
    high=true
    var index := 0
    for clip: String in ["idle","idleTowalk","walk","walkTorun","run","runTowalk","walkToidle","crouch"]:
        index=await strip(clip,"anim",index)
    index=0
    for clip: String in ["use","bar","pickup"]:
        index=await strip(clip,"item",index)
    high=false
    root.size=Vector2i(1280,1280)
    await process_frame
    version="C"
    for n: int in [100,1000,10000]:
        configure(n,"crowd")
        populate()
        var origin := camera.position
        for t in (72 if n==100 else 1):
            camera.position=origin+screen.x*.34*sin(TAU*t/72.)
            advance_frame(t)
            await save_frame("crowd%04d"%t if n==100 else "grid"+str(n))
        clear_lab()
    configure(6,"crowd")
    for u in units:
        u.id=MODELS[u.index]
        u.d=0
        u.clip="walk"
        u.offset=6
        u.length=25
    version="B"
    populate()
    advance_frame(0)
    await save_frame("profiles")
    clear_lab()
    version="D"
    configure(36,"lod")
    populate()
    for t in 96:
        advance_frame(t)
        await save_frame("lod%04d"%t)
    clear_lab()
    version="C"
    configure(2,"phase")
    units[1].pos=units[0].pos+Vector3(.32,0.,.21)
    units[1].id="Ccloak"
    camera.position+=units[0].pos
    camera.size=span
    populate()
    advance_frame(4)
    await save_frame("overlap")
    quit()
