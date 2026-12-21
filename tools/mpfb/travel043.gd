extends "res://library004.gd"

# Compare extracted BVH travel with the in-place clip under an external actor.
func run() -> void:
    setup()
    var capture: Dictionary=data("contract").capture
    var report := {}
    for clip: String in ["walk","run"]:
        var row: Dictionary=registry.clips[clip]
        var raw: Array=capture[clip].root_m
        var distance: float=row.stride
        var samples: int=row.keys.size()-1
        for p: String in ["A","B","C"]:
            var a := actor(p+"fitted")
            var rig: Skeleton3D=a.rig
            var result := {}
            for mode: String in ["raw","scaled","inplace"]:
                var last := {}
                var peak := 0.
                var speed := 0.
                var step := 0.
                for i in samples+1:
                    sample(a,clip,i)
                    var t := float(i)/samples
                    var pos: Vector3=vec(raw[roundi(t*(raw.size()-1))])
                    a.node.position=Vector3(pos.x,.009,-pos.y) if mode=="raw" else Vector3(0,.009,t*distance if mode=="scaled" else 0.)
                    for j in 2:
                        var phase := fposmod(t+.5*j,1.)
                        if phase>(.375 if clip=="run" else .54):
                            last.erase(j)
                            continue
                        var idx := rig.find_bone("foot_l" if j==0 else "foot_r")
                        var foot: Vector3=rig.global_transform*rig.get_bone_global_pose(idx).origin
                        if mode=="inplace":
                            foot.z+=t*distance
                        if last.has(j):
                            var d := foot.distance_to(last[j])
                            peak=maxf(peak,d)
                            speed+=d
                            step+=1.
                        last[j]=foot
                result[mode]=[peak,speed/maxf(step,1.)]
            report[p+clip]=result
            a.node.free()
    FileAccess.open(target+"../travel.json",FileAccess.WRITE).store_string(JSON.stringify(report))
    quit()
