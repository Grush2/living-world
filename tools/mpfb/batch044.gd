extends "res://lab044.gd"

const CLOCK := """
uniform float tick;
uniform float blend;
uniform float walk_slot;
uniform float run_slot;
uniform float coverage=1.0;
varying flat float tile;
varying flat float direction;
float clock_frame(vec4 p){
    float speed=floor(p.w/4.0)*0.125;
    return p.x+mod(floor(tick*speed+p.z),p.y);
}
"""
const DITHER := """
    float mask=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
"""
const SKIN := """
uniform sampler2D bones : filter_nearest,repeat_disable;
uniform int rigid_index=-1;
mat4 bone(int i,int frame){
    int x=i*3;
    return transpose(mat4(texelFetch(bones,ivec2(x,frame),0),texelFetch(bones,ivec2(x+1,frame),0),texelFetch(bones,ivec2(x+2,frame),0),vec4(0.,0.,0.,1.)));
}
mat4 pose(int frame,vec4 ids,vec4 w){
    if(rigid_index>=0){return bone(rigid_index,frame);}
    ivec4 b=ivec4(ids+vec4(.5));
    return bone(b.x,frame)*w.x+bone(b.y,frame)*w.y+bone(b.z,frame)*w.z+bone(b.w,frame)*w.w;
}
void vertex(){
    if(rigid_index<0){COLOR=CUSTOM2;}else{COLOR=vec4(.55,.18,.02,1.);}
    float idx=clock_frame(INSTANCE_CUSTOM);
    mat4 current=pose(int(idx),CUSTOM0,CUSTOM1);
    if(blend>0.0){
        mat4 other=pose(int(run_slot+mod(idx-walk_slot,16.0)),CUSTOM0,CUSTOM1);
        current=current*(1.0-blend)+other*blend;
    }
    VERTEX=(current*vec4(VERTEX,1.)).xyz;
    NORMAL=normalize(mat3(current)*NORMAL);
}
"""
const PANEL := """
uniform sampler2D cache : filter_nearest,repeat_disable;
uniform sampler2D mapping : filter_nearest,repeat_disable;
void vertex(){
    COLOR=CUSTOM2;
    int row=int(texelFetch(mapping,ivec2(int(clock_frame(INSTANCE_CUSTOM)),0),0).r+.5);
    int col=2*int(UV.x*1600.0);
    VERTEX=texelFetch(cache,ivec2(col,row),0).xyz;
    NORMAL=texelFetch(cache,ivec2(col+1,row),0).xyz;
}
"""
const CARD := """
uniform sampler2DArray sheets : source_color,filter_linear,repeat_disable;
void vertex(){direction=mod(INSTANCE_CUSTOM.w,4.0);tile=clock_frame(INSTANCE_CUSTOM);}
void fragment(){
    vec2 cell=vec2(mod(tile,20.),floor(tile/20.));
    vec4 pixel=texture(sheets,vec3((cell+UV)/vec2(20.,17.),direction));
    if(pixel.a<.45){discard;}
    ALBEDO=pixel.rgb;
}
"""
var palette: ImageTexture
var names: Array=[]
var shaders := {}
var resources := {}
var draws: Array[Dictionary]=[]
var capacity := 331
var high := false

func store_bone(img: Image,x: int,y: int,m: Transform3D) -> void:
    for i in 3:
        img.set_pixel(3*x+i,y,Color(m.basis.x[i],m.basis.y[i],m.basis.z[i],m.origin[i]))

func bake_palette() -> void:
    var source: Dictionary=data("motion").frames
    names=source.walk_0.transforms.keys()
    var img := Image.create_empty(3*(names.size()+1),capacity,false,Image.FORMAT_RGBAF)
    var a := actor("Bfitted")
    for clip: String in CLIPS:
        for i in registry.clips[clip].keys.size():
            var key: String=registry.clips[clip].keys[i]
            var y: int=slots[clip]+i
            for j in names.size():
                var t: Array=source[key].transforms[names[j]]
                store_bone(img,j,y,Transform3D(vec(t[0]),vec(t[1]),vec(t[2]),vec(t[3])))
            var prop_pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.00001),Vector3.ZERO)
            if clip in ["use","pickup","bar"]:
                sample(a,clip,i)
                show_handles(a,clip,i)
                var item := objects["r"+{"pickup":"orb","bar":"bar","use":"thin"}[clip]] as MeshInstance3D
                if item.visible:prop_pose=a.node.transform.affine_inverse()*item.transform
                item.hide()
            store_bone(img,names.size(),y,prop_pose)
    palette=ImageTexture.create_from_image(img)
    a.node.free()

func make_shader(kind: String) -> ShaderMaterial:
    if not shaders.has(kind):
        var sh := Shader.new()
        if kind=="card":
            sh.code="shader_type spatial;render_mode unshaded,cull_disabled;"+CLOCK+CARD.replace("vec2 cell",DITHER+"if(mask<1.0-coverage){discard;} vec2 cell")
        else:
            sh.code=LIGHT.replace("void fragment(){",CLOCK+(PANEL if kind=="panel" else SKIN)+"void fragment(){"+DITHER+"if(mask>=coverage){discard;}")
        shaders[kind]=sh
    var m := ShaderMaterial.new()
    m.shader=shaders[kind]
    m.set_shader_parameter("walk_slot",slots.walk)
    m.set_shader_parameter("run_slot",slots.run)
    if kind!="card":
        m.set_shader_parameter("style",.5)
        m.set_shader_parameter("bones",palette)
    return m

func card_parts(id: String) -> Array:
    var sheet := Texture2DArray.new()
    var imgs: Array[Image]=[]
    for i in (1 if high else 4):
        var pic := Image.load_from_file(target+"../atlas/"+id+("_320_" if high else "_144_")+str(i)+".png")
        assert(pic!=null)
        imgs.append(pic)
    assert(sheet.create_from_images(imgs)==OK)
    var m := make_shader("card")
    m.set_shader_parameter("sheets",sheet)
    var q := QuadMesh.new()
    q.size=Vector2(span,span)
    return [[q,m,"card"]]

func bone_parts(id: String) -> Array:
    if not palette:bake_palette()
    var parts := []
    var a := actor(id)
    for part: MeshInstance3D in a.node.find_children("*","MeshInstance3D"):
        var panel := part.name in [&"Hem",&"Cape"]
        var arrays := part.mesh.surface_get_arrays(0)
        var mesh := ArrayMesh.new()
        var mat := make_shader("panel" if panel else "skin")
        var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
        var rgba := PackedFloat32Array()
        if arrays[Mesh.ARRAY_COLOR]==null:
            rgba.resize(arrays[Mesh.ARRAY_VERTEX].size()*4)
            rgba.fill(1.)
        for color: Color in (arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR]!=null else []):
            rgba.append_array(PackedFloat32Array([color.r,color.g,color.b,1.]))
        arrays[Mesh.ARRAY_CUSTOM2]=rgba
        if panel:
            var map := Image.create_empty(capacity,1,false,Image.FORMAT_RF)
            for clip: String in CLIPS:
                for i in registry.clips[clip].keys.size():
                    var key: String=registry.clips[clip].keys[i]
                    map.set_pixel(slots[clip]+i,0,Color(a.row.samples[key],0,0))
            mat.set_shader_parameter("mapping",ImageTexture.create_from_image(map))
            mat.set_shader_parameter("cache",a.vat.get_shader_parameter("surface_cache"))
        else:
            var indices: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
            var mapping := []
            for j in part.skin.get_bind_count():
                var bone := String(part.skin.get_bind_name(j))
                if bone.is_empty():bone=a.rig.get_bone_name(part.skin.get_bind_bone(j))
                assert(names.has(bone))
                mapping.append(names.find(bone))
            var ids := PackedFloat32Array()
            ids.resize(indices.size())
            for j in indices.size():ids[j]=mapping[indices[j]]
            arrays[Mesh.ARRAY_CUSTOM0]=ids
            arrays[Mesh.ARRAY_CUSTOM1]=arrays[Mesh.ARRAY_WEIGHTS]
            flags|=(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
            if part.name==&"EyeMesh":
                mat.set_shader_parameter("eyes",true)
                mat.set_shader_parameter("iris",part.material_override.get_shader_parameter("iris"))
        arrays[Mesh.ARRAY_BONES]=null
        arrays[Mesh.ARRAY_WEIGHTS]=null
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},flags)
        parts.append([mesh,mat,"body"])
    a.node.free()
    for clip: String in ["use","pickup","bar"]:
        var mat := make_shader("prop")
        mat.set_shader_parameter("rigid_index",names.size())
        var obj := objects["r"+{"use":"thin","pickup":"orb","bar":"bar"}[clip]] as MeshInstance3D
        var arr := obj.mesh.surface_get_arrays(0)
        var colors := PackedColorArray()
        colors.resize(arr[Mesh.ARRAY_VERTEX].size())
        colors.fill(Color("c17728").srgb_to_linear())
        arr[Mesh.ARRAY_COLOR]=colors
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
        parts.append([mesh,mat,clip])
    return parts

func batches(kind: String,items: Array) -> void:
    var by_model := {}
    for unit: Dictionary in items:
        if unit.index>=count:continue
        if not by_model.has(unit.id):by_model[unit.id]=[]
        by_model[unit.id].append(unit)
    for id: String in by_model:
        var ref := kind+id+str(high)
        if not resources.has(ref):
            resources[ref]=card_parts(id) if kind=="C" else bone_parts(id)
        for part: Array in resources[ref]:
            var selected: Array=by_model[id]
            if part[2] not in ["body","card"]:
                selected=selected.filter(func(u: Dictionary)->bool:return u.clip==part[2])
            if selected.is_empty():continue
            var mm := MultiMesh.new()
            mm.transform_format=MultiMesh.TRANSFORM_3D
            mm.use_custom_data=true
            mm.mesh=part[0]
            mm.instance_count=selected.size()
            for j in selected.size():
                var u: Dictionary=selected[j]
                var basis := screen if kind=="C" else Basis(Vector3.UP,u.d*PI*.5)
                mm.set_instance_transform(j,Transform3D(basis,u.pos+Vector3.UP*(.88 if kind=="C" else .009)))
                mm.set_instance_custom_data(j,Color(slots[u.clip],u.length,u.offset,u.d+roundi(u.speed*8)*4))
            var node := MultiMeshInstance3D.new()
            node.multimesh=mm
            node.material_override=part[1]
            node.extra_cull_margin=2.
            group.add_child(node)
            draws.append({"mat":part[1],"kind":kind,"node":node})

func populate() -> void:
    if version=="D":
        if mode=="lod":
            batches("B",units)
            batches("C",units)
        else:
            batches("B" if root.size.y*span/camera.size>=240. else "C",units)
    else:
        batches(version,units)

func advance_frame(tick: int) -> void:
    var fade := 0.
    if mode=="lod":
        camera.size=span*cols*(1.-.52*cos(tick*TAU/48.))
        fade=1.-smoothstep(160.,240.,root.size.y*span/camera.size)
    for draw in draws:
        draw.mat.set_shader_parameter("tick",float(tick))
        draw.mat.set_shader_parameter("blend",clampf((tick-warm)/20.,0.,1.) if mode=="blend" else 0.)
        var weight := (fade if draw.kind=="C" else 1.-fade) if mode=="lod" else 1.
        draw.node.visible=weight>0.
        draw.mat.set_shader_parameter("coverage",weight)

func clear_lab() -> void:
    draws.clear()
    super.clear_lab()

func run() -> void:
    initialize_lab()
    run_name=OS.get_cmdline_user_args()[0]
    version=run_name.right(1)
    if run_name.begins_with("cost"):
        warm=14
        samples=48
        await bench(100,"phase")
        await bench(100,"shadow")
        if version=="D":await bench(100,"lod")
    elif run_name=="limitB":
        await bench(10000,"phase")
        for n: int in [500,1000,2000,5000,10000]:
            await bench(n,"crowd")
    elif run_name.begins_with("test"):
        configure(6,"crowd")
        populate()
        advance_frame(2)
        await RenderingServer.frame_post_draw
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(target+run_name+".png")
    elif run_name.begins_with("normal"):
        await bench(100,"phase")
    else:
        for n: int in [1,10,100,500,1000,2000,5000,10000]:
            await bench(n,"phase")
            if version=="B" and n>=5000:break
        for tag: String in ["sync","profiles","outfits","different","gear","crowd","pan","hidden"]:
            await bench(100,tag)
        if version=="B":await bench(100,"blend")
        if version=="D":await bench(100,"lod")
        if version!="B":
            for n: int in [500,1000,2000,5000,10000]:
                await bench(n,"crowd")
    quit()
