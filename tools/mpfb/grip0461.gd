extends "res://validate0456.gd"

var base61:=ProjectSettings.globalize_path("res://../")
var path61:=base61+"technical/"

func save_lod(label: String,value: Variant) -> void:
    FileAccess.open(path61+tag455+label+".json",FileAccess.WRITE).store_string(JSON.stringify(value))

func run() -> void:
    target="G:/GameDev/Assets/Characters/ART-PIPE-004.5/frames/"
    init456()
    tech=path61
    if tag455=="mesh":
        export_surfaces()
        quit()
        return
    if tag455=="old":
        validate6()
        quit()
        return
    design=read61("profiles")
    for k: String in ITEMS:
        stock[k]=meshes[k]
        meshes[k]=tool61(k)
        lengths455[meshes[k]]=meshes[k].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
    if tag455!="before":
        install()
    await process_frame
    if tag455 in ["before","after"]:
        rows456=FileAccess.open(tech+tag455+".jsonl",FileAccess.WRITE)
        for rep in 3:
            for n: int in [1,100,500,1000,2000]:
                await trial6(n,"C",rep,.55,2.)
        await trial6(10000,"B",0,.6,2.)
        changes()
    else:
        await review()
    quit()

var design: Dictionary
var enabled:=false
var grip_img: Image
var grip_tex: ImageTexture
var raw61: Image
var stock: Dictionary={}
var hand_ids: Array[int]=[27,8]
const HAND_CODE:="""
uniform sampler2D hands : filter_nearest, repeat_disable;
uniform int bank_offset=0;
mat4 contact(int i,int frame,int row){
    int h=(i>27 && i<=42)?27:((i>8 && i<=23)?8:-1);
    if(h<0)return bone(i,frame);
    int x=(i-h+(h==27?0:16))*3;
    int y=row+bank_offset;
    return bone(h,frame)*transpose(mat4(texelFetch(hands,ivec2(x,y),0),texelFetch(hands,ivec2(x+1,y),0),texelFetch(hands,ivec2(x+2,y),0),vec4(0.,0.,0.,1.)));
}
"""

func read61(file: String) -> Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(path61+file+".json"))

func custom455(u: Dictionary,b: Dictionary) -> Color:
    var c:=super.custom455(u,b)
    if enabled and b.side=="" and surfaces[b.base].label=="Fixed":
        c.g+=64.*u.get("pair",u.gear)
    return c

func family(kind: String) -> String:
    return design.items[kind][0] if kind!="" else "relax"

func add_pair(pair: Array,row: int) -> void:
    for i in 2:
        var digit: Array=design.poses["rl"[i]+pair[i]].local
        for j in 16:store_bone(grip_img,16*i+j,row,matrix_rows(digit[j]))

func install() -> void:
    assert(names[27]=="hand_r" and names[8]=="hand_l")
    raw61=palette_pixels.duplicate()
    grip_img=Image.create_empty(96,32,false,Image.FORMAT_RGBAF)
    for i in design.pairs.size():
        var pair: Array=design.pairs[i]
        add_pair([family(pair[0]),family(pair[1])],i)
    grip_tex=ImageTexture.create_from_image(grip_img)
    var changed: Dictionary={}
    for s: Dictionary in surfaces.values():
        if s.label!="Fixed":continue
        var mat: ShaderMaterial=s.mat
        var sh:=mat.shader
        if not changed.has(sh):
            changed[sh]=true
            var code:=sh.code
            assert(code.contains("mat4 pose("))
            for axis: String in "xyzw":
                code=code.replace("bone(b."+axis+",frame)","contact(b."+axis+",frame,row)")
            sh.code=code.replace("mat4 pose(int frame",HAND_CODE+"mat4 pose(int row,int frame").replace("=pose(int(","=pose(int(INSTANCE_CUSTOM.y/64.),int(").replace("p.z),p.y","p.z),mod(p.y,64.)")
        mat.set_shader_parameter("hands",grip_tex)
    print("SHADERS ",changed.size()," ",catalogue.Bfitted.keys())
    assert(changed.size()>0)
    for kind: String in ITEMS:
        for i in 2:
            var side: String="rl"[i]
            var mount:=matrix_rows(design.poses[side+family(kind)].mount)
            for f in capacity:
                var loc: Transform3D=palette_pose(side,f)*rests["hand_"+side].affine_inverse()*mount
                if extended_keys[f].begins_with("bar_") and kind in ["staff","spear"]:
                    var duo: Dictionary=design.bar[extended_keys[f]+kind+side]
                    loc=matrix_rows(duo.mount)
                store_bone(attachment_image,0,item_start[side+kind]+f,loc)
    for f in capacity:
        if extended_keys[f].begins_with("bar_"):
            var bar61: Dictionary=design.bar[extended_keys[f]+"staffr"]
            for i in 2:
                var side:String="rl"[i]
                store_bone(palette_pixels,hand_ids[i],f,matrix_rows(bar61.wrist[i])*palette_pose(side,f)*rests["hand_"+side].affine_inverse())
    palette.update(palette_pixels)
    attachment_texture.update(attachment_image)
    enabled=true

func changes() -> void:
    setup6(1000,"C")
    var measurements: Array=[]
    for j in 2:
        var cost: Array=[]
        for i in 120:
            var u: Dictionary=stored[1]
            var a:=Time.get_ticks_usec()
            if j==0:u.pair=1 if i%2 else 6
            else:
                u.gear=1 if i%2 else 6
                u.pair=u.gear
            refresh455(1,true)
            flush455()
            cost.append(Time.get_ticks_usec()-a)
        measurements.append(cost)
    save_lod("cost",{"microseconds":measurements,"bat":palette_pixels.get_data_size(),"items":attachment_image.get_data_size(),"extra":grip_img.get_data_size() if enabled else 0})


func block(st: SurfaceTool,size: Vector3,pos: Vector3) -> void:
    var box:=BoxMesh.new()
    box.size=size
    st.append_from(box,0,Transform3D(Basis.IDENTITY,pos))

func tool61(kind: String,diameter:=0.) -> Mesh:
    if kind=="orb":
        if diameter<=0:return meshes[kind]
        var sphere:=SphereMesh.new()
        sphere.radius=diameter*.5
        sphere.height=diameter
        return sphere
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var spec: Array=design.items[kind]
    var dia:=diameter if diameter>0 else float(spec[0])*.001
    var h:float=spec[1]*.001
    var y:float=spec[2]*.001
    if kind=="sword":
        block(st,Vector3(.02176,.16,.032),Vector3.ZERO)
        block(st,Vector3(.15,.018,.025),Vector3.UP*.08)
        block(st,Vector3(.044,.38,.012),Vector3.UP*.27)
    else:
        var rod:=CylinderMesh.new()
        rod.top_radius=dia*.5
        rod.bottom_radius=dia*.5
        rod.height=h
        rod.radial_segments=16
        rod.rings=1
        st.append_from(rod,0,Transform3D(Basis.IDENTITY,Vector3.UP*y))
    if kind=="shield":
        block(st,Vector3(.022,.32,.21),Vector3.RIGHT*.095)
        for sign61 in [-1,1]:block(st,Vector3(.095,.012,.02),Vector3(.047,sign61*.072,0))
    if kind in ["hammer","axe"]:
        block(st,Vector3(.145,.065,.057),Vector3(.04 if kind=="axe" else 0.,y+h*.5-.035,0))
    if kind=="spear":block(st,Vector3(.04,.09,.019),Vector3.UP*(y+h*.5))
    return st.commit()


# Preserve Godot's actual vertex order (it can differ from raw glTF).
func export_surfaces() -> void:
    for p: String in ["A","B","C"]:
        var key: String=catalogue[p+"fitted"].Fixed
        for level in 4:
            var mesh: Mesh=surfaces[lookup[key][level]].mesh
            var a:=mesh.surface_get_arrays(0)
            var file:=FileAccess.open(path61+p+str(level)+".surface",FileAccess.WRITE)
            file.store_32(a[0].size())
            for channel in [0,Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM1,Mesh.ARRAY_INDEX]:
                file.store_buffer(a[channel].to_byte_array())
            file.close()
var capture61: Dictionary
var actors61: Dictionary={}
var counters: Dictionary={}
var trans_log: Array=[]
var body_nodes: Dictionary={}
var render_items: Array=[]
var item_cache: Dictionary={}

func check61(key: String,ok: bool,err:=0.) -> void:
    if not counters.has(key):counters[key]=[0,0,0.]
    counters[key][0]+=1
    if not ok:counters[key][1]+=1
    counters[key][2]=maxf(counters[key][2],err)

func read_bat(img: Image,j: int,f: int) -> Transform3D:
    var a:=img.get_pixel(3*j,f)
    var b:=img.get_pixel(3*j+1,f)
    var c:=img.get_pixel(3*j+2,f)
    return Transform3D(Basis(Vector3(a.r,b.r,c.r),Vector3(a.g,b.g,c.g),Vector3(a.b,b.b,c.b)),Vector3(a.a,b.a,c.a))

func compare61(key: String,x: Transform3D,y: Transform3D) -> void:
    var err:=x.origin.distance_to(y.origin)
    var delta:=x.basis.orthonormalized().transposed()*y.basis.orthonormalized()
    var angle:=atan2(Vector3(delta.y.z-delta.z.y,delta.z.x-delta.x.z,delta.x.y-delta.y.x).length(),delta.x.x+delta.y.y+delta.z.z-1.)
    check61(key+"_mm",err<=POSITION_LIMIT and x.is_finite(),err*1000.)
    check61(key+"_rad",angle<=ANGLE_LIMIT and absf(x.basis.determinant()-1.)<.001,angle)

func reference61() -> void:
    for p: String in ["A","B","C"]:
        var a:=actor(p+"fitted")
        actors61[p]=a
        a.node.hide()
        var rig: Skeleton3D=a.rig
        check61("rig",rig.get_bone_count()==53)
        for c: String in ["idle","walk","run","down","up","crouch","use","pickup","bar","under","mixed"]:
            for f in registry.clips[c].keys.size():
                sample(a,c,f)
                rig.force_update_all_bone_transforms()
                var code: String=registry.clips[c].keys[f]
                for i in 2:
                    var side: String="rl"[i]
                    var bone:=hand_ids[i]
                    var wrist:=rig.get_bone_global_pose(rig.find_bone(names[bone]))
                    var src: Array=source_frames[code].transforms[names[bone]]
                    var gpu:=read_bat(raw61,bone,slots[c]+f) if slots.has(c) else Transform3D(vec(src[0]),vec(src[1]),vec(src[2]),vec(src[3]))
                    var ref_skin: Transform3D=wrist*rests[names[bone]].affine_inverse()
                    var world:=Transform3D(Basis(Vector3.UP,f*.16),Vector3(1.,.009,-2.))
                    compare61("wrist"+p,world*gpu*rests[names[bone]],world*wrist)
                    for k: String in ITEMS:
                        var mount:=matrix_rows(design.poses[side+family(k)].mount)
                        var loc:=gpu*mount
                        var expected61: Transform3D=ref_skin*mount
                        if slots.has(c):loc=decoded(item_start[side+k]+slots[c]+f)
                        if c=="bar" and k in ["spear","staff"]:
                            var dual: Dictionary=design.bar[code+k+side]
                            var other: String="rl"[1-i]
                            var tip: String="hand_"+other
                            var support: Transform3D=matrix_rows(dual.wrist[1-i])*rig.get_bone_global_pose(rig.find_bone(tip))*rests[tip].affine_inverse()*matrix_rows(design.poses[other+family(k)].mount)
                            expected61=matrix_rows(dual.wrist[i])*expected61
                            expected61.origin=(expected61.origin+support.origin)*.5
                            if expected61.basis.y.x<0:
                                expected61.basis.x*=-1
                                expected61.basis.y*=-1
                        compare61("item"+p,world*loc,world*expected61)
                    if c in ["bar","mixed","under"]:
                        for k: String in ["staff","spear"]:
                            var duo: Dictionary=design.bar[code+k+side]
                            var m:=matrix_rows(duo.mount)
                            for h in 2:
                                var n: String=names[hand_ids[h]]
                                var ref: Transform3D=rig.get_bone_global_pose(rig.find_bone(n))*rests[n].affine_inverse()
                                var target61:=matrix_rows(duo.wrist[h])*ref*matrix_rows(design.poses["rl"[h]+family(k)].mount)
                                var e:=target61.origin.distance_to(m*Vector3(0,duo.span*(.5 if h else -.5),0))
                                check61("lead" if h==i else "support",e<=POSITION_LIMIT,1000*e)
                                check61("shaft",absf(target61.basis.y.dot(m.basis.y))>.99999)
                    for j in 1 if f%4 else 8:
                        var which: int=(j+f)%8
                        var z: String=family(design.pairs[which][i])
                        for b in range(1,16):
                            var rest:=rig.get_bone_global_rest(rig.find_bone(names[bone+b]))
                            compare61("digits",gpu*read_bat(grip_img,i*16+b,which)*rest,ref_skin*matrix_rows(design.poses[side+z].local[b])*rest)

func body61(q: Dictionary,f: int) -> void:
    for node: MultiMeshInstance3D in body_nodes.values():node.hide()
    if q.mode!="gpu":return
    for base: String in catalogue[q.p+"fitted"].values():
        var k: String=lookup[base][int(q.lod)]
        var s: Dictionary=surfaces[k]
        if not body_nodes.has(k):
            spawn_batch(s.mesh,s.mat,1,true)
            body_nodes[k]=group.get_child(-1)
        var piece: MultiMeshInstance3D=body_nodes[k]
        piece.show()
        piece.multimesh.set_instance_transform(0,Transform3D.IDENTITY)
        piece.multimesh.set_instance_custom_data(0,Color(f,1+64*8 if s.label=="Fixed" else 1,0,0))

func show61(q: Dictionary,id: String) -> void:
    for a: Dictionary in actors61.values():a.node.hide()
    var a: Dictionary=actors61[q.p]
    var rig: Skeleton3D=a.rig
    var ordinary: bool=q.mode!="gpu"
    var initial: bool=q.mode=="old"
    a.node.position=Vector3.ZERO
    a.node.visible=ordinary
    var c: String=q.clip
    var i:=int(q.i)
    var code: String=registry.clips[c].keys[i]
    var f:int=slots.get(c,capacity-1)+(i if slots.has(c) else 0)
    if not slots.has(c):
        for j in names.size():
            var src: Array=source_frames[code].transforms[names[j]]
            store_bone(raw61,j,f,Transform3D(vec(src[0]),vec(src[1]),vec(src[2]),vec(src[3])))
        palette_pixels.blit_rect(raw61,Rect2i(0,f,raw61.get_width(),1),Vector2i(0,f))
        var fixed: ShaderMaterial=surfaces[catalogue[q.p+"fitted"]["Fixed"]].mat
        var factors: ImageTexture=fixed.get_shader_parameter("factors")
        var image:=factors.get_image()
        for shape: Array in a.shapes:
            if shape[0].name==&"Fixed":image.set_pixel(shape[1],f,Color(profiles[q.p].channels[code][shape[2]],0,0))
        factors.update(image)
    sample(a,c,i)
    rig.force_update_all_bone_transforms()
    var duo: Dictionary=design.bar[code+q.kinds["rl".find(q.two)]+q.two] if q.two!="" else {}
    var focus:=Transform3D.IDENTITY
    var live:=0
    var center61:=Vector3.ZERO
    for h in 2:
        var side: String="rl"[h]
        var bone:=hand_ids[h]
        var k: String=q.kinds[h]
        var family61: String=q.poses[h]
        var offset:=matrix_rows(duo.wrist[h]) if not duo.is_empty() else Transform3D.IDENTITY
        var gpu:=offset*read_bat(raw61,bone,f)
        store_bone(palette_pixels,bone,f,gpu)
        var ref: Transform3D=offset*rig.get_bone_global_pose(rig.find_bone(names[bone]))*rests[names[bone]].affine_inverse()
        var digits: Array=design.poses[side+family61].local if design.poses.has(side+family61) else capture61.blends[family61][side]
        for j in 16:
            var delta:=matrix_rows(digits[j])
            store_bone(grip_img,h*16+j,8,delta)
            if not initial:
                var index:=rig.find_bone(names[bone+j])
                var b:=rig.get_bone_global_rest(index)
                rig.set_bone_global_pose(index,ref*delta*b)
                compare61("pose",gpu*read_bat(grip_img,h*16+j,8)*b,rig.get_bone_global_pose(index))
        var local:=matrix_rows(design.poses[side+family(k)].mount)
        if q.diameter>0 and side==q.side:
            var key: String=side+str(int(q.diameter))
            if k=="orb":local=matrix_rows(design.poses[side+"pinch"].mount)
            elif design.poses.has(key):local=matrix_rows(design.poses[key].mount)
            else:
                var lo:=int(floor((q.diameter-15)/10.))*10+15
                local=matrix_rows(design.poses[side+str(lo)].mount).interpolate_with(matrix_rows(design.poses[side+str(lo+10)].mount),(q.diameter-lo)/10.)
        var tr: Transform3D=(ref if ordinary else gpu)*local
        center61+=tr.origin*.5
        if side==q.side:focus=gpu*matrix_rows(design.poses[side+"35"].mount)
        var node: MultiMeshInstance3D=render_items[h]
        node.hide()
        if k=="":continue
        if initial:tr=contact(a,side,ITEMS[k][0])*local_item(k)
        if not duo.is_empty():tr=matrix_rows(duo.mount)
        if c=="pickup" and i<16:
            tr=read_bat(raw61,bone,slots.pickup+16)*local
        var mk:=k+str(q.diameter)
        if not item_cache.has(mk):item_cache[mk]=tool61(k,q.diameter*.001) if q.diameter>0 else meshes[k]
        node.multimesh.mesh=stock[k] if initial else item_cache[mk]
        node.material_override=item_materials[k]
        node.multimesh.set_instance_transform(0,Transform3D.IDENTITY)
        node.multimesh.set_instance_custom_data(0,Color(f,1,0,2*h))
        store_bone(attachment_image,0,item_start[side+k]+f,tr)
        node.show()
        live+=1
        trans_log.append([id,side,k,code,tr.origin.x,tr.origin.y,tr.origin.z,q.lod])
    check61("count",live==2-q.kinds.count("") and (duo.is_empty() or live==1))
    body61(q,f)
    grip_tex.update(grip_img)
    palette.update(palette_pixels)
    attachment_texture.update(attachment_image)
    var aim:=focus.origin
    var dir:=focus.basis.z*(1 if q.side=="l" else -1)
    var vertical:=focus.basis.y
    if q.view==1:dir=-dir
    if q.view==2:dir=focus.basis.x
    if q.view>=3:
        aim=Vector3.UP*.87 if q.view==3 else center61
        dir=Vector3(.32,.23,1).rotated(Vector3.UP,q.yaw)
        vertical=Vector3.UP
    camera.near=.004
    camera.size=q.zoom
    camera.position=aim+dir.normalized()*(3. if q.view>=3 else .108)
    camera.look_at(aim,vertical)
    await RenderingServer.frame_post_draw
    var pic:=root.get_texture().get_image()
    check61("write",pic.save_png(base61+"intermediate/"+id+".png")==OK)

func review() -> void:
    capture61=read61("shots")
    state61()
    reference61()
    print("REFERENCE ",counters)
    if tag455=="verify":
        save_lod("report",{"tests":counters})
        for actor61: Dictionary in actors61.values():actor61.node.free()
        return
    root.size=Vector2i(640,640)
    await process_frame
    for h in 2:
        spawn_batch(meshes.baton,item_materials.baton,1,true)
        render_items.append(group.get_child(-1))
    for id: String in capture61.shots:
        var q: Dictionary=capture61.shots[id]
        if q.mode=="crowd":continue
        await show61(q,id)
        if int(id)%100==0:print("SHOT ",id)
        if tag455=="preview" and id=="156":break
    for a: Dictionary in actors61.values():a.node.free()
    clear453()
    if tag455!="preview":
        setup6(16,"C")
        for id: String in capture61.shots:
            if capture61.shots[id].mode!="crowd":continue
            render455(int(id)/3)
            await RenderingServer.frame_post_draw
            check61("crowd",root.get_texture().get_image().save_png(base61+"intermediate/"+id+".png")==OK)
        clear453()
    check61("release",group.get_child_count()==0)
    save_lod("report",{"tests":counters,"states":trans_log})

func appearance455(u: Dictionary) -> Dictionary:
    if not u.has("hands61"):return super.appearance455(u)
    var specs:=super.appearance455(u).duplicate()
    for key: String in specs.keys():
        if specs[key][2]!="":specs.erase(key)
    for i in 2:
        var k: String=u.hands61[i]
        if k!="":specs[k+str(u.band)+"rl"[i]]=[k,u.band,"rl"[i]]
    return specs

func state61() -> void:
    setup6(16,"C")
    var combinations: Array=[["",""],["sword",""],["","hammer"],["axe","axe"],["hammer","baton"],["sword","shield"],["staff",""],["","spear"]]
    var snapshot: Dictionary=membership[1].duplicate(true)
    var bystander: Dictionary=stored[1].duplicate(true)
    for j in combinations.size():
        var hands61: Array=combinations[j]
        var z: Array=[family(hands61[0]),family(hands61[1])]
        if j==6:z[1]=z[0]
        if j==7:z[0]=z[1]
        add_pair(z,10+j)
    grip_tex.update(grip_img)
    for tick in 72:
        var u: Dictionary=stored[0]
        var j:int=tick%8
        u.hands61=combinations[j]
        u.pair=10+j
        u.band=[0,1,2,3,2,1,0,0,0][tick/8]
        u.clip="bar" if j>=6 else "walk"
        u.length=25
        u.offset=3
        refresh455(0,true)
        flush455()
        render455(tick)
        var equipped:=["",""]
        for key: String in pool:
            var b: Dictionary=pool[key]
            if not b.slots.has(0):continue
            var slot: int=b.slots[0]
            check61("visible_slot",slot<b.mm.visible_instance_count and b.owners[slot]==0)
            var word: Color=b.mm.get_instance_custom_data(slot)
            check61("phase",word.r==slots[u.clip] and fposmod(word.g,64.)==25 and word.b==3)
            if b.side!="":
                var h: int="rl".find(b.side)
                check61("unique",equipped[h]=="" and (word.a>=2.)==(h==1))
                equipped[h]=b.base
            elif surfaces[b.base].label=="Fixed":
                check61("pair_lod",int(word.g/64)==u.pair and b.mm.mesh==surfaces[lookup[b.base][u.band]].mesh)
        check61("owner",equipped==u.hands61)
        check61("neighbor",membership[1]==snapshot and bystander==stored[1])
    clear453()
