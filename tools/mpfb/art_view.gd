extends SceneTree

var camera := Camera3D.new()
var target := ProjectSettings.globalize_path("res://../frames/")
var report := {}
const LIGHT := """
shader_type spatial;
render_mode unshaded;
uniform float style;
uniform sampler2D iris : source_color;
uniform bool eyes;
void fragment(){
    vec3 n = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
    float d = dot(n, normalize(vec3(-0.5,0.7,0.75)));
    float smooth_light = 0.53+0.52*max(0.0,d)+0.10*n.y;
    float toon = 0.50+0.34*smoothstep(0.04,0.10,d)+0.22*smoothstep(.72,.80,d);
    float power = mix(smooth_light,toon,style);
    vec3 base = eyes ? texture(iris,UV).rgb : COLOR.rgb;
    vec3 lit = base * mix(vec3(0.98,0.85,0.96),vec3(1.05,1.01,0.95),clamp(d,0.,1.))*power;
    float rim = pow(1.-clamp(NORMAL.z,0.,1.),4.)*max(0.,n.x);
    lit += vec3(.12,.115,.10)*rim;
    ALBEDO = OUTPUT_IS_SRGB ? pow(max(lit,vec3(0.0)),vec3(1./2.2)) : lit;
}
"""

func _initialize() -> void:
    run.call_deferred()

func vec(a: Array) -> Vector3:
    return Vector3(a[0],a[1],a[2])

func shot(label: String, angle: float, elevation: float, height: float, span: float) -> void:
    camera.size = span
    var focus := Vector3(0,height,0.05 if span < 1 else 0.)
    camera.position = focus + Vector3.BACK.rotated(Vector3.RIGHT,-deg_to_rad(elevation)).rotated(Vector3.UP,deg_to_rad(angle))*4
    camera.look_at(focus)
    await process_frame
    await RenderingServer.frame_post_draw
    assert(root.get_texture().get_image().save_png(target+label+".png")==OK)

func run() -> void:
    root.size = Vector2i(900,900)
    root.msaa_3d = Viewport.MSAA_4X
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    root.add_child(camera)
    camera.environment = Environment.new()
    camera.environment.background_mode = Environment.BG_COLOR
    camera.environment.background_color = Color("c6cfd7")
    camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    camera.environment.ambient_light_color = Color.WHITE
    camera.environment.ambient_light_energy = 0.57
    var light := DirectionalLight3D.new()
    root.add_child(light)
    light.look_at(Vector3(.5,-.7,-.75))
    var shader := Shader.new()
    shader.code = LIGHT
    var frames: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(target+"../sources/transfer.json")).frames
    for id: String in ["A","B","C"]:
        var scene := load("res://"+id+".glb") as PackedScene
        var model := scene.instantiate() as Node3D
        root.add_child(model)
        await process_frame
        var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
        assert(rig.get_bone_count()==53)
        var order: Array[int] = []
        order.append_array(rig.get_parentless_bones())
        var pos := 0
        while pos < order.size():
            order.append_array(rig.get_bone_children(order[pos]))
            pos += 1
        for node: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var imported := node.mesh.surface_get_material(0) as StandardMaterial3D
            print(node.name," vertex albedo ",imported.vertex_color_use_as_albedo)
            if node.name != &"EyeMesh":
                imported.vertex_color_use_as_albedo = true
        await shot(id+"raw",0,0,1.625,.36)
        var meshes := {}
        for node: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var mat := node.mesh.surface_get_material(0) as StandardMaterial3D
            var arr := node.mesh.surface_get_arrays(0)
            var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
            var count: int = arr[Mesh.ARRAY_VERTEX].size()
            assert(weights.size()==count*4)
            var err := 0.
            for i in range(0,weights.size(),4):
                err = maxf(err,absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.))
            print(id,node.name," ",count," ",mat," ",err)
            assert(err<.0001)
            var m := ShaderMaterial.new()
            m.shader = shader
            m.set_shader_parameter("style","ABC".find(id)*.5)
            if node.name == &"EyeMesh":
                assert(mat.albedo_texture!=null)
                m.set_shader_parameter("iris",mat.albedo_texture)
                m.set_shader_parameter("eyes",true)
            else:
                assert(arr[Mesh.ARRAY_COLOR]!=null)
            meshes[node.name] = [count,arr[Mesh.ARRAY_INDEX].size()/3,err]
            node.material_override = m
        assert(meshes.size()==4)
        report[id] = meshes
        for label: String in {"front":0,"side":-90,"back":180,"angle":-45,"iso":-45}:
            var degrees: float = {"front":0,"side":-90,"back":180,"angle":-45,"iso":-45}[label]
            await shot(id+label,degrees,35 if label=="iso" else 0,.89,1.9)
            if label!="iso":
                await shot(id+"face"+label,degrees,0,1.625,.36)
        for i in 36:
            await shot(id+"spin%02d"%i,-i*10,5,.89,1.9)
        for label: String in ["lift5","walk04","rise06"]:
            var frame: Dictionary = frames[label]
            model.position.y = frame.offset
            for index in order:
                var columns: Array = frame.transforms[rig.get_bone_name(index)]
                var delta := Transform3D(vec(columns[0]),vec(columns[1]),vec(columns[2]),vec(columns[3]))
                rig.set_bone_global_pose(index,delta*rig.get_bone_global_rest(index))
            await shot(id+label,-40,0,.91,2.1)
        model.queue_free()
        await process_frame
    FileAccess.open(target+"../manifests/import.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    quit()
