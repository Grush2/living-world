extends "res://identity0453.gd"

func shot453(tag: String,t: int) -> void:
    if tag.begins_with("15_"):root.size=Vector2i(1600,520)
    step453(t)
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    assert(image.save_png(out_dir+"frames/"+tag+".png")==OK)

func strip(n: int, scenario: String="A") -> void:
    generate(n,scenario)
    root.size=Vector2i(320*n,520)
    camera.position=Vector3.UP*.9+Vector3.BACK*10.
    camera.look_at(Vector3.UP*.9)
    camera.size=2.2
    for u in units:
        u.pos=Vector3.RIGHT*(u.index-(n-1)*.5)*camera.size*320/520
        u.d=.24
        if scenario!="D":
            u.offset=0
            u.clip="idle"
            u.length=registry.clips.idle.keys.size()

func run() -> void:
    prepare453()
    root.msaa_3d=Viewport.MSAA_4X
    root.unresizable=true
    strip(3)
    for u in units:u.p="ABC"[u.index]
    rebuild()
    await shot453("profiles",0)
    strip(5)
    for u in units:u.skin=u.index
    rebuild()
    await shot453("skin",0)
    strip(4)
    camera.position.y=1.61
    camera.size=.85
    for u in units:
        u.pos.x*=.85/2.2
        u.hair=[0,5,6,7][u.index]
    rebuild()
    await shot453("hair",0)
    for u in units:
        u.crop=u.index>0
        u.hair=0
    rebuild()
    await shot453("styles",0)
    units[2].cap=true
    rebuild()
    await shot453("headwear",0)
    units[2].cap=false
    rebuild()
    await shot453("restore",0)
    strip(5)
    for u in units:
        u.main=u.index+8
        u.trim=12-u.index
    rebuild()
    await shot453("cloth",0)
    for p: String in ["A","B","C"]:
        for u in units:
            u.p=p
            u.suit=u.index
        rebuild()
        await shot453("suits"+p,0)
    strip(5,"D")
    for u in units:u.pos.x*=1.24
    camera.size*=1.24
    rebuild()
    await shot453("equipment",9)
    strip(5,"D")
    rebuild()
    await shot453("diverse",3)
    await shot453("diverse2",18)
    strip(3)
    rebuild()
    await shot453("base",0)
    for field in ["skin","hair","main","trim"]:
        units[1][field]={"skin":2,"hair":7,"main":9,"trim":10}[field]
        rebuild()
        await shot453(field+"test",0)
        units[1][field]=0
    for u in units:
        u.clip="walk"
        u.length=registry.clips.walk.keys.size()
        u.offset=(17*u.index)%u.length
        u.d=0.
    rebuild()
    for i in 25:await shot453("phase%02d"%i,i)
    for px: int in [64,128,256]:
        strip(5,"B")
        root.size=Vector2i(px*5,px*2)
        camera.size=3.6
        for u in units:
            u.pos.x=(u.index-2)*1.8
            u.suit=u.index
            u.p="ABC"[u.index%3]
        rebuild()
        await shot453("scale"+str(px),0)
    for series: int in [13,14,15,16]:
        if series==16:
            root.msaa_3d=Viewport.MSAA_DISABLED
            root.size=Vector2i(1280,1280)
            camera.basis=screen
            for n: int in [100,500,1000]:
                generate(n,"D")
                rebuild()
                await shot453("crowd"+str(n),7)
            generate(100,"D")
        else:
            strip(5,"D")
            if series>13:
                for u in units:
                    u.clip="walk"
                    u.length=registry.clips.walk.keys.size()
                    u.offset%=u.length
                    u.gear=0
                    u.cap=false
                units[1].crop=false
        rebuild()
        for i in 120:
            if i%24==0 and series in [14,15]:
                var j:=i/24
                var hero: Dictionary=units[1]
                if series==14:
                    hero.skin=j
                    hero.hair=[0,5,6,7,6][j]
                    hero.crop=j>=2
                    hero.cap=j==3
                    hero.main=j+8
                else:
                    hero.suit=j
                    hero.gear=[0,1,2,3,0][j]
                rebuild()
            await shot453("%d_%03d"%[series,i],i)
        print("Captured ",series)
    clear453()
    quit()
