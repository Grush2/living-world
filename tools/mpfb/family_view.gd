extends "res://v03_view.gd"

# A small projected normal map in bind space. Same positions and weights in both shots.
const DETAIL := """
uniform sampler2D relief : filter_linear_mipmap;
uniform bool detail = false;
uniform bool partial = false;
varying vec3 rest_pos;
void vertex(){rest_pos=VERTEX;}
void fragment(){
    if(partial && rest_pos.y>1.675){discard;}
"""
const APPLY := """
    if(detail && rest_pos.z>.075 && rest_pos.y>1.025 && rest_pos.y<1.416 && abs(rest_pos.x)<.182){
        vec2 uv=vec2(rest_pos.x/.364+.5,(rest_pos.y-1.025)/.391);
        vec3 bump=texture(relief,uv).rgb*2.-1.;
        n=normalize(n+vec3(bump.xy,0.)*max(0.,n.z));
    }
    float d = dot"""

func height(x: float,y: float) -> float:
    var h := 0.
    for side: float in [-1.,1.]:
        var p := Vector2((x-side*.43)/.42,(y-.41)/.31)
        h += .82*exp(-p.length_squared()*2.)
        for k in 3:
            p = Vector2((x-side*.18)/.23,(y+.75-k*.31)/.17)
            h += .32*exp(-p.length_squared()*1.7)
    return h

func normal_map() -> ImageTexture:
    var im := Image.create(256,256,false,Image.FORMAT_RGB8)
    for i in 256:
        for j in 256:
            var x := i/128.-1.
            var y := j/128.-1.
            var n := Vector3(height(x-.01,y)-height(x+.01,y),height(x,y-.01)-height(x,y+.01),.24).normalized()
            im.set_pixel(i,j,Color(.5+n.x*.5,.5+n.y*.5,.5+n.z*.5))
    im.generate_mipmaps()
    return ImageTexture.create_from_image(im)

func marker(a: Vector3,b: Vector3,color: Color) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(.026,.026,a.distance_to(b))
    item.mesh = box
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = color
    item.material_override = mat
    root.add_child(item)
    item.position = (a+b)*.5
    item.look_at(b,Vector3.RIGHT if absf((a-b).normalized().y)>.94 else Vector3.UP)
    return item

func data(path: String) -> Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(target+"../"+path+".json"))

func run() -> void:
    root.size=Vector2i(850,850)
    root.msaa_3d=Viewport.MSAA_4X
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    root.add_child(camera)
    camera.environment=Environment.new()
    camera.environment.background_mode=Environment.BG_COLOR
    camera.environment.background_color=Color("c6cfd7")
    var relief := normal_map()
    var shader := Shader.new()
    shader.code=LIGHT.replace("void fragment(){",DETAIL).replace("float d = dot",APPLY)
    var frames: Dictionary=data("build/motion").frames
    var palette := data("manifests/palette")
    var contract := data("manifests/contract")
    for id: String in ["Abase","Bbase","Cbase","Bface","Bhair","Bboth","A01","B01","C01","A04","B04","C04","newAbase","newBboth","newC04","oldAbase","oldBboth","oldC04"]:
        var key := id.trim_prefix("new").trim_prefix("old")
        var row := data("manifests/model_"+key)
        var scene := load("res://"+id+".glb") as PackedScene
        var model := scene.instantiate() as Node3D
        root.add_child(model)
        await process_frame
        var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
        var order: Array[int]=[]
        order.append_array(rig.get_parentless_bones())
        var pos := 0
        while pos<order.size():
            order.append_array(rig.get_bone_children(order[pos]))
            pos+=1
        assert(order.size()==53)
        var mats := {}
        var meshes := {}
        for node: MeshInstance3D in model.find_children("*","MeshInstance3D"):
            var mat := node.mesh.surface_get_material(0) as StandardMaterial3D
            var arr := node.mesh.surface_get_arrays(0)
            var w: PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
            var count: int=arr[Mesh.ARRAY_VERTEX].size()
            assert(w.size()==count*4)
            var err := 0.
            for i in range(0,w.size(),4):
                err=maxf(err,absf(w[i]+w[i+1]+w[i+2]+w[i+3]-1.))
            assert(err<.0001)
            var m := ShaderMaterial.new()
            m.shader=shader
            m.set_shader_parameter("style",palette["2" if id.begins_with("new") else "1"].style)
            m.set_shader_parameter("relief",relief)
            if node.name==&"EyeMesh":
                assert(mat.albedo_texture!=null)
                m.set_shader_parameter("iris",mat.albedo_texture)
                m.set_shader_parameter("eyes",true)
            else:
                assert(arr[Mesh.ARRAY_COLOR]!=null)
            node.material_override=m
            mats[node.name]=m
            meshes[node.name]=[count,arr[Mesh.ARRAY_INDEX].size()/3,err]
        print(id," ",meshes.keys())
        report[id]=meshes
        await shot(id,0,0,.89,1.91)
        if id==key:
            await shot(id+"iso",-45,35,.89,1.91)
            await shot(id+"face",0,0,1.625,.345,Vector3(0,0,.05))
            if id in ["Bbase","Bboth"]:
                var hair := model.find_child("Hair",true,false) as MeshInstance3D
                hair.hide()
                await shot(id+"hidden",-40,0,1.625,.345,Vector3(0,0,.05))
                hair.show()
                mats.Hair.set_shader_parameter("partial",true)
                await shot(id+"partial",-40,0,1.625,.345,Vector3(0,0,.05))
                mats.Hair.set_shader_parameter("partial",false)
                await shot(id+"flat",0,0,1.225,.47)
                mats.Fixed.set_shader_parameter("detail",true)
                await shot(id+"map",0,0,1.225,.47)
                mats.Fixed.set_shader_parameter("detail",false)
            for label: String in row.frames:
                var frame: Dictionary=frames[label]
                for part: String in ["Wrap","Cord"]:
                    var cloth := model.find_child(part,true,false) as MeshInstance3D
                    if cloth:
                        assert(cloth.get_blend_shape_count()==2)
                        for j in 2:
                            cloth.set_blend_shape_value(j,frame.bend[j])
                model.position.y=frame.offset
                for index in order:
                    var columns: Array=frame.transforms[rig.get_bone_name(index)]
                    var delta := Transform3D(vec(columns[0]),vec(columns[1]),vec(columns[2]),vec(columns[3]))
                    rig.set_bone_global_pose(index,delta*rig.get_bone_global_rest(index))
                if label=="head":
                    await shot(id+"turned",0,0,1.625,.365,Vector3(0,0,.05))
                await shot(id+label,-36,0,.91,2.1)
                if label in ["reference","carry08","elbow","stride","raise120"]:
                    var points := {}
                    for s: String in ["l","r"]:
                        var grip: Array=contract.grips[s]
                        var local := Vector3(grip[0][3],grip[1][3],grip[2][3])
                        var hand := rig.get_bone_global_pose(rig.find_bone("hand_"+s))
                        points[s]=rig.global_transform*(hand*local)
                        assert(points[s].distance_to(vec(row.frames[label].anchors[s])+model.position)<.0001)
                    var a: Vector3=points.l
                    var b: Vector3=points.r
                    var end := a+a.direction_to(b)*float(row.frames.reference.gap)
                    var markers := [marker(a,end,Color("3e5874")),marker(a-Vector3.UP*.1,a+Vector3.UP*.1,Color("168980")),
                        marker(b-Vector3.UP*.1,b+Vector3.UP*.1,Color("ca5635"))]
                    await shot(id+"grip"+label,-23,18,1.13,1.72)
                    for item: MeshInstance3D in markers:
                        item.queue_free()
        model.queue_free()
        await process_frame
    FileAccess.open(target+"../manifests/import.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    quit()
