extends "res://fast0455.gd"

var frames455:=target+"../performance_review/intermediate/"
var max_support:=0.
var max_lead:=0.
var negative_controls:=0
var samples455:=0
var state_checks:=0
var visible_checks:=0

func decoded(row: int) -> Transform3D:
    var a:=attachment_image.get_pixel(0,row)
    var b:=attachment_image.get_pixel(1,row)
    var c:=attachment_image.get_pixel(2,row)
    return Transform3D(Basis(Vector3(a.r,b.r,c.r),Vector3(a.g,b.g,c.g),Vector3(a.b,b.b,c.b)),Vector3(a.a,b.a,c.a))

func attachment_test() -> void:
    for p: String in ["A","B","C"]:
        var a:=actor(p+"fitted")
        a.node.hide()
        for clip: String in ["bar","walk","use","pickup"]:
            var length: int=registry.clips[clip].keys.size()
            for phase in length:
                sample(a,clip,phase)
                a.rig.force_update_all_bone_transforms()
                var frame: int=slots[clip]+phase
                var world:=Transform3D(Basis(Vector3.UP,phase*.23),Vector3(4.,1.,-7.))
                for side: String in ["r","l"]:
                    for kind: String in ITEMS:
                        var actual:=world*decoded(item_start[side+kind]+frame)
                        if kind!="staff":
                            var expected455: Transform3D=world*contact(a,side,ITEMS[kind][0])*local_item(kind)
                            measure(actual,expected455,p+side+kind)
                        elif clip=="bar":
                            # Project skeleton contacts into the local space of the rendered rod.
                            # Independently derive spacing from the first skeleton sample.
                            var other: String="l" if side=="r" else "r"
                            var primary: Vector3=world*contact(a,side,"bar").origin
                            var support: Vector3=world*contact(a,other,"bar").origin
                            if phase==0:a[side]=primary.distance_to(support)*.5
                            var half: float=a[side]
                            var first:=actual.affine_inverse()*primary
                            var second:=actual.affine_inverse()*support
                            max_lead=maxf(max_lead,first.distance_to(Vector3.DOWN*half))
                            max_support=maxf(max_support,second.distance_to(Vector3.UP*half))
                            test(first.distance_to(Vector3.DOWN*half)<=POSITION_LIMIT,"lead")
                            test(second.distance_to(Vector3.UP*half)<=POSITION_LIMIT,"support")
                            var shifted:=actual
                            shifted.origin+=Vector3.RIGHT*.001
                            if (shifted.affine_inverse()*support).distance_to(Vector3.UP*half)>POSITION_LIMIT:negative_controls+=1
                            samples455+=1
        a.node.free()
    test(negative_controls==samples455 and samples455>0,"negative controls")

func check_slots(t: int) -> void:
    var seen: Dictionary={}
    for key: String in pool:
        var b: Dictionary=pool[key]
        var mm: MultiMesh=b.mm
        test(mm.visible_instance_count==b.owners.size() and b.slots.size()==b.owners.size(),"size")
        for j in b.owners.size():
            var id: int=b.owners[j]
            var u: Dictionary=stored[id]
            test(b.slots[id]==j and membership[id].has(key),"index")
            test(mm.get_instance_transform(j).is_equal_approx(u.world) and u.world.is_finite(),"transform")
            var c:=mm.get_instance_custom_data(j)
            var offset: int=slots[u.clip]+step_index(u,t)
            var speed: float=fmod(c.a,2.) if b.side!="" else floorf(c.a/4.)*.125
            var frame:=int(c.r)+int(t*speed+c.b)%int(c.g)
            if b.side!="":
                var first_row: Vector2=b.node.material_override.get_shader_parameter("first_row")
                frame+=int(first_row.y if c.a>=2. else first_row.x)
                test(frame==offset+item_start[b.side+b.base],"item clock")
                test(GEAR[u.gear][0 if b.side=="r" else 1]==b.base,"owner")
                test(mm.mesh==meshes[b.base] and decoded(frame).is_finite(),"mesh")
            else:
                test(frame==offset,"phase")
                var expected_surface: Dictionary=surfaces[lookup[b.base][u.level]]
                test(mm.mesh==expected_surface.mesh and b.node.material_override==expected_surface.mat,"lod material")
                test(roundi(fposmod(c.a,4.)*4)==tint(u,expected_surface.label),"color")
            seen[id]=seen.get(id,0)+1
    var expected_count:=0
    for u in stored:
        if membership[u.index].is_empty():continue
        var model: String=u.p+SUITS[u.suit]
        var expected_size: int=catalogue[model].size()+2-GEAR[u.gear].count("")
        test(seen[u.index]==expected_size,"count")
        for label: String in catalogue[model]:
            var base: String=catalogue[model][label]
            if label=="Hair":
                if u.cap:base=variants[u.p]
                elif u.crop:base=variants.crop
            test(membership[u.index].has(base+"-1") or membership[u.index].has(base+str(u.band)),"appearance")
        expected_count+=1
    test(seen.size()==expected_count and expected_count==active_count,"visibility")
    state_checks+=1

func validate_fast() -> void:
    attachment_test()
    statistics.projected={}
    for n in [1,10,100,500,1000,2000,5000,10000]:
        setup455(n,"D")
        var projected:=0
        for u in stored:
            if camera.is_position_in_frustum(u.pos+Vector3.UP*.88):projected+=1
        statistics.projected[str(n)]=projected
        test(projected==n,"frustum %d"%n)
    setup455(100,"D")
    var stamp:=encode453()
    var weak: WeakRef=weakref(group.get_child(0))
    setup455(100,"D")
    test(weak.get_ref()==null and stamp==encode453(),"reproduce and release")
    for action in ["H","I10","I50","I100","J","M","J","M"]:
        var prior:=encode453()
        change455(action)
        var after:=encode453()
        for i in count:
            test(prior.slice(i*36+10,i*36+11)==after.slice(i*36+10,i*36+11) and prior.slice(i*36+12,i*36+36)==after.slice(i*36+12,i*36+36),"clock and world")
        render455(event455*3)
        check_slots(event455*3)
    setup455(100,"D")
    for i in [3,57,99]:
        refresh455(i,false)
        active_count-=1
        flush455()
        check_slots(9)
        refresh455(i,true)
        active_count+=1
        flush455()
        check_slots(11)
    for i in [1,2,0]:
        stored[0].level=i
        stored[0].band=cohort.find(i)
        refresh455(0,true)
        flush455()
        check_slots(15)
    setup455(100,"L")
    for j in 6:
        change455("L")
        check_slots(j*17)
        visible_checks+=1
    setup455(9,"K")
    for j in 12:
        change455("K")
        check_slots(j*17)
    test(level_for(170.,0)==0 and level_for(170.,1)==1 and level_for(90.,2)==2 and level_for(90.,1)==1,"hysteresis")
    statistics.total=check_count
    statistics.support_samples=samples455
    statistics.support_max_m=max_support
    statistics.lead_max_m=max_lead
    statistics.negative=negative_controls
    statistics.snapshots=state_checks
    statistics.visibility_changes=visible_checks
    print("CHECKS ",check_count," ",statistics.failures.size()," ",statistics.failures.slice(0,6))
    save_lod("tests",statistics)

func capture455(name: String) -> void:
    await RenderingServer.frame_post_draw
    assert(root.get_texture().get_image().save_png(frames455+name+".png")==OK)

func strip455() -> void:
    generate(8,"D")
    camera.size=2.7
    camera.position=Vector3.UP*.9+screen.z*14.
    for u in units:
        u.pos=screen.x*(u.index-3.5)*1.32
        u.d=0
        u.suit=u.index%5
        u.level=u.index%3
    stored.assign(units)
    active_count=8

func compare455() -> void:
    root.size=Vector2i(1600,400)
    strip455()
    rebuild()
    for i in 24:
        step453(i)
        await capture455("old%02d"%i)
    strip455()
    start_groups()
    for i in 24:
        render455(i)
        await capture455("new%02d"%i)

func movie455(series: int) -> void:
    root.size=Vector2i(1280,720)
    var scenario: String={13:"D",14:"H",15:"K",16:"L"}[series]
    setup455({13:100,14:25,15:9,16:18}[series],scenario)
    if series==16:
        for i in 9:
            stored[i+9].pos=stored[i].pos+screen.x*span*cols*3.
            stored[i+9].world.origin=stored[i+9].pos+Vector3.UP*.009
        camera.size=11.
    for t in 120:
        if series==15:
            var px:=150.+83.*cos(TAU*t/60.)
            camera.size=1.8*720./px
            var next:=level_for(px,stored[0].level)
            if next!=stored[0].level:
                for u in stored:u.level=next
                change_groups(PackedInt32Array([0]),"K")
        if t%24==0 and t>0:
            if series==14:change455(["H","I10","I50","I100"][t/24-1])
            if series==16:change455("L")
        render455(t)
        await capture455("%d_%03d"%[series,t])

func run() -> void:
    init455()
    verify453()
    validate_fast()
    await compare455()
    for i in range(13,17):await movie455(i)
    clear453()
    quit()
