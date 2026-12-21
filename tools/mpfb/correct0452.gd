extends "res://equipment_gpu045.gd"

const EXTRA := ["reference","raise120","armsR12","elbow","rise06","cross08","swing03","squat_twist08"]
const MORPH := """
uniform sampler2D changes : filter_nearest, repeat_disable;
uniform sampler2D factors : filter_nearest, repeat_disable;
uniform sampler2D remap : filter_nearest, repeat_disable;
uniform int channels;
uniform int stride_rows;
"""
const APPLY_SHAPES := """
    ivec2 uv=ivec2(VERTEX_ID%2048,VERTEX_ID/2048);
    int address=int(texelFetch(remap,uv,0).r);
    uv=ivec2(address%512,address/512);
    for(int j=0;j<channels && address>=0;j++){
        float f=texelFetch(factors,ivec2(j,int(idx)),0).r;
        if(f==0.0){continue;}
        int line=uv.y+2*j*stride_rows;
        VERTEX+=f*texelFetch(changes,ivec2(uv.x,line),0).xyz;
        NORMAL+=f*texelFetch(changes,ivec2(uv.x,line+stride_rows),0).xyz;
    }
"""
var folder := ProjectSettings.globalize_path("res://../corrections_review/")
var corrected := true
var extended_keys: Array = []
var correction_shader: Shader
var textures := {}
var sizes := {}
var source_frames: Dictionary
var signatures := {}
var groups := {}
var held: WeakRef
var dump := false

func bake_palette() -> void:
    super.bake_palette()
    source_frames=data("motion").frames
    var image := palette.get_image()
    for clip: String in CLIPS:
        extended_keys.append_array(registry.clips[clip].keys)
    for code: String in EXTRA:
        for j in names.size():
            var t: Array=source_frames[code].transforms[names[j]]
            store_bone(image,j,extended_keys.size(),Transform3D(vec(t[0]),vec(t[1]),vec(t[2]),vec(t[3])))
        extended_keys.append(code)
    assert(extended_keys.size()==capacity)
    palette.update(image)

func store_bytes(path: String, bytes: PackedByteArray) -> void:
    var file:=FileAccess.open(folder+"data/"+path,FileAccess.WRITE)
    file.store_buffer(bytes)

func pack_shapes(id: String, part: MeshInstance3D, mat: ShaderMaterial, base: Array) -> void:
    var shapes: Array=part.mesh.surface_get_blend_shape_arrays(0)
    var vertices: int=base[0].size()
    var remap:=Image.create_empty(2048,ceili(vertices/2048.),false,Image.FORMAT_RF)
    remap.fill(Color(-1,0,0))
    var active:=PackedInt32Array()
    assert(part.mesh.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_NORMALIZED)
    for i in vertices:
        for shape: Array in shapes:
            if shape[0][i]!=base[0][i] or shape[1][i]!=base[1][i]:
                remap.set_pixel(i%2048,i/2048,Color(active.size(),0,0))
                active.append(i)
                break
    var height:=maxi(1,ceili(active.size()/512.))
    var image:=Image.create_empty(512,2*height*shapes.size(),false,Image.FORMAT_RGBAF)
    var weights:=Image.create_empty(shapes.size(),capacity,false,Image.FORMAT_RF)
    for j in shapes.size():
        var label: String=part.mesh.get_blend_shape_name(j)
        for t in capacity:
            weights.set_pixel(j,t,Color(profiles[id.left(1)].channels[extended_keys[t]][label],0,0))
        for attribute in 2:
            var points: PackedVector3Array=shapes[j][attribute]
            assert(points.size()==vertices)
            for address in active.size():
                var i:=active[address]
                var delta: Vector3=points[i]-base[attribute][i]
                assert(delta.is_finite())
                image.set_pixel(address%512,(2*j+attribute)*height+address/512,Color(delta.x,delta.y,delta.z,0))
    if not correction_shader:
        correction_shader=Shader.new()
        correction_shader.code=mat.shader.code.replace("void vertex(){",MORPH+"void vertex(){").replace("VERTEX=(current",APPLY_SHAPES+"VERTEX=(current")
    mat.shader=correction_shader
    mat.set_shader_parameter("bones",palette)
    mat.set_shader_parameter("style",.5)
    mat.set_shader_parameter("stride_rows",height)
    mat.set_shader_parameter("channels",shapes.size())
    for key in ["changes","factors","remap"]:
        var tex:=image if key=="changes" else (weights if key=="factors" else remap)
        var bytes:=tex.get_data()
        var hash_ctx:=HashingContext.new()
        hash_ctx.start(HashingContext.HASH_SHA256)
        hash_ctx.update(bytes)
        var digest:=hash_ctx.finish().hex_encode()
        if not textures.has(digest):
            textures[digest]=ImageTexture.create_from_image(tex)
            sizes[digest]=bytes.size()
            if dump:store_bytes(digest,bytes)
        mat.set_shader_parameter(key,textures[digest])
        signatures[id+"_"+part.name+"_"+key]=digest

func bone_parts(id: String) -> Array:
    var result:=super.bone_parts(id)
    var a:=actor(id)
    var index:=0
    var meta: Dictionary={}
    for part: MeshInstance3D in a.node.find_children("*","MeshInstance3D"):
        var base:=part.mesh.surface_get_arrays(0)
        var mat: ShaderMaterial=result[index][1]
        var arrays: Array=result[index][0].surface_get_arrays(0)
        index+=1
        var panel:=part.name in [&"Hem",&"Cape"]
        if panel:
            var mapping: Image=mat.get_shader_parameter("mapping").get_image()
            for t in capacity:
                var key: String=extended_keys[t]
                var row: int=a.row.samples[key]
                assert(row>=0 and row<a.row.cache_bytes/25600)
                mapping.set_pixel(t,0,Color(row,0,0))
            mat.set_shader_parameter("mapping",ImageTexture.create_from_image(mapping))
            if dump:store_bytes(id+".map",mapping.get_data())
        elif corrected and part.get_blend_shape_count()>0:
            pack_shapes(id,part,mat,base)
        if dump and corrected:
            var key:=id+"_"+String(part.name)
            var labels: Array=[]
            var file:=FileAccess.open(folder+"data/"+key,FileAccess.WRITE)
            for channel in [0,1,Mesh.ARRAY_INDEX]:
                file.store_buffer(base[channel].to_byte_array())
            if panel:
                file.store_buffer(base[Mesh.ARRAY_TEX_UV].to_byte_array())
            else:
                file.store_buffer(arrays[Mesh.ARRAY_CUSTOM0].to_byte_array())
                file.store_buffer(arrays[Mesh.ARRAY_CUSTOM1].to_byte_array())
                for shape: Array in part.mesh.surface_get_blend_shape_arrays(0):
                    labels.append(part.mesh.get_blend_shape_name(labels.size()))
                    for attr in 2:file.store_buffer(shape[attr].to_byte_array())
            meta[part.name]=[base[0].size(),base[Mesh.ARRAY_INDEX].size(),labels,panel]
    a.node.free()
    if dump and corrected:groups[id]=meta
    return result

func populate() -> void:
    super.populate()
    var materials: Dictionary={}
    for draw in draws:
        materials[draw.mat]=true
        assert(draw.node.multimesh.mesh!=null)
    held=weakref(draws[0].node)
    groups[str(count)]=[draws.size(),materials.size()]

func run() -> void:
    initialize_lab()
    capacity+=EXTRA.size()
    version="B"
    run_name=OS.get_cmdline_user_args()[0]
    corrected=run_name.begins_with("on")
    samples=36
    warm=14
    for n: int in [1,100,500,1000]:
        await bench(n,"phase")
        assert(held.get_ref()==null)
        await bench(n,"crowd")
        assert(held.get_ref()==null)
    FileAccess.open(folder+run_name+".json",FileAccess.WRITE).store_string(JSON.stringify([sizes,groups,signatures]))
    quit()
