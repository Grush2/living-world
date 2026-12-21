extends "res://atlas044.gd"

const MIX := ["idle","walk","run","down","crouch","up","pickup","use","bar","walkTorun","runTowalk","idleTowalk","walkToidle"]
var screen := Basis.IDENTITY
var group := Node3D.new()
var vp: RID
var start_ms := Time.get_ticks_msec()
var rows := {}
var version := "A"
var count := 0
var cols := 0
var mode := ""
var units: Array[Dictionary]=[]
var load_ms := 0
var instances := 0
var warm := 6
var samples := 20
var run_name := ""
var quality := false
var sequence := 0

func initialize_lab() -> void:
    root.size=Vector2i(1280,1280)
    prepare()
    screen=camera.basis
    root.add_child(group)
    vp=root.get_viewport_rid()
    RenderingServer.viewport_set_measure_render_time(vp,true)
    make_handles()
    for obj: MeshInstance3D in objects.values():
        obj.hide()
    load_ms=Time.get_ticks_msec()-start_ms

func grid(j: int) -> Vector3:
    var x := j%cols-(cols-1)*.5
    var y := (ceili(float(count)/cols)-1)*.5-floori(float(j)/cols)
    return screen.x*x*span+screen.z*(-y*span/tan(deg_to_rad(35)))+screen.y*y*span

func configure(n: int,scenario: String) -> void:
    mode=scenario
    count=n
    cols=ceili(sqrt(count))
    camera.size=cols*span
    camera.position=Vector3.UP*.88+look*(cols*4+10.)
    camera.far=cols*10.+100
    instances=n*10 if mode=="hidden" else n
    for j in instances:
        var varying := mode in ["crowd","pan","hidden","lod","different","gear"]
        var clip: String=MIX[j%MIX.size()] if varying else "walk"
        if mode=="gear":clip=["use","bar","pickup"][j%3]
        var id: String=MODELS[(j*5+j/7)%6] if varying and mode!="different" else "Bfitted"
        if mode=="profiles":id=["Afitted","Bfitted","Cfitted"][j%3]
        if mode=="outfits":id=["Bfitted","Btunic"][j%2]
        if mode=="vat" or mode=="no_vat":id="Btunic"
        if mode=="sync":clip="walk"
        var pos := grid(j)
        if j>=n:pos+=screen.x*cols*10.
        var direction := (j%4 if varying else 0)
        var size: int=registry.clips[clip].keys.size()
        var speed := .75+.125*(j%5) if varying else 1.
        var offset := 0 if mode=="sync" else (j*17)%size
        units.append({"id":id,"pos":pos,"clip":clip,"d":direction,"speed":speed,"offset":offset,"length":size,"index":j})

func step_index(unit: Dictionary,tick: int) -> int:
    return int(tick*unit.speed+unit.offset)%unit.length

func populate() -> void:
    for unit in units:
        if unit.index>=count:continue
        var a := actor(unit.id)
        a.node.position+=unit.pos
        a.node.rotation.y=unit.d*PI*.5
        a.node.reparent(group)
        unit.actor=a
        if mode=="no_shapes":
            for pair: Array in a.shapes:pair[0].set_blend_shape_value(pair[1],0.)
            a.shapes=[]
        if mode=="no_vat":
            a.node.find_child("Hem",true,false).material_override=plain
            a.vat=null
        if mode=="rigid":
            for m: MeshInstance3D in a.node.find_children("*","MeshInstance3D"):
                m.skeleton=NodePath("")
                m.skin=null
        if mode=="invisible" or mode=="nodes":
            a.node.hide()
        if mode=="nodes":continue
        if unit.clip in ["use","pickup","bar"]:
            var item := objects["r"+{"pickup":"orb","bar":"bar","use":"thin"}[unit.clip]] as MeshInstance3D
            unit.prop=item.duplicate()
            group.add_child(unit.prop)
            sample(a,unit.clip,0)
            show_handles(a,unit.clip,0)
            item.hide()
        sample(a,unit.clip,step_index(unit,0))

func advance_frame(tick: int) -> void:
    if mode in ["freeze","nodes","rigid"]:return
    for unit in units:
        if unit.index>=count:continue
        var a: Dictionary=unit.actor
        var i := step_index(unit,tick)
        if mode=="blend":
            if tick==warm:a.player.play("run",1.)
            a.player.advance(1./24.)
            var k: String=a.player.current_animation
            var key: String=registry.clips[k].keys[roundi(a.player.current_animation_position*24.)]
            for s: Array in a.shapes:
                s[0].set_blend_shape_value(s[1],a.profile.channels[key][s[2]])
        else:
            sample(a,unit.clip,i)
        if unit.has("prop"):
            show_handles(a,unit.clip,i)
            var item := objects["r"+{"pickup":"orb","bar":"bar","use":"thin"}[unit.clip]] as MeshInstance3D
            unit.prop.transform=item.transform
            unit.prop.visible=item.visible
            item.hide()

func clear_lab() -> void:
    for node in group.get_children():node.free()
    units.clear()

func bench(n: int,scenario: String) -> void:
    for trial in 3:
        var begin := Time.get_ticks_usec()
        configure(n,scenario)
        populate()
        if mode=="shadow":
            var disk := MultiMesh.new()
            disk.transform_format=MultiMesh.TRANSFORM_3D
            var shape := CylinderMesh.new()
            shape.top_radius=.34
            shape.bottom_radius=.34
            shape.height=.002
            shape.radial_segments=16
            shape.rings=0
            var shade := StandardMaterial3D.new()
            shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
            shade.albedo_color=Color("858f9b")
            shape.material=shade
            disk.mesh=shape
            disk.instance_count=n
            for j in n:disk.set_instance_transform(j,Transform3D(Basis.IDENTITY,units[j].pos))
            var ground := MultiMeshInstance3D.new()
            ground.multimesh=disk
            group.add_child(ground)
        var prep := (Time.get_ticks_usec()-begin)/1000.
        var frames := []
        var origin := camera.position
        var previous := Time.get_ticks_usec()
        for i in warm+samples:
            var t := Time.get_ticks_usec()
            advance_frame(i)
            if mode=="pan":camera.position=origin+screen.x*.22*sin(i*.36)
            var submit := Time.get_ticks_usec()-t
            await RenderingServer.frame_post_draw
            var now := Time.get_ticks_usec()
            if i>=warm:
                frames.append([(now-previous)/1000.,submit/1000.,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp)])
            previous=now
        var record := {"frames":frames,"count":n,"total":instances,"mode":mode,"trial":trial,"nodes":get_node_count(),"load_ms":load_ms,"prep_ms":prep,"static":OS.get_static_memory_usage(),"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"draws":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
        var key := scenario+str(n)+"_"+str(trial)
        rows[key]=record
        print(key," ",frames[0]," ",record.draws," ",record.primitives)
        FileAccess.open(target+"../bench_"+run_name+".json",FileAccess.WRITE).store_string(JSON.stringify(rows))
        clear_lab()
        await process_frame
        await RenderingServer.frame_post_draw

func run() -> void:
    initialize_lab()
    run_name=OS.get_cmdline_user_args()[0]
    if run_name=="costA":
        warm=14
        samples=48
        await bench(100,"phase")
        await bench(100,"shadow")
    elif run_name=="limitA":
        await bench(2000,"phase")
        await bench(5000,"phase")
    elif run_name=="normalA":
        await bench(100,"phase")
    elif run_name=="probe":
        for tag: String in ["phase","freeze","nodes","invisible","rigid","no_shapes","vat","no_vat","blend"]:
            await bench(100,tag)
    else:
        for n: int in [1,10,100,500,1000]:
            await bench(n,"phase")
        for tag: String in ["sync","profiles","outfits","different","gear","crowd","pan","hidden"]:
            await bench(100,tag)
    quit()
