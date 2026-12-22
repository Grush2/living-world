extends "res://check0455.gd"

# A complete replacement has no surviving slots to compact. Keep the existing
# buffers and nodes, repopulate them in stable ID order without a dirty set.
func change_groups(ids: PackedInt32Array,scenario: String) -> void:
    if scenario not in ["I100","L"]:
        super.change_groups(ids,scenario)
        return
    var first: int=(event455%2)*active_count if scenario=="L" else 0
    for b: Dictionary in pool.values():
        b.owners.clear()
        b.slots.clear()
    var absent: Dictionary={}
    for id in count:
        if id<first or id>=first+active_count:
            membership[id]=absent
            continue
        var wanted:=appearance455(stored[id])
        membership[id]=wanted
        for key: String in wanted:
            var b: Dictionary=pool[key] if pool.has(key) else allocate455(key,wanted[key])
            b.slots[id]=b.owners.size()
            b.owners.append(id)
    var begin:=Time.get_ticks_usec()
    for b: Dictionary in pool.values():
        var mm: MultiMesh=b.mm
        var owners: Array=b.owners
        var size:=owners.size()
        if size>mm.instance_count:mm.instance_count=maxi(8,ceili(size*1.25))
        for j in size:
            var u: Dictionary=stored[owners[j]]
            mm.set_instance_transform(j,u.world)
            mm.set_instance_custom_data(j,custom455(u,b))
        profile_write+=size
        mm.visible_instance_count=size
        b.node.visible=size>0
    profile_upload=(Time.get_ticks_usec()-begin)*.001

func run() -> void:
    init455()
    validate_fast()
    setup455(1000,"D")
    for action in ["I100","H","J","I100","I10","M","I100"]:
        change455(action)
        check_slots(event455*11)
    setup455(1000,"L")
    for i in 4:
        change455("L")
        check_slots(312+i)
    statistics.total=check_count
    statistics.snapshots=state_checks
    save_lod("tests",statistics)
    print("BULK ",check_count," ",statistics.failures.size())
    output455=FileAccess.open(tech+tag455+".jsonl",FileAccess.WRITE)
    for trial in 3:
        for scenario: String in ["I100","L"]:await measure455(1000,scenario,trial,.6,2.4)
    quit()
