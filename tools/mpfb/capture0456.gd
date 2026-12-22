extends "res://lod0456.gd"

func strip6(n: int,pixels: int,mode6: String) -> void:
    generate(n,"D")
    root.size=Vector2i(n*pixels,pixels*2)
    camera.basis=screen if mode6 in ["outfits","hair"] else Basis.IDENTITY
    camera.position=Vector3.UP*.9+camera.basis.z*10.
    camera.size=3.6
    for u in units:
        u.level=0
        u.pos=camera.basis.x*(u.index-(n-1)*.5)*1.8
        u.d=0
        if mode6 not in ["equipment","individuality"]:
            u.gear=0
            u.cap=false
            u.clip="walk"
            u.offset=0
            u.speed=1.
        match mode6:
            "profiles":
                u.suit=1
                u.main=8
                u.skin=0
                u.hair=0
                u.crop=false
            "outfits":
                u.p="B"
                u.suit=u.index
            "hair":
                u.p="B"
                u.crop=true
                u.suit=1
                u.skin=2
                u.hair=5
            "defect":
                u.p="A"
                u.crop=false
                u.suit=[4,2,3][u.index]
                u.clip=["walk","pickup","crouch"][u.index]
            "individuality":
                u.suit=u.index%5
            "equipment":
                u.suit=1
            "scale":
                u.p="B"
                u.crop=false
                u.suit=1
        u.length=registry.clips[u.clip].keys.size()
    stored.assign(units)
    active_count=n
    start_groups()

func snap6(name: String,t: int) -> void:
    render455(t)
    await RenderingServer.frame_post_draw
    var im:=root.get_texture().get_image()
    assert(im.get_size()==root.size)
    assert(im.save_png(frames455+name+".png")==OK)

func stills6() -> void:
    for label: String in ["profiles","outfits","equipment","individuality","defect","hair","scale"]:
        var n: int={"profiles":3,"outfits":5,"equipment":8,"individuality":8,"defect":3,"hair":1,"scale":1}[label]
        strip6(n,mini(440,1760/n),label)
        for level in 4:
            all_level(level)
            if label=="scale":
                root.size=Vector2i(400,400)
                for h in [256,128,64,32,24,16,8,4]:
                    camera.size=1.8*400./h
                    await snap6("scale%d_%d"%[level,h],6)
            elif label=="hair":
                root.size=Vector2i(500,500)
                camera.position=Vector3.UP*1.63+camera.basis.z*10.
                camera.size=.54
                await snap6("hair%d"%level,6)
                for b: Dictionary in pool.values():b.node.visible=b.base.begins_with("Hair")
                await snap6("only%d"%level,6)
                for b: Dictionary in pool.values():b.node.visible=not b.base.begins_with("Hair")
                await snap6("bald%d"%level,6)
            else:
                await snap6(label+str(level),6)
                if label=="defect":await snap6("fold"+str(level),16)

func clips6() -> void:
    var thresholds: Array=[]
    for series in range(13,17):
        root.size=Vector2i(1280,720)
        if series==14 or series==15:
            strip6(5,210,"equipment")
            root.size=Vector2i(1280,720)
            camera.size=5.45
            if series==14:
                for u in stored:
                    u.pos.x*=.48
                    u.world.origin.x=u.pos.x
                    refresh455(u.index,true)
                flush455()
        else:setup6(32 if series==16 else 36,"G" if series==16 else "B")
        var level:=3
        for t in 144:
            if series==14:
                var px:=lerpf(40.,12.,float(t)/35.) if t<36 else (26.+3.*sin(t*.72) if t<72 else (lerpf(16.,58.,(t-72.)/35.) if t<108 else float([256,12,128,14,64,18][(t-108)/6])))
                camera.size=1.8*720./px
                level=level_for(px,level)
                all_level(level)
                thresholds.append([t,px,level])
            if series==15:
                if t%24==0:
                    all_level([0,3,3,3,2,0][t/24])
                    for u in stored:
                        if u.index!=4:
                            u.gear=[u.index,(u.index+2)%4,0,5,u.index,u.index][t/24]
                            refresh455(u.index,true)
                    flush455()
            if series==16:
                if t>0 and t%36==0:event6("G")
                camera.position=Vector3.UP*.88+look*(cols*4+10.)+screen.x*(span*cols*3.*(event455%2)+.55*sin(t*TAU/36.))
            await snap6("%d_%03d"%[series,t],t)
    save_lod("thresholds",thresholds)

func capture_stress6() -> void:
    root.size=Vector2i(1280,1280)
    setup6(10000,"H")
    var begin:=Time.get_ticks_usec()
    for i in 30:
        render455(i)
        await RenderingServer.frame_post_draw
    begin=Time.get_ticks_usec()
    var next:=begin
    var event:=begin
    var times: Array=[]
    var imgs: Array[Image]=[]
    var last:=begin
    while last-begin<5000000:
        if last>=event:
            event6("H")
            event+=500000
        render455(int((last-begin)*.000024))
        await RenderingServer.frame_post_draw
        var now:=Time.get_ticks_usec()
        if now>=next:
            imgs.append(root.get_texture().get_image())
            times.append([(now-begin)*.000001,(now-last)*.001])
            next+=41667
        last=now
    save_lod("times",times)
    for i in imgs.size():imgs[i].save_png(frames455+"17_%03d.png"%i)

func run() -> void:
    init456()
    await stills6()
    await clips6()
    await capture_stress6()
    quit()
