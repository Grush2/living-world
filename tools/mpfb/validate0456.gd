extends "res://lod0456.gd"

var states6:=0
var snapshots6: Array=[]
var models6: Dictionary={}

func inspect456(t: int) -> void:
    var parts: Dictionary={}
    for key: String in pool:
        var b: Dictionary=pool[key]
        var mm: MultiMesh=b.mm
        var live: bool=not (b.base.begins_with("Cord") and cohort[b.band]==3)
        test(b.node.visible==(live and b.owners.size()>0),"hidden trim")
        test(mm.visible_instance_count==b.owners.size() and b.slots.size()==b.owners.size(),"slots")
        for j in b.owners.size():
            var id: int=b.owners[j]
            var u: Dictionary=stored[id]
            var lod: int=cohort[u.band]
            test(b.slots[id]==j and membership[id].has(key) and b.band==u.band,"owner")
            var reference:=Transform3D(Basis(Vector3.UP,u.d*PI*.5),u.pos+Vector3.UP*.009)
            test(mm.get_instance_transform(j).is_equal_approx(reference) and reference.is_finite(),"world")
            var c:=mm.get_instance_custom_data(j)
            var speed: float=fmod(c.a,2.) if b.side!="" else floorf(c.a/4.)*.125
            var frame:=int(c.r)+int(t*speed+c.b)%int(c.g)
            test(frame==slots[u.clip]+step_index(u,t) and speed==u.speed and c.b==u.offset,"phase")
            if b.side!="":
                var mat: ShaderMaterial=b.node.material_override
                var first: Vector2=mat.get_shader_parameter("first_row")
                var row:=frame+int(first.y if c.a>=2. else first.x)
                test(decoded(row).is_finite() and row==item_start[b.side+b.base]+frame,"socket")
                test(GEAR[u.gear][0 if b.side=="r" else 1]==b.base,"side")
                test(mm.mesh==(tiny_ball if b.base=="orb" and lod==3 else meshes[b.base]),"item")
            else:
                var s: Dictionary=surfaces[lookup[b.base][lod]]
                test(mm.mesh==s.mesh and b.node.material_override==s.mat,"shared")
                test(roundi(fposmod(c.a,4.)*4)==tint(u,s.label),"dye")
            parts[id]=parts.get(id,0)+1
    test(parts.size()==active_count,"visible")
    for u in stored:
        var id: int=u.index
        if id<active_count*(event455%2) and active_count<count or (active_count<count and id>=active_count*(event455%2+1)):
            test(not parts.has(id) and membership[id].is_empty(),"outside")
            continue
        var model: String=u.p+SUITS[u.suit]
        test(parts.get(id,0)==catalogue[model].size()+2-GEAR[u.gear].count(""),"multiplicity")
        for label: String in catalogue[model]:
            var base: String=catalogue[model][label]
            if label=="Hair":
                if u.cap:base=variants[u.p]
                elif u.crop:base=variants.crop
            test(membership[id].has(base+str(u.band)),"model")
    states6+=1
    snapshots6.append([t,count,active_count,cohort.duplicate(),pool.size(),check_count,statistics.failures.size()])

func validate6() -> void:
    ready456=false
    verify453()
    validate_fast()
    ready456=true
    variant_cache.clear()
    for key: String in lookup:
        var mesh: Mesh=surfaces[lookup[key][3]].mesh
        var a:=mesh.surface_get_arrays(0)
        var v: PackedVector3Array=a[0]
        var idx: PackedInt32Array=a[Mesh.ARRAY_INDEX]
        test(idx.size()>0 and idx.size()%3==0,"faces")
        for x in idx:test(x>=0 and x<v.size(),"index")
        for j in v.size():
            test(v[j].is_finite() and a[1][j].is_finite(),"finite")
            if a[Mesh.ARRAY_CUSTOM0]!=null:
                var total:=0.
                for k in range(4*j,4*j+4):
                    var bone: float=a[Mesh.ARRAY_CUSTOM0][k]
                    var w: float=a[Mesh.ARRAY_CUSTOM1][k]
                    test(bone>=0 and bone<names.size() and floorf(bone)==bone and w>=0 and w<=1,"weights")
                    total+=w
                test(absf(total-1.)<.0001,"normalized")
            else:test(a[Mesh.ARRAY_TEX_UV][j].is_finite(),"vat address")
    for px in [4,8,16,23,24,25,30,31,32,64,80,96,128,168,192,256]:
        for old in 4:
            var goal:=3 if px<24 or (old==3 and px<32) else (0 if px>=192 or old==0 and px>=168 else (2 if px<80 or old>=2 and px<96 else 1))
            test(level_for(px,old)==goal,"hysteresis")
    setup6(10000,"B")
    var in_view:=0
    for u in stored:
        if camera.is_position_in_frustum(u.pos+Vector3.UP*.88):in_view+=1
    test(in_view==10000,"projection")
    var before:=encode453()
    var checkpoint: WeakRef=weakref(group.get_child(0))
    var size:=pool.size()
    for lv in [3,2,1,0,3,0,2,3]:
        all_level(lv)
        render455(lv*17)
        inspect456(lv*17)
        test(pool.size()==size and before==encode453(),"roundtrip")
    for c: String in ["F","G","H","E"]:
        setup6(100,c)
        test(checkpoint.get_ref()==null,"release")
        for t in 8:
            event6(c)
            render455(t*11)
            inspect456(t*11)
    for p: String in ["A","B","C"]:
        for suit in 5:
            var parts: Dictionary={}
            for label: String in catalogue[p+SUITS[suit]]:
                var key: String=catalogue[p+SUITS[suit]][label]
                var counts: Array=[]
                for level in 4:
                    counts.append(0 if label=="Cord" and level==3 else lengths455[surfaces[lookup[key][level]].mesh])
                parts[label]=counts
            models6[p+SUITS[suit]]=parts
    var props: Dictionary={}
    for k: String in ITEMS:props[k]=[lengths455[meshes[k]],lengths455[tiny_ball] if k=="orb" else lengths455[meshes[k]]]
    save_lod("geometry",{"models":models6,"gear":props,"variants":variants,"catalogue":catalogue})
    save_lod("switches",{"columns":["tick","n","visible","cohort","groups","checks","errors"],"states":snapshots6,"projected":in_view})
    statistics.total=check_count
    statistics.new_states=states6
    save_lod("checks",statistics)
    print("CHECK ",check_count," ",statistics.failures.size()," ",statistics.failures.slice(0,5))

func run() -> void:
    init456()
    validate6()
    quit()
