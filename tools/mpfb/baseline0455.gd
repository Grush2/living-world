extends "res://lod0454.gd"

var tech:=target+"../performance_review/technical/"
var tag455: String
var active_count:=0
var stored: Array[Dictionary]=[]
var update_ms:=0.
var detect_ms:=0.
var touched:=0
var current_px:=112.
var event455:=0
var output455: FileAccess
var costs: Dictionary={}
var profile_upload:=0.
var profile_write:=0
var profile_anim:=0.
var profile_gear:=0.

func save_lod(label: String,value: Variant) -> void:
    FileAccess.open(tech+tag455+label+".json",FileAccess.WRITE).store_string(JSON.stringify(value))

func load_head(id: String,label: String) -> String:
    out_dir=target+"../performance_review/"
    return super.load_head(id,label)

func boot() -> void:
    tag455=OS.get_cmdline_user_args()[0]
    lod_path=target+"../lod_review/technical/"
    init_lod()
    assert(surfaces.size()==58)
    out_dir=tech
    root.borderless=true
    root.size=Vector2i(1280,1280)
    print("READY ",tag455)

func profile_old() -> void:
    generate(1000,"D")
    assign_lod("D")
    for action in ["phase","matrix","mount","transform","colors","clothes","gear","lod","buffers","rebuild","step"]:
        var timings: Array=[]
        for t in 9:
            var begin:=Time.get_ticks_usec()
            match action:
                "rebuild":rebuild()
                "step":step453(t)
                "buffers":
                    for draw in draws:
                        var mm: MultiMesh=draw.node.multimesh
                        mm.buffer=mm.buffer
                "transform":
                    for batch: Dictionary in gear_batches.values():
                        for j in batch.entries.size():
                            batch.mm.set_instance_transform(j,batch.entries[j][0].world)
                _:
                    for u in units:
                        match action:
                            "phase":step_index(u,t)
                            "matrix":palette_pose("r",t)
                            "mount":mount_from_palette("r","axe",t,false)
                            "colors":u.skin=(u.skin+1)%5
                            "clothes":u.suit=(u.suit+1)%5
                            "gear":u.gear=(u.gear+1)%4
                            "lod":level_for(90.,u.level)
            timings.append((Time.get_ticks_usec()-begin)*.001)
        costs[action]=timings
    save_lod("profile",costs)
    print("PROFILE ",costs.step)

func setup455(n: int,scenario: String) -> void:
    stored.clear()
    generate(n,"D")
    active_count=n
    event455=0
    current_px=112.
    for u in units:
        u.level=("ABC".find(scenario) if scenario in ["A","B","C"] else (u.index/15+u.index)%3)
        if scenario=="E":u.gear=0
        if scenario=="F":u.suit=1;u.p="B";u.crop=false;u.gear=0
        if scenario=="K":u.level=1
    stored.assign(units)
    if scenario=="L":active_count=n/2
    # Fit the complete ground grid even for odd grid sizes.
    camera.size=span*cols*1.03
    if scenario=="L":
        for u in stored:
            if u.index>=active_count:u.pos+=screen.x*span*cols*3.
    start_groups()

func start_groups() -> void:
    units.assign(stored.slice(0,active_count))
    rebuild()

func change_groups(ids: PackedInt32Array,scenario: String) -> void:
    if scenario=="L":
        units.clear()
        var start: int=(event455%2)*active_count
        units.assign(stored.slice(start,start+active_count))
    rebuild()

func change455(scenario: String) -> void:
    event455+=1
    var ids:=PackedInt32Array()
    var begin:=Time.get_ticks_usec()
    if scenario=="L":
        camera.position=Vector3.UP*.88+look*(cols*4+10.)+screen.x*span*cols*3.*(event455%2)
        ids=PackedInt32Array(range(count))
    elif scenario in ["J","K","M"]:
        var factor: float=[1.,.58,1.,1.95][event455%4]
        camera.size=span*cols*1.03*maxf(1.,factor) if scenario!="K" else 1.8*root.size.y/(112.*factor)
        for u in stored:
            var next: int=level_for(112.*factor,u.level) if scenario=="K" else (u.level+1)%3
            if u.level!=next:
                u.level=next
                ids.append(u.index)
            if scenario=="M" and (u.index+event455)%10==0:
                u.suit=(u.suit+1)%5
                u.skin=(u.skin+1)%5
                u.gear=0 if u.gear else 3
    else:
        var amount:=1 if scenario=="H" else int(count*scenario.substr(1).to_int()/100.)
        for j in amount:
            var u: Dictionary=stored[(j+event455)%count]
            u.skin=(u.skin+1)%5
            u.suit=(u.suit+1)%5
            u.gear=0 if u.gear else 3
            ids.append(u.index)
    var ready:=Time.get_ticks_usec()
    detect_ms=(ready-begin)*.001
    touched=ids.size()
    if touched:change_groups(ids,scenario)
    update_ms=(Time.get_ticks_usec()-ready)*.001

func render455(t: int) -> void:
    var started:=Time.get_ticks_usec()
    step453(t)
    profile_anim=(Time.get_ticks_usec()-started)*.001

func info455() -> Dictionary:
    var info:=budget()
    info.tris=triangles()
    return info

func measure455(n: int,scenario: String,trial: int,warm_sec: float,seconds: float) -> void:
    var required:=Vector2i(1920,1080) if root.size.x==1920 else Vector2i(1280,1280)
    root.size=required
    await RenderingServer.frame_post_draw
    if root.size!=required:
        root.size=required
        await RenderingServer.frame_post_draw
    assert(root.size==required)
    var begin:=Time.get_ticks_usec()
    setup455(n,scenario)
    var prep: float=(Time.get_ticks_usec()-begin)*.001
    var info:=info455()
    var frames: Array=[]
    var t:=0
    var start:=Time.get_ticks_usec()
    var epoch:=Time.get_unix_time_from_system()
    var prev:=start
    var collecting:=false
    var changes:=scenario in ["H","I10","I50","I100","J","K","L","M"]
    var next_event:=start
    var cadence:=500000 if seconds>10 else 150000
    var breakdown: Array=[]
    var last_report:=0
    var captures: Array=[]
    var capture_times: Array=[]
    var memory_samples: Array=[]
    print("DISPLAY ",Engine.max_fps," ",DisplayServer.window_get_vsync_mode()," ",DisplayServer.screen_get_refresh_rate())
    print("START ",scenario," ",n," ",trial," ",seconds)
    while true:
        update_ms=0.
        detect_ms=0.
        touched=0
        profile_upload=0.
        profile_write=0
        if changes and prev>=next_event:
            change455(scenario)
            next_event=prev+cadence
        var cpu:=Time.get_ticks_usec()
        render455(int((cpu-begin)*.000024))
        var script: float=(Time.get_ticks_usec()-cpu)*.001
        await RenderingServer.frame_post_draw
        var now:=Time.get_ticks_usec()
        if collecting:
            var elapsed: float=(now-start)*.000001
            if seconds>=120 and elapsed>=last_report+30:
                last_report+=30
                print("TIME ",scenario," ",trial," ",last_report," ",frames.size())
            if seconds>=600 and elapsed>=memory_samples.size():
                memory_samples.append([elapsed,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),OS.get_static_memory_usage(),group.get_child_count()])
            if seconds>=600 and elapsed>=30. and elapsed<35. and captures.size()<150:
                captures.append(root.get_texture().get_image())
                capture_times.append([elapsed,(now-prev)*.001,frames.size()])
            breakdown.append([profile_anim,profile_gear,profile_upload,profile_write])
            frames.append([(now-prev)*.001,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp),script,detect_ms,update_ms,touched,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
            if (now-start)*.000001>=seconds:break
        elif (now-start)*.000001>=warm_sec:
            collecting=true
            start=now
            epoch=Time.get_unix_time_from_system()
            next_event=now
        prev=now
        t+=1
    info.merge({"n":n,"case":scenario,"trial":trial,"resolution":root.size.x,"prep":prep,"frames":frames,"begin":epoch,"end":Time.get_unix_time_from_system(),"warm":warm_sec,"duration":seconds,"visible":active_count,"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)})
    info.height=root.size.y
    assert(root.size==required)
    info.memory_samples=memory_samples
    info.breakdown=breakdown
    output455.store_line(JSON.stringify(info))
    output455.flush()
    if captures.size():
        save_lod("capture",capture_times)
        for i in captures.size():
            captures[i].save_png(tech+"../intermediate/stress%d.png"%i)
    print("DONE ",scenario," ",n," ",frames.size()," ",info.end-epoch)

func sweep455() -> void:
    for trial in 3:
        for n: int in [1,10,100,500,1000,2000,5000,10000]:
            for scenario: String in (["A","B","C","D"] if trial!=1 else ["D","C","B","A"]):
                await measure455(n,scenario,trial,.35,1.25)
        for scenario: String in ["E","F","G","H","I10","I50","I100","J","K","L","M"]:
            await measure455(9 if scenario=="K" else 1000,scenario,trial,.6,2.4)
        root.size=Vector2i(1920,1080)
        await process_frame
        for n: int in [1000,2000,5000,10000]:
            await measure455(n,"D",trial,.4,1.65)
        root.size=Vector2i(1280,1280)
        await process_frame

func run() -> void:
    boot()
    profile_old()
    output455=FileAccess.open(tech+tag455+".jsonl",FileAccess.WRITE)
    if tag455=="baselong":
        for trial in 3:await measure455(1000,"D",trial,20.,120.)
    else:await sweep455()
    quit()
