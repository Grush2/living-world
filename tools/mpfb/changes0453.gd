extends "res://validate0453.gd"

# Recreate the presentation from the compact snapshot without any node references.
func restore453(data453: PackedByteArray) -> void:
    assert(data453.size()%36==0)
    generate(data453.size()/36,"A")
    for u in units:
        var at: int=u.index*36
        u.p="ABC"[data453[at]]
        u.suit=data453[at+1]
        u.skin=data453[at+2]
        u.hair=data453[at+3]
        u.main=data453[at+4]
        u.trim=data453[at+5]
        u.crop=bool(data453[at+6])
        u.cap=bool(data453[at+7])
        var pair: Array=[]
        for i in [8,9]:
            var n:=data453[at+i]
            pair.append("" if n==0 else ITEMS.keys()[n-1])
        u.gear=GEAR.find(pair)
        assert(u.gear>=0 and int(u.gear==4)==data453[at+11])
        u.clip=CLIPS[data453[at+10]]
        u.length=registry.clips[u.clip].keys.size()
        u.pos=Vector3(data453.decode_float(at+12),data453.decode_float(at+16),data453.decode_float(at+20))
        u.d=roundi(data453.decode_float(at+24)*2/PI)
        u.offset=int(data453.decode_float(at+28))
        u.speed=data453.decode_float(at+32)
    rebuild()

func run() -> void:
    prepare453()
    var costs: Array=[]
    for n: int in [100,500,1000]:
        generate(n,"D")
        rebuild()
        step453(9)
        await RenderingServer.frame_post_draw
        var before:=root.get_texture().get_image()
        var raw:=packed.duplicate()
        restore453(raw)
        step453(9)
        await RenderingServer.frame_post_draw
        test(raw==packed,"round trip")
        test(before.get_data()==root.get_texture().get_image().get_data(),"pixels after restore")
        for trial in 6:
            for field in ["none","skin","suit","gear"]:
                var start:=Time.get_ticks_usec()
                for u in units:
                    if u.index%10:continue
                    match field:
                        "skin":u.skin=(u.skin+1)%5
                        "suit":u.suit=(u.suit+1)%5
                        "gear":u.gear=0 if u.gear else 3
                var changed:=Time.get_ticks_usec()
                rebuild()
                var end:=Time.get_ticks_usec()
                step453(10+trial)
                await RenderingServer.frame_post_draw
                costs.append([n,field,trial,(changed-start)*.001,(end-changed)*.001])
    clear453()
    save453("changes",{"tests":check_count,"failures":statistics.failures,"timing":costs})
    quit()
