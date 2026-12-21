extends "res://correct0452.gd"

const TEST_KEYS := ["idle_0","walk_6","run_2","down_12","crouch_24","up_8","pickup_16","bar_12","use_15","walkTorun0","walkTorun4","walkTorun8","raise120","armsR12","elbow","rise06","cross08","swing03","squat_twist08"]
var clips_by_key := {}
var poses := {}
var movie := {}

func reference_pose(a: Dictionary, key: String) -> void:
    var rig: Skeleton3D=a.rig
    if clips_by_key.has(key):
        var pair: Array=clips_by_key[key]
        sample(a,pair[0],pair[1])
    else:
        a.player.stop()
        var order:=rig.get_parentless_bones()
        for i in 53:
            var bone: int=order[i]
            order.append_array(rig.get_bone_children(bone))
            var t: Array=source_frames[key].transforms[rig.get_bone_name(bone)]
            rig.set_bone_global_pose(bone,Transform3D(vec(t[0]),vec(t[1]),vec(t[2]),vec(t[3]))*rig.get_bone_global_rest(bone))
        for s: Array in a.shapes:s[0].set_blend_shape_value(s[1],a.profile.channels[key][s[2]])
        if a.vat:a.vat.set_shader_parameter("sample_row",a.row.samples[key])
    rig.force_update_all_bone_transforms()
    if key in TEST_KEYS:
        var matrices: Array=[]
        for bone: String in names:
            var j:=rig.find_bone(bone)
            var m:=rig.get_bone_global_pose(j)*rig.get_bone_global_rest(j).affine_inverse()
            var fields: Array=[]
            for column: Vector3 in [m.basis.x,m.basis.y,m.basis.z,m.origin]:
                fields.append([column.x,column.y,column.z])
            matrices.append(fields)
        poses[a.node.get_meta("model")+key]=matrices

func line(id: String) -> Dictionary:
    var a:=actor(id)
    a.node.set_meta("model",id)
    a.node.position-=screen.x*span
    count=1
    for use in [false,true]:
        corrected=use
        high=use
        batches("B",[{"index":0,"id":id,"pos":screen.x*span if use else Vector3.ZERO,"d":0,"offset":0,"speed":1.,"clip":"idle","length":1}])
    advance_frame(0)
    return a

func capture(a: Dictionary,key: String,label: String) -> void:
    reference_pose(a,key)
    var frame:=extended_keys.find(key)
    assert(frame>=0)
    for draw in draws:
        draw.node.multimesh.set_instance_custom_data(0,Color(frame,1,0,0))
    await save_frame(label)

func run() -> void:
    initialize_lab()
    capacity+=EXTRA.size()
    root.size=Vector2i(1440,480)
    root.msaa_3d=Viewport.MSAA_4X
    root.mesh_lod_threshold=0.
    review_dir=folder
    dump=true
    bake_palette()
    store_bytes("bat",palette.get_image().get_data())
    for clip: String in CLIPS:
        for i in registry.clips[clip].keys.size():clips_by_key[registry.clips[clip].keys[i]]=[clip,i]
    camera.size=span
    for p: String in ["A","B","C"]:
        for suit: String in ["fitted","loose","tunic","skirt","cloak"]:
            var id:=p+suit
            var a:=line(id)
            for key: String in TEST_KEYS:
                await capture(a,key,id+"_"+key)
            if id in ["Bfitted","Btunic","Bskirt","Bcloak"]:
                var sequence: Array=[]
                for clip: String in (["walk","walkTorun","run","down","up","bar"] if suit=="fitted" else ["walk","crouch"]):
                    sequence.append_array(registry.clips[clip].keys)
                movie[id]=sequence
                for i in sequence.size():
                    await capture(a,sequence[i],"%s_%03d"%[id,i])
            a.node.free()
            clear_lab()
            print(id)
    FileAccess.open(folder+"geometry.json",FileAccess.WRITE).store_string(JSON.stringify({"groups":groups,"hash":signatures,"keys":extended_keys,"poses":poses,"sizes":sizes,"movie":movie,"tests":TEST_KEYS,"names":names}))
    high=true
    configure(3,"phase")
    camera.size=span
    units[0].pos=-screen.x*span
    units[1].pos=Vector3.ZERO
    units[2].pos=screen.x*span
    batches("B",units)
    for draw in draws:
        var mm: MultiMesh=draw.node.multimesh
        assert(mm.instance_count==3)
        assert(mm.get_instance_custom_data(0)!=mm.get_instance_custom_data(1))
    for tick in 72:
        advance_frame(tick)
        await save_frame("phase_%03d"%tick)
    clear_lab()
    quit()
