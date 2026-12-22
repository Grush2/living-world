extends "res://baseline0455.gd"

# One immutable texture for all attachments. XYZ rows of a local affine matrix.
const RIGID455:="""
shader_type spatial;
render_mode unshaded;
uniform sampler2D mounts455 : filter_nearest, repeat_disable;
uniform vec4 paint455 : source_color;
uniform float tick;
uniform vec2 first_row;
void vertex(){
    vec4 p=INSTANCE_CUSTOM;
    float base=p.w>=2.0 ? first_row.y : first_row.x;
    int row=int(base+p.x+mod(floor(tick*mod(p.w,2.0)+p.z),p.y));
    vec4 v=vec4(VERTEX,1.);
    VERTEX=vec3(dot(texelFetch(mounts455,ivec2(0,row),0),v),
                dot(texelFetch(mounts455,ivec2(1,row),0),v),
                dot(texelFetch(mounts455,ivec2(2,row),0),v));
}
void fragment(){ALBEDO=paint455.rgb;}
"""
var attachment_image: Image
var attachment_texture: ImageTexture
var item_materials: Dictionary={}
var item_start: Dictionary={}
var pool: Dictionary={}
var membership: Array[Dictionary]=[]
var dirty: Dictionary={}
var cohort: Array[int]=[0,1,2]
var variant_cache: Dictionary={}
var lengths455: Dictionary={}
var init_extra:=0.
var upload_count:=0

func grip455(side: String, kind: String, frame: int) -> Transform3D:
    if kind!="staff":return mount_from_palette(side,kind,frame,false)*local_item(kind)
    var other: String="l" if side=="r" else "r"
    var a:=mount_from_palette(side,kind,frame,true)
    var b:=mount_from_palette(other,kind,frame,true)
    var rest:=mount_from_palette(side,kind,slots.bar,true).affine_inverse()*mount_from_palette(other,kind,slots.bar,true).origin
    a.basis=Basis(Quaternion((a.basis*rest).normalized(),(b.origin-a.origin).normalized()))*a.basis
    return a*Transform3D(Basis(Quaternion(Vector3.UP,rest.normalized())),rest*.5)

func init455() -> void:
    boot()
    var begin:=Time.get_ticks_usec()
    var shader:=Shader.new()
    shader.code=RIGID455
    attachment_image=Image.create_empty(3,capacity*2*ITEMS.size(),false,Image.FORMAT_RGBAF)
    for kind: String in ITEMS:
        for side: String in ["r","l"]:
            var first:=item_start.size()*capacity
            item_start[side+kind]=first
            for i in capacity:
                store_bone(attachment_image,0,first+i,grip455(side,kind,i))
    attachment_texture=ImageTexture.create_from_image(attachment_image)
    for kind: String in ITEMS:
        var mat:=ShaderMaterial.new()
        mat.shader=shader
        mat.set_shader_parameter("paint455",ITEMS[kind][4])
        mat.set_shader_parameter("mounts455",attachment_texture)
        mat.set_shader_parameter("first_row",Vector2(item_start["r"+kind],item_start["l"+kind]))
        item_materials[kind]=mat
    for s: Dictionary in surfaces.values():
        lengths455[s.mesh]=s.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    for mesh: Mesh in meshes.values():
        lengths455[mesh]=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    init_extra=(Time.get_ticks_usec()-begin)*.001
    save_lod("gpu",{"ms":init_extra,"bytes":attachment_image.get_data_size()})

func clear453() -> void:
    pool.clear()
    membership.clear()
    dirty.clear()
    super.clear453()

func appearance455(u: Dictionary) -> Dictionary:
    var model: String=u.p+SUITS[u.suit]
    var key:=model+str(int(u.cap))+str(int(u.crop))+str(u.gear)+str(u.band)
    if variant_cache.has(key):return variant_cache[key]
    var specs: Dictionary={}
    for label: String in catalogue[model]:
        var base: String=catalogue[model][label]
        if label=="Hair":
            if u.cap:base=variants[u.p]
            elif u.crop:base=variants.crop
        var band: int=u.band if lookup[base][0]!=lookup[base][2] else -1
        specs[base+str(band)]=[base,band,""]
    for i in 2:
        var kind: String=GEAR[u.gear][i]
        if kind!="":specs[kind]=[kind,-1,"r" if i==0 else "l"]
    variant_cache[key]=specs
    return specs

func bind455(b: Dictionary) -> void:
    var level: int=cohort[b.band] if b.band>=0 else 0
    var mm: MultiMesh=b.mm
    if b.side!="":
        mm.mesh=meshes[b.base]
        b.node.material_override=item_materials[b.base]
    else:
        var s: Dictionary=surfaces[lookup[b.base][level]]
        mm.mesh=s.mesh
        b.node.material_override=s.mat

func allocate455(key: String,spec: Array) -> Dictionary:
    var node:=MultiMeshInstance3D.new()
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_custom_data=true
    node.multimesh=mm
    node.extra_cull_margin=2.
    var b: Dictionary={"base":spec[0],"band":spec[1],"side":spec[2],"node":node,"mm":mm,"owners":[],"slots":{}}
    bind455(b)
    group.add_child(node)
    pool[key]=b
    return b

func custom455(u: Dictionary,b: Dictionary) -> Color:
    if b.side!="":return Color(slots[u.clip],u.length,u.offset,u.speed+(2. if b.side=="l" else 0.))
    return Color(slots[u.clip],u.length,u.offset,roundi(u.speed*8)*4+tint(u,surfaces[b.base].label)*.25)

func remove455(key: String,id: int) -> void:
    var b: Dictionary=pool[key]
    var j: int=b.slots[id]
    var moved: int=b.owners.pop_back()
    b.slots.erase(id)
    if moved!=id:
        b.owners[j]=moved
        b.slots[moved]=j
        dirty[key][j]=true

func refresh455(id: int,visible: bool) -> void:
    var u: Dictionary=stored[id]
    var old: Dictionary=membership[id]
    var wanted: Dictionary=appearance455(u) if visible else {}
    for key: String in old:
        if wanted.has(key):continue
        if not dirty.has(key):dirty[key]={}
        remove455(key,id)
    for key: String in wanted:
        var b: Dictionary=pool[key] if pool.has(key) else allocate455(key,wanted[key])
        if not b.slots.has(id):
            b.slots[id]=b.owners.size()
            b.owners.append(id)
        if not dirty.has(key):dirty[key]={}
        dirty[key][b.slots[id]]=true
    membership[id]=wanted

func flush455() -> void:
    var begin:=Time.get_ticks_usec()
    for key: String in dirty:
        var b: Dictionary=pool[key]
        var mm: MultiMesh=b.mm
        var size: int=b.owners.size()
        var indices: Array=dirty[key].keys()
        if size>mm.instance_count:
            mm.instance_count=maxi(8,ceili(size*1.25))
            indices=range(size)
        for j: int in indices:
            if j>=size:continue
            var u: Dictionary=stored[b.owners[j]]
            mm.set_instance_transform(j,u.world)
            mm.set_instance_custom_data(j,custom455(u,b))
            profile_write+=1
        mm.visible_instance_count=size
        b.node.visible=size>0
    dirty.clear()
    profile_upload+=(Time.get_ticks_usec()-begin)*.001

func start_groups() -> void:
    cohort=[0,1,2]
    membership.resize(count)
    for u in stored:
        u.band=u.level
        u.world=Transform3D(Basis(Vector3.UP,u.d*PI*.5),u.pos+Vector3.UP*.009)
        membership[u.index]={}
        if u.index<active_count:refresh455(u.index,true)
    flush455()

func change_groups(ids: PackedInt32Array,scenario: String) -> void:
    if scenario in ["J","K","M"]:
        for i in 3:cohort[i]=stored[0].level if scenario=="K" else (cohort[i]+1)%3
        for b: Dictionary in pool.values():
            if b.band>=0:bind455(b)
        if scenario=="M":
            for id in range(posmod(-event455,10),count,10):refresh455(id,true)
    elif scenario=="L":
        var start: int=(event455%2)*active_count
        for id in ids:refresh455(id,id>=start and id<start+active_count)
    else:
        for id in ids:refresh455(id,true)
    flush455()

func render455(t: int) -> void:
    var begin:=Time.get_ticks_usec()
    for b: Dictionary in pool.values():
        if b.side=="":b.node.material_override.set_shader_parameter("tick",float(t))
    var split:=Time.get_ticks_usec()
    for m: ShaderMaterial in item_materials.values():m.set_shader_parameter("tick",float(t))
    profile_anim=(split-begin)*.001
    profile_gear=(Time.get_ticks_usec()-split)*.001

func info455() -> Dictionary:
    var tex: Dictionary={palette:1}
    var models: Dictionary={}
    var materials: Dictionary={}
    var triangles455:=0
    var buffer:=0
    var geo:=0
    for b: Dictionary in pool.values():
        var mm: MultiMesh=b.mm
        var mesh:=mm.mesh
        materials[b.node.material_override]=true
        triangles455+=lengths455[mesh]*b.owners.size()
        buffer+=mm.instance_count*64
        if models.has(mesh):continue
        models[mesh]=true
        if b.side=="":
            var s: Dictionary=surfaces[lookup[b.base][cohort[b.band] if b.band>=0 else 0]]
            for x: Texture2D in s.inputs:tex[x]=1
            geo+=s.bytes
        else:
            tex[attachment_texture]=1
            geo+=var_to_bytes(mesh.surface_get_arrays(0)).size()
    var mem:=0
    for x: Texture2D in tex:mem+=x.get_image().get_data_size()
    return {"textures":tex.size(),"texture_bytes":mem,"array_bytes":geo,"materials":materials.size(),"groups":pool.size(),"meshes":models.size(),"buffer":buffer,"state":count*36,"tris":triangles455}

func run() -> void:
    init455()
    output455=FileAccess.open(tech+tag455+".jsonl",FileAccess.WRITE)
    if tag455=="fastlong":
        for trial in 3:await measure455(1000,"D",trial,20.,120.)
    elif tag455=="stress":await measure455(10000,"M",0,20.,600.)
    elif tag455=="quick":await measure455(1000,"D",0,1.,2.)
    else:await sweep455()
    quit()
