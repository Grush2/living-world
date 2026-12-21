extends "res://library004.gd"

# Collect crossed visual events even if a tick skips samples.
func crossed(spec: Dictionary,previous: int,current: int) -> Array:
    var hits := []
    var length: int=spec.keys.size()-1
    for i in range(previous+1,current+1):
        for e: Array in spec.events:
            if (i%length if spec.loop else i)==e[0]:
                hits.append(e[1])
    return hits

func run() -> void:
    setup()
    root.size=Vector2i(512,512)
    root.msaa_3d=Viewport.MSAA_4X
    var a := actor("Bfitted")
    var pen := prop(Vector3(.04,.04,.32))
    var cube := prop(Vector3(.12,.12,.12))
    assert(crossed(registry.clips.walk,10,26)==["foot_r","foot_l"])
    var contact_frame: int=registry.clips.pickup.events[0][0]
    assert(crossed(registry.clips.pickup,contact_frame-2,contact_frame+2)==["hand_contact"])
    assert(crossed(registry.clips.use,15,30)==["finished"])
    var results := {}
    for side: String in ["l","r"]:
        for i in 31:
            sample(a,"use",i)
            pen.visible=i<16
            cube.visible=not pen.visible
            var obj := pen if pen.visible else cube
            obj.transform=a.node.transform*socket(a,side)
            assert(obj.global_position.distance_to(a.node.transform*vec(a.profile.anchors["use_"+str(i)][side]))<.001)
            if i in [15,16]:
                await shot("swap"+side+str(i),0,5,1.03,1.42)
    a.node.free()
    if not mounts.is_empty():
        pen.hide()
        cube.hide()
        make_handles()
        for profile: String in ["A","B","C"]:
            var pair := actor(profile+"fitted")
            for tag: String in ["thin","thick","box","orb","thin"]:
                sample(pair,"demo_"+tag,0)
                show_handles(pair,"demo_"+tag,0)
                for side: String in ["l","r"]:
                    var handle: MeshInstance3D=objects[side+tag]
                    assert(handle.visible and handle.transform.is_finite())
                    assert(handle.position.distance_to(pair.node.transform*contact(pair,side,tag).origin)<.0001)
                    for other: String in objects:
                        if other.begins_with(side) and other!=side+tag:
                            assert(not objects[other].visible)
                await RenderingServer.frame_post_draw
            pair.node.free()
    var cloth := actor("Btunic")
    for rate: float in [.5,1.,1.5]:
        var passed := 0
        for i in 48:
            var j := floori(i*rate)%24
            sample(cloth,"walk",j)
            if cloth.vat.get_shader_parameter("sample_row")==cloth.row.samples["walk_"+str(j)]:
                passed+=1
        results[str(rate)]=passed
    FileAccess.open(target+"../sync.json",FileAccess.WRITE).store_string(JSON.stringify(results))
    quit()
