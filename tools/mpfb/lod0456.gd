extends "res://bulk0455.gd"

var tiny_ball:=SphereMesh.new()
var ready456:=false
var maps456: Dictionary={}
var load456:=0
var rows456: FileAccess
var events456: Array=[]
var band456: Array[int]=[0,1,2,3]

func init456() -> void:
    tech=target+"../final_review/technical/"
    frames455=tech+"../intermediate/"
    init455()
    lod_path=tech
    for key: String in lookup:
        var reduced:=compact(key,3)
        lookup[key].append(reduced)
        var s: Dictionary=surfaces[reduced]
        lengths455[s.mesh]=s.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
        maps456[key]=[s.label,lengths455[s.mesh],s.bytes]
    tiny_ball.height=.10
    tiny_ball.radius=.05
    tiny_ball.radial_segments=5
    tiny_ball.rings=2
    lengths455[tiny_ball]=tiny_ball.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    ready456=true
    load456=Time.get_ticks_msec()-start_ms
    print("INIT ",load456," ",Engine.max_fps," ",DisplayServer.window_get_vsync_mode()," ",root.size)
    save_lod("parts",{"maps":maps456,"load_ms":load456,"ball":lengths455[tiny_ball]})

func level_for(px: float,previous: int) -> int:
    if px<24. or (previous==3 and px<32.):return 3
    return super.level_for(px,2 if previous==3 else previous)

func appearance455(u: Dictionary) -> Dictionary:
    if not ready456:return super.appearance455(u)
    var model: String=u.p+SUITS[u.suit]
    var key:=model+str(int(u.cap))+str(int(u.crop))+str(u.gear)+str(u.band)
    if variant_cache.has(key):return variant_cache[key]
    var specs: Dictionary={}
    for label: String in catalogue[model]:
        var base: String=catalogue[model][label]
        if label=="Hair":
            if u.cap:base=variants[u.p]
            elif u.crop:base=variants.crop
        specs[base+str(u.band)]=[base,u.band,""]
    for i in 2:
        var kind: String=GEAR[u.gear][i]
        if kind!="":specs[kind+str(u.band)]=[kind,u.band,"r" if i==0 else "l"]
    variant_cache[key]=specs
    return specs

func bind455(b: Dictionary) -> void:
    super.bind455(b)
    if not ready456:return
    if b.base=="orb" and cohort[b.band]==3:b.mm.mesh=tiny_ball
    b.node.visible=b.owners.size()>0 and not (b.base.begins_with("Cord") and cohort[b.band]==3)

func filter456() -> void:
    for key: String in pool:
        if key.begins_with("Cord") and cohort[pool[key].band]==3:pool[key].node.visible=false

func flush455() -> void:
    super.flush455()
    filter456()

func start_groups() -> void:
    cohort=band456.duplicate()
    membership.resize(count)
    for u in stored:
        u.band=u.level
        u.world=Transform3D(Basis(Vector3.UP,u.d*PI*.5),u.pos+Vector3.UP*.009)
        membership[u.index]={}
        if u.index<active_count:refresh455(u.index,true)
    flush455()

func setup6(n: int,c: String) -> void:
    camera.basis=screen
    generate(n,"D")
    stored.assign(units)
    active_count=n/2 if c=="G" and n>1 else n
    camera.size=span*cols*1.03
    event455=0
    for u in stored:
        u.level=2 if c in ["A","E"] else (u.index%4 if c=="C" else 3)
        if c=="D":
            u.d=(u.d+1)%4
            u.skin=(u.skin+2)%5
            u.suit=(u.suit+2)%5
        if u.index>=active_count:u.pos+=screen.x*span*cols*3.
    start_groups()

func all_level(level: int) -> void:
    for i in 4:cohort[i]=level
    for b: Dictionary in pool.values():bind455(b)

func event6(c: String) -> void:
    event455+=1
    match c:
        "E":all_level(3 if event455%2 else 2)
        "G":
            if count==1:return
            camera.position=Vector3.UP*.88+look*(cols*4+10.)+screen.x*span*cols*3.*(event455%2)
            change_groups(PackedInt32Array(),"L")
            filter456()
        "H","F":
            var many: bool=c=="F" and event455%2==0
            var amount: int=count if many else (maxi(count/100,1) if c=="H" else 1)
            for i in amount:
                var id: int=(event455*137+i)%count
                var u: Dictionary=stored[id]
                u.skin=(u.skin+1)%5
                u.suit=(u.suit+1)%5
                if u.gear!=4:u.gear=3 if u.gear==0 else 0
                if not many:refresh455(id,true)
            if many:
                change_groups(PackedInt32Array(),"I100")
                filter456()
            else:flush455()
            if c=="H":camera.size=span*cols*(1.08+.05*cos(event455*.33))

func inventory6() -> Dictionary:
    var info:=info455()
    for b: Dictionary in pool.values():
        if not b.node.visible:info.tris-=lengths455[b.mm.mesh]*b.owners.size()
    return info

func trial6(n: int,c: String,rep: int,warmup: float,duration: float) -> void:
    var t0:=Time.get_ticks_usec()
    setup6(n,c)
    var prep: float=(Time.get_ticks_usec()-t0)*.001
    var initial:=inventory6()
    var epoch:=Time.get_ticks_usec()
    var measured:=false
    var wall:=0.
    var step:=0
    var frame_count:=0
    var trace:=PackedFloat64Array()
    trace.resize(10*int(duration*300+500))
    var now:=epoch
    var next:=epoch
    var periodic:=c in ["E","F","G","H"]
    var elapsed:=0.
    var mark:=0
    print("START ",c," ",n," ",rep)
    while true:
        var prev:=now
        var begin:=Time.get_ticks_usec()
        var action:=0
        if periodic and now>=next:
            event6(c)
            next=now+500000
            action=event455
        var split:=Time.get_ticks_usec()
        render455(int((split-t0)*.000024))
        var end:=Time.get_ticks_usec()
        await RenderingServer.frame_post_draw
        now=Time.get_ticks_usec()
        elapsed=(now-epoch)*.000001
        if not measured:
            if elapsed>=warmup:
                measured=true
                epoch=now
                next=now
                wall=Time.get_unix_time_from_system()
            continue
        if step+10>trace.size():trace.resize(trace.size()*2)
        trace[step]=(now-prev)*.001
        trace[step+1]=(end-begin)*.001
        trace[step+2]=RenderingServer.viewport_get_measured_render_time_gpu(vp)
        trace[step+3]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
        trace[step+4]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
        trace[step+5]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
        trace[step+6]=(split-begin)*.001 if action else 0.
        trace[step+7]=action
        trace[step+8]=pool.size()
        trace[step+9]=cohort[2] if c=="E" else -1
        step+=10
        frame_count+=1
        if elapsed>=mark+60:
            mark+=60
            print("TIME ",mark," ",frame_count)
        if elapsed>=duration:break
    assert(root.size==Vector2i(1280,1280))
    var file:=tag455+c+str(n)+"_"+str(rep)+".bin"
    FileAccess.open(tech+file,FileAccess.WRITE).store_buffer(trace.slice(0,step).to_byte_array())
    var row: Dictionary={"n":n,"case":c,"rep":rep,"visible":active_count,"warm":warmup,"seconds":elapsed,"begin":wall,"trace":file,"load":load456,"setup":prep,"initial":initial,"final":inventory6()}
    rows456.store_line(JSON.stringify(row))
    rows456.flush()
    print("DONE ",c," ",n," ",frame_count," ",frame_count/elapsed)

func run() -> void:
    init456()
    await process_frame
    rows456=FileAccess.open(tech+tag455+".jsonl",FileAccess.WRITE)
    match tag455:
        "long":await trial6(10000,"H",0,20.,600.)
        "series":
            for rep in 3:
                for n: int in [1,10,100,500,1000,2000,5000,10000]:
                    for c: String in ("ABCDEFGH" if rep!=1 else "HGFEDCBA"):
                        await trial6(n,c,rep,.4,1.6)
        _:
            await trial6(10000,"B",0,.4,1.6)
            await trial6(10000,"H",0,.4,1.6)
    quit()
