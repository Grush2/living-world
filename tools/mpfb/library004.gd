extends "res://garment_view.gd"

var registry: Dictionary
var library := AnimationLibrary.new()
var paint := Shader.new()
var plain := ShaderMaterial.new()
var shared := {}
var profiles := {}
var props: Array[MeshInstance3D]=[]
var sockets := {}
var events: Array=[]
var expected: Dictionary
var worst := 0.
var rotation_error := 0.
var count_checks := 0
var mounts: Dictionary={}
var objects := {}

func setup() -> void:
    root.add_child(camera)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.environment=Environment.new()
    camera.environment.background_mode=Environment.BG_COLOR
    camera.environment.background_color=Color("c6cfd7")
    paint.code=LIGHT
    plain.shader=paint
    plain.set_shader_parameter("style",.5)
    registry=data("registry")
    sockets=data("contract").grips
    mounts=data("contract").get("mounts",{})
    var src: Node=(load("res://Library.glb") as PackedScene).instantiate()
    var player := src.find_children("*","AnimationPlayer")[0] as AnimationPlayer
    print(player.get_animation_list())
    for k: String in registry.clips:
        var spec: Dictionary=registry.clips[k]
        var anim := player.get_animation(k)
        assert(absf(anim.length-spec.duration)<.001)
        anim.loop_mode=Animation.LOOP_LINEAR if spec.loop else Animation.LOOP_NONE
        assert(library.add_animation(k,anim)==OK)
    src.free()
    for p: String in ["A","B","C"]:
        profiles[p]=data(p)

func actor(id: String) -> Dictionary:
    var model := (load("res://"+id+".glb") as PackedScene).instantiate() as Node3D
    root.add_child(model)
    model.position.y=.009
    var rig := model.find_children("*","Skeleton3D")[0] as Skeleton3D
    assert(rig.get_bone_count()==53)
    var player := AnimationPlayer.new()
    model.add_child(player)
    player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    assert(player.add_animation_library("",library)==OK)
    var row: Dictionary=profiles[id.left(1)].models[id]
    var vat: ShaderMaterial
    var shapes: Array=[]
    for part: MeshInstance3D in model.find_children("*","MeshInstance3D"):
        part.material_override=plain
        if part.name==&"EyeMesh":
            var eyes := plain.duplicate() as ShaderMaterial
            eyes.set_shader_parameter("eyes",true)
            eyes.set_shader_parameter("iris",(part.mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture)
            part.material_override=eyes
        if part.name in [&"Hem",&"Cape"]:
            if not shared.has(id):
                shared[id]=cache_material(id,row)
            vat=shared[id].duplicate()
            part.material_override=vat
            part.extra_cull_margin=1.
        for j in part.get_blend_shape_count():
            shapes.append([part,j,part.mesh.get_blend_shape_name(j)])
    return {"node":model,"rig":rig,"player":player,"vat":vat,"row":row,"shapes":shapes,"profile":profiles[id.left(1)]}

func sample(a: Dictionary,k: String,i: int) -> void:
    var player: AnimationPlayer=a.player
    if player.current_animation!=k:
        player.play(k,0)
    player.seek(i/24.,true)
    var key: String=registry.clips[k].keys[i]
    if a.vat:
        a.vat.set_shader_parameter("sample_row",a.row.samples[key])
    for s: Array in a.shapes:
        s[0].set_blend_shape_value(s[1],a.profile.channels[key][s[2]])

func socket(a: Dictionary,side: String) -> Transform3D:
    var m: Array=sockets[side]
    var rig: Skeleton3D=a.rig
    return rig.get_bone_global_pose(rig.find_bone("hand_"+side))*Transform3D(Basis(vec(m[0]),vec(m[1]),vec(m[2])).transposed(),Vector3(m[0][3],m[1][3],m[2][3]))

func prop(size: Vector3) -> MeshInstance3D:
    var p := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size=size
    p.mesh=box
    var mat := StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color=Color("c17728")
    p.material_override=mat
    root.add_child(p)
    return p

func contact(a: Dictionary,side: String,tag: String) -> Transform3D:
    var m: Array=mounts[side][tag]
    return socket(a,side)*Transform3D(Basis(vec(m[0]),vec(m[1]),vec(m[2])).transposed(),Vector3(m[0][3],m[1][3],m[2][3]))

func make_handles() -> void:
    for side: String in ["l","r"]:
        for tag: String in ["thin","thick","box","orb","bar","medium","check32","check42"]:
            var item := prop(Vector3(.028,.056,.028))
            if tag=="orb":
                var sphere := SphereMesh.new()
                sphere.radius=.032
                sphere.height=.064
                item.mesh=sphere
            elif tag!="box":
                var cylinder := CylinderMesh.new()
                cylinder.top_radius=.017 if tag=="bar" else (.014 if tag=="thin" else (.0185 if tag=="medium" else .023))
                if tag in ["check32","check42"]:
                    cylinder.top_radius=.016 if tag=="check32" else .021
                cylinder.bottom_radius=cylinder.top_radius
                cylinder.height=.64 if tag=="bar" else .23
                item.mesh=cylinder
            objects[side+tag]=item
            item.hide()

func show_handles(a: Dictionary,k: String,i: int) -> float:
    for item: MeshInstance3D in objects.values():
        item.hide()
    var tag := k.trim_prefix("demo_")
    if k in ["under","mixed"]:
        tag="bar"
    if k in ["pickup","carry"]:
        tag="orb"
    if k=="use" and i>=6 and i<=24:
        tag="thin"
    if not objects.has("r"+tag):
        return 0.
    for side: String in ["r","l"]:
        if side=="l" and not k.begins_with("demo_"):
            continue
        var m := contact(a,side,tag)
        var obj: MeshInstance3D=objects[side+tag]
        obj.show()
        if tag=="bar":
            # Fixed local secondary handle offset, calibrated at the first key.
            if i==0:
                a.secondary=m.affine_inverse()*contact(a,"l","bar").origin
            obj.transform=a.node.transform*m
            obj.position+=obj.basis*(a.secondary*.5)
            return (m*a.secondary).distance_to(contact(a,"l","bar").origin)
        if k=="pickup" and (i<16 or (i>32 and not registry.clips.has("carry"))):
            sample(a,k,16)
            m=contact(a,side,tag)
            sample(a,k,i)
        obj.transform=a.node.transform*m
    return 0.

func verify(a: Dictionary,key: String) -> void:
    var rig: Skeleton3D=a.rig
    for j in 53:
        var m: Array=expected[key].transforms[rig.get_bone_name(j)]
        var ref := Transform3D(vec(m[0]),vec(m[1]),vec(m[2]),vec(m[3]))*rig.get_bone_global_rest(j)
        var pose := rig.get_bone_global_pose(j)
        assert(pose.is_finite())
        var err := pose.origin.distance_to(ref.origin)
        if err>worst and err>.001:
            print("peak ",key," ",rig.get_bone_name(j)," ",err)
        worst=maxf(worst,err)
        rotation_error=maxf(rotation_error,pose.basis.get_rotation_quaternion().angle_to(ref.basis.get_rotation_quaternion()))
        count_checks+=1
    for s: String in ["l","r"]:
        var grip := socket(a,s)
        worst=maxf(worst,grip.origin.distance_to(vec(a.profile.anchors[key][s])))
        assert(absf(grip.basis.determinant()-1)<.001)

func run() -> void:
    setup()
    root.size=Vector2i(512,512)
    root.msaa_3d=Viewport.MSAA_4X
    expected=data("motion").frames
    var item := prop(Vector3(.032,.032,.36))
    var bar := prop(Vector3(.61,.033,.033))
    var stone := prop(Vector3(.095,.184,.095))
    var aux := 0.
    if not mounts.is_empty():
        make_handles()
    for p: String in ["B","A","C"]:
        for category: String in ["fitted","loose","skirt","tunic","cloak"]:
            var id := p+category
            var a := actor(id)
            var rig: Skeleton3D=a.rig
            var base := Transform3D.IDENTITY
            var anchor := Vector3.ZERO
            for k: String in registry.clips:
                var spec: Dictionary=registry.clips[k]
                for i in spec.keys.size():
                    sample(a,k,i)
                    var key: String=spec.keys[i]
                    verify(a,key)
                    if id=="Bfitted":
                        for event: Array in spec.events:
                            if event[0]==i:
                                events.append([k,i,event[1]])
                    item.visible=k=="use" and mounts.is_empty()
                    stone.visible=k=="pickup" and mounts.is_empty()
                    bar.visible=k=="bar" and mounts.is_empty()
                    if not mounts.is_empty():
                        aux=maxf(aux,show_handles(a,k,i))
                        if id=="Bfitted" and (k.begins_with("demo_") or k in ["pickup","bar","under","mixed","use","idle","walk","run","crouch","down","up"]):
                            var focus := a.node.position as Vector3
                            focus+=socket(a,"r").origin
                            await shot(key+"near",-57,-8,0,.39,focus)
                            if (k.begins_with("demo_") and i==0) or (k in ["bar","under","mixed"] and i==12):
                                await shot(key+"palm",110,-38,0,.33,focus)
                                await shot(key+"thumb",12,49,0,.33,focus)
                                await shot(key+"lpalm",-110,-38,0,.33,a.node.position+socket(a,"l").origin)
                                await shot(key+"lthumb",-12,49,0,.33,a.node.position+socket(a,"l").origin)
                                await shot(key+"left",57,-8,0,.39,a.node.position+socket(a,"l").origin)
                    var hand := socket(a,"r")
                    if item.visible:
                        item.transform=a.node.transform*hand
                    if stone.visible:
                        var grab := vec(a.profile.anchors.pickup_24.r)
                        stone.position=a.node.position+(hand.origin if i>=24 else Vector3(grab.x,.083,grab.z))
                    if bar.visible:
                        if i==0:
                            base=hand.affine_inverse()*Transform3D(Basis.IDENTITY,hand.origin.lerp(socket(a,"l").origin,.5))
                            anchor=(hand*base).affine_inverse()*socket(a,"l").origin
                        bar.transform=a.node.transform*hand*base
                        aux=maxf(aux,(hand*base*anchor).distance_to(socket(a,"l").origin))
                    if i==0 or i==spec.keys.size()/2:
                        await shot(id+"_"+key,45,35,.88,2.1)
                    if p=="B" and (category=="fitted" or k in ["walk","run","down","up","pickup","walkTorun"] or (not mounts.is_empty() and ("To" in k or k=="idle"))):
                        await shot(id+"_"+key+"side",65 if k!="bar" else 15,8,.866,2.02)
                    if category=="fitted" and k in ["idle","walk","run","bar","under","mixed","pickup","use","down","crouch","up"]:
                        await shot(id+"_"+key+"front",15,5,.866,2.02)
            for code: String in ["reference","raise120","elbow","armsR12","swing03","swing09","cross08","rise06","reach5"]:
                if category!="fitted":
                    continue
                a.player.stop()
                if registry.clips.walk.version==6:
                    for shape: Array in a.shapes:
                        shape[0].set_blend_shape_value(shape[1],a.profile.channels[code][shape[2]])
                for obj: MeshInstance3D in objects.values():
                    obj.hide()
                var order := rig.get_parentless_bones()
                for j in 53:
                    var idx: int=order[j]
                    order.append_array(rig.get_bone_children(idx))
                    var c: Array=expected[code].transforms[rig.get_bone_name(idx)]
                    rig.set_bone_global_pose(idx,Transform3D(vec(c[0]),vec(c[1]),vec(c[2]),vec(c[3]))*rig.get_bone_global_rest(idx))
                await shot(id+"_"+code,0,0,1.32,1.28)
            a.node.free()
            print(id," ",worst," ",rotation_error)
    FileAccess.open(target+"../play.json",FileAccess.WRITE).store_string(JSON.stringify({"bones":count_checks,"max_m":worst,"max_angle":rotation_error,"secondary_m":aux,"events":events}))
    quit()
