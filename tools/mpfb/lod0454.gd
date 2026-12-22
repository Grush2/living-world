extends "res://validate0453.gd"

var lod_path:=target+"../lod_review/"
var lookup: Dictionary={}
var transitions: Array=[]
var current_level: int=0
var remap_bytes:=0

func surface_key(u: Dictionary,key: String) -> String:
    return lookup[key][u.get("level",0)]

func save_lod(label: String,value: Variant) -> void:
    FileAccess.open(lod_path+label+".json",FileAccess.WRITE).store_string(JSON.stringify(value))

func level_for(px: float,previous: int) -> int:
    if px>=192.:return 0
    if px<80.:return 2
    if previous==0 and px>=168.:return 0
    if previous==2 and px<96.:return 2
    return 1

func compact(key: String,level: int) -> String:
    var s: Dictionary=surfaces[key]
    var buf:=FileAccess.get_file_as_bytes(lod_path+key+str(level)+".lod").to_int32_array()
    var ids:=buf.slice(1,1+buf[0])
    var arr: Array=s.mesh.surface_get_arrays(0)
    if ids.size()==arr[0].size():return key
    var source_count: int=arr[0].size()
    for channel in Mesh.ARRAY_INDEX:
        if arr[channel]==null:continue
        var data453: Variant=arr[channel]
        var stride: int=data453.size()/source_count
        var subset: Variant=data453.slice(0,ids.size()*stride)
        for i in ids.size():
            for j in stride:subset[i*stride+j]=data453[ids[i]*stride+j]
        arr[channel]=subset
    arr[Mesh.ARRAY_INDEX]=buf.slice(1+buf[0])
    var flags:=Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
    for i in ids.size():
        assert(arr[0][i].is_finite() and arr[1][i].is_finite())
        if arr[Mesh.ARRAY_CUSTOM0]!=null:
            var total:=0.
            for j in 4:
                var weight: float=arr[Mesh.ARRAY_CUSTOM1][4*i+j]
                assert(weight>=0. and arr[Mesh.ARRAY_CUSTOM0][4*i+j]<53)
                total+=weight
            assert(absf(total-1.)<.0001)
        else:assert(arr[Mesh.ARRAY_TEX_UV][i].x>=0. and arr[Mesh.ARRAY_TEX_UV][i].x<1.)
    if arr[Mesh.ARRAY_CUSTOM0]!=null:
        flags|=(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
    var mat: ShaderMaterial=s.mat
    if mat.shader==correction_shader:
        var old: Image=mat.get_shader_parameter("remap").get_image()
        var img:=Image.create_empty(2048,ceili(ids.size()/2048.),false,Image.FORMAT_RF)
        for i in ids.size():
            var orig:=ids[i]
            img.set_pixel(i%2048,i/2048,old.get_pixel(orig%2048,orig/2048))
        mat=mat.duplicate()
        mat.set_shader_parameter("remap",ImageTexture.create_from_image(img))
        remap_bytes+=img.get_data_size()
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},flags)
    assert(mesh.surface_get_array_len(0)==ids.size())
    return index_part(s.label,mesh,mat)

func init_lod() -> void:
    out_dir=lod_path
    prepare453()
    var started:=Time.get_ticks_msec()
    for key: String in surfaces.keys():
        lookup[key]=[key,compact(key,1),compact(key,2)]
    notes.lod_ms=Time.get_ticks_msec()-started
    notes.remap=remap_bytes
    notes.lookup=lookup
    save_lod("catalog",notes)
    print("READY LOD ",surfaces.size()," ",notes.lod_ms)

func assign_lod(scenario: String,shift: int=0) -> void:
    for u in units:
        u.level=("ABC".find(scenario) if scenario in ["A","B","C"] else (u.index/15+u.index+shift)%3)
    rebuild()

func triangles() -> int:
    var total:=0
    for node: MultiMeshInstance3D in group.get_children():
        var mm:=node.multimesh
        var mesh:=mm.mesh
        var size:=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() as int
        total+=mm.instance_count*size/3
    return total

func bench_lod() -> void:
    var records: Array=[]
    for n: int in [1,100,500,1000,2000]:
        for trial in 3:
            for scenario: String in (["A","B","C","D","E"] if trial!=1 else ["E","D","C","B","A"]):
                var start:=Time.get_ticks_usec()
                generate(n,"D")
                assign_lod(scenario)
                var prep: float=(Time.get_ticks_usec()-start)*.001
                var info:=budget()
                info.triangles=triangles()
                var frames: Array=[]
                var update_ms: Array=[]
                var previous:=Time.get_ticks_usec()
                for t in 108:
                    if t==18:info.begin=Time.get_unix_time_from_system()
                    if scenario=="E" and t>=18 and (t-18)%15==0:
                        var began:=Time.get_ticks_usec()
                        assign_lod(scenario,1+(t-18)/15)
                        update_ms.append((Time.get_ticks_usec()-began)*.001)
                    var cpu:=Time.get_ticks_usec()
                    step453(t)
                    var us:=Time.get_ticks_usec()-cpu
                    await RenderingServer.frame_post_draw
                    var now:=Time.get_ticks_usec()
                    if t>=18:frames.append([(now-previous)*.001,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp),us*.001])
                    previous=now
                info.merge({"end":Time.get_unix_time_from_system(),"n":n,"case":scenario,"trial":trial,"prep":prep,"frames":frames,"updates":update_ms,"draw":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)})
                records.append(info)
                print(scenario,n," ",trial)
            save_lod("bench454",records)
    clear453()

func run() -> void:
    init_lod()
    verify453()
    if OS.get_cmdline_user_args().has("bench"):await bench_lod()
    quit()
