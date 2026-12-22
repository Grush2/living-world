extends "res://correct0452.gd"

# Per surface palette index occupies only the low two bits of the clock's speed word.
const DYE := """
vec3 dye(float word) {
    int i=int(round(fract(word*.25)*16.));
    if(i==1)return vec3(.64,.51,.43);
    if(i==2)return vec3(.34,.235,.19);
    if(i==3)return vec3(1.16,1.10,1.05);
    if(i==4)return vec3(.84,.72,.56);
    if(i==5)return vec3(.38,.47,.59);
    if(i==6)return vec3(2.4,1.23,.74);
    if(i==7)return vec3(4.,4.5,5.);
    if(i==8)return vec3(.38,.98,1.52);
    if(i==9)return vec3(.53,1.22,.55);
    if(i==10)return vec3(1.44,.43,.29);
    if(i==11)return vec3(1.3,1.09,.61);
    if(i==12)return vec3(.42,.38,.43);
    return vec3(1.);
}
"""
const SUITS := ["loose","fitted","tunic","skirt","cloak"]
const GEAR := [["",""],["sword",""],["","shield"],["axe","shield"],["staff",""],["hammer","orb"],["baton",""],["","spear"]]
const SEED453 := 453
var out_dir := ProjectSettings.globalize_path("res://../individuality_review/")
var catalogue := {}
var surfaces := {}
var variants := {}
var gear_batches := {}
var table := {}
var log453 := {}
var dyed := {}
var build_cost := {}
var notes := {}
var packed := PackedByteArray()

func make_shader(kind: String) -> ShaderMaterial:
    var mat:=super.make_shader(kind)
    if not dyed.has(kind):
        var source:=mat.shader.code
        assert(source.contains("COLOR=CUSTOM2;"))
        mat.shader.code=source.replace("void vertex(){",DYE+"void vertex(){").replace("COLOR=CUSTOM2;","COLOR=vec4(CUSTOM2.rgb*dye(INSTANCE_CUSTOM.w),1.);")
        dyed[kind]=true
    return mat

func index_part(label: String, mesh: Mesh, mat: ShaderMaterial) -> String:
    # Merge only identical geometry with identical deformation inputs.
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    var bytes:=var_to_bytes(mesh.surface_get_arrays(0))
    ctx.update(bytes)
    var inputs: Array=[]
    for field in ["changes","factors","remap","cache","mapping","iris"]:
        var tex:=mat.get_shader_parameter(field) as Texture2D
        if tex:
            inputs.append(tex)
            ctx.update(tex.get_image().get_data())
    var key:=label+ctx.finish().hex_encode()
    if not surfaces.has(key):
        surfaces[key]={"label":label,"mesh":mesh,"mat":mat,"inputs":inputs,"bytes":bytes.size()}
    return key

func load_head(id: String, label: String) -> String:
    var doc:=GLTFDocument.new()
    var state:=GLTFState.new()
    assert(doc.append_from_file(out_dir+"../../MPFB-003.5/godot/"+id+".glb",state)==OK)
    var model:=doc.generate_scene(state)
    var part:=model.find_child(label,true,false) as MeshInstance3D
    var rig:=model.find_children("*","Skeleton3D")[0] as Skeleton3D
    var a:=part.mesh.surface_get_arrays(0)
    var indices: PackedInt32Array=a[Mesh.ARRAY_BONES]
    var ids:=PackedFloat32Array()
    var used: Dictionary={}
    for i in indices.size():
        var bind:=indices[i]
        var bone:=String(part.skin.get_bind_name(bind))
        if bone.is_empty():bone=rig.get_bone_name(part.skin.get_bind_bone(bind))
        assert(names.has(bone))
        ids.append(names.find(bone))
        if a[Mesh.ARRAY_WEIGHTS][i]>0.:used[bone]=true
    var rgb:=PackedFloat32Array()
    for i in a[0].size():
        var c: Color=a[3][i] if a[3]!=null else Color.WHITE
        rgb.append_array([c.r,c.g,c.b,1.])
    a[Mesh.ARRAY_CUSTOM0]=ids
    a[Mesh.ARRAY_CUSTOM1]=a[Mesh.ARRAY_WEIGHTS]
    a[Mesh.ARRAY_CUSTOM2]=rgb
    a[Mesh.ARRAY_WEIGHTS]=null
    a[Mesh.ARRAY_BONES]=null
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))
    print(id,label,used.keys(),a[0].size())
    model.free()
    return index_part(label,mesh,make_shader("skin"))

func prepare453() -> void:
    initialize_lab()
    capacity+=EXTRA.size()
    bake_palette()
    palette_pixels=palette.get_image()
    for kind: String in ITEMS:meshes[kind]=make_mesh(kind)
    for p: String in ["A","B","C"]:
        variants[p]=load_head(p+"hat","Cap")
        for suit: String in SUITS:
            var id:=p+suit
            var start:=Time.get_ticks_usec()
            var parts:=bone_parts(id)
            var a:=actor(id)
            for side in ["hand_r","hand_l"]:
                rests[side]=a.rig.get_bone_global_rest(a.rig.find_bone(side))
            var j:=0
            catalogue[id]={}
            for node: MeshInstance3D in a.node.find_children("*","MeshInstance3D"):
                var key:=index_part(String(node.name),parts[j][0],parts[j][1])
                catalogue[id][String(node.name)]=key
                j+=1
            a.node.free()
            build_cost[id]=(Time.get_ticks_usec()-start)*.001
    variants.crop=load_head("Bcrop","Hair")
    print("READY ",surfaces.size(),catalogue.Bfitted.keys(),catalogue.Bloose.keys())
    root.mesh_lod_threshold=0.
    root.msaa_3d=Viewport.MSAA_DISABLED
    notes={"init_ms":Time.get_ticks_msec()-start_ms,"build_ms":build_cost,"shapes":sizes,"assets":catalogue,"variants":variants,"adapter":RenderingServer.get_video_adapter_name(),"cpu":OS.get_processor_name()}

func generate(n: int, scenario: String) -> void:
    clear453()
    configure(n,"sync")
    var rng:=RandomNumberGenerator.new()
    rng.seed=SEED453
    for u in units:
        var i: int=u.index
        var mixed:=scenario in ["D","E"]
        u.p="ABC"[i%3] if scenario in ["C","D","E"] else "B"
        u.suit=(i/3)%5 if scenario in ["C","D","E"] else 1
        u.skin=rng.randi_range(0,4)
        u.hair=rng.randi_range(5,7) if i%4 else 0
        u.main=rng.randi_range(8,12)
        u.trim=rng.randi_range(8,12)
        if scenario in ["A","C"]:u.skin=0;u.hair=0;u.main=0;u.trim=0
        u.cap=mixed and i%7==3
        u.crop=mixed and u.p=="B" and i%4==1
        u.gear=(i%8 if mixed else 0)
        u.d=rng.randi_range(0,3) if mixed else 0
        u.clip=(["walk","run","idle","walk","bar","pickup","use","walk"][i%8] if mixed else "walk")
        u.length=registry.clips[u.clip].keys.size()
        u.speed=(6+i%5)/8. if mixed else 1.
        u.offset=(i*17)%u.length
        u.id=u.p+SUITS[u.suit]

# Stable index in the packed array identifies the NPC independently of batch slots.
func encode453() -> PackedByteArray:
    var b:=PackedByteArray()
    for u in units:
        var pair: Array=GEAR[u.gear]
        b.append_array(["ABC".find(u.p),u.suit,u.skin,u.hair,u.main,u.trim,int(u.crop),int(u.cap),ITEMS.keys().find(pair[0])+1,ITEMS.keys().find(pair[1])+1,CLIPS.find(u.clip),int(u.gear==4)])
        b.append_array(PackedFloat32Array([u.pos.x,u.pos.y,u.pos.z,u.d*PI*.5,u.offset,u.speed]).to_byte_array())
    return b

func tint(u: Dictionary, label: String) -> int:
    match label:
        "Fixed":return u.skin
        "Hair":return u.hair
        "Wrap","Vest","Cape","Hem":return u.main
        "Cord","Leather","Cap":return u.trim
    return 0

func clear453() -> void:
    table.clear()
    gear_batches.clear()
    clear_lab()

func spawn_batch(mesh: Mesh, mat: Material, amount: int, custom: bool) -> MultiMesh:
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_custom_data=custom
    mm.mesh=mesh
    mm.instance_count=amount
    var node:=MultiMeshInstance3D.new()
    node.multimesh=mm
    node.material_override=mat
    node.extra_cull_margin=2.
    group.add_child(node)
    if custom:draws.append({"node":node,"mat":mat,"kind":"B"})
    return mm

func surface_key(_unit: Dictionary, key: String) -> String:
    return key

func rebuild() -> void:
    table.clear()
    gear_batches.clear()
    draws.clear()
    for node in group.get_children():node.free()
    packed=encode453()
    for u in units:
        u.id=u.p+SUITS[u.suit]
        u.world=Transform3D(Basis(Vector3.UP,u.d*PI*.5),u.pos+Vector3.UP*.009)
        for label: String in catalogue[u.id]:
            var key: String=catalogue[u.id][label]
            if label=="Hair":
                if u.cap:key=variants[u.p]
                elif u.crop:key=variants.crop
            key=surface_key(u,key)
            if not table.has(key):table[key]=[]
            table[key].append(u)
        for k in 2:
            var kind: String=GEAR[u.gear][k]
            if kind.is_empty():continue
            if not gear_batches.has(kind):gear_batches[kind]={"entries":[]}
            gear_batches[kind].entries.append([u,"r" if k==0 else "l"])
    for key: String in table:
        var s: Dictionary=surfaces[key]
        var mm:=spawn_batch(s.mesh,s.mat,table[key].size(),true)
        for j in table[key].size():
            var u: Dictionary=table[key][j]
            mm.set_instance_transform(j,u.world)
            mm.set_instance_custom_data(j,Color(slots[u.clip],u.length,u.offset,roundi(u.speed*8)*4+tint(u,s.label)*.25))
    for k: String in gear_batches:
        var batch: Dictionary=gear_batches[k]
        batch.mm=spawn_batch(meshes[k],null,batch.entries.size(),false)

func step453(t: int) -> void:
    advance_frame(t)
    for k: String in gear_batches:
        var batch: Dictionary=gear_batches[k]
        for j in batch.entries.size():
            var entry: Array=batch.entries[j]
            var u: Dictionary=entry[0]
            var frame: int=slots[u.clip]+step_index(u,t)
            var two: bool=u.gear==4
            var m:=mount_from_palette(entry[1],k,frame,two)
            var offset:=local_item(k)
            if two:
                var secondary:=mount_from_palette("r",k,slots.bar,true).affine_inverse()*mount_from_palette("l",k,slots.bar,true).origin
                var line:=mount_from_palette("l",k,frame,true).origin-m.origin
                m.basis=Basis(Quaternion((m.basis*secondary).normalized(),line.normalized()))*m.basis
                offset=Transform3D(Basis(Quaternion(Vector3.UP,secondary.normalized())),secondary*.5)
            batch.mm.set_instance_transform(j,u.world*m*offset)

func run() -> void:
    prepare453()
    generate(15,"D")
    rebuild()
    step453(5)
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(out_dir+"probe.png")
    quit()
