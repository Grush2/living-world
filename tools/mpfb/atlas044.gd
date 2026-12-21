extends "res://library004.gd"

const CLIPS := ["idle","walk","run","down","crouch","up","pickup","use","bar","walkTorun","runTowalk","idleTowalk","walkToidle"]
const MODELS := ["Bfitted","Afitted","Cfitted","Btunic","Askirt","Ccloak"]
var slots := {}
var span := 2.45
var look := Vector3.BACK.rotated(Vector3.RIGHT,-deg_to_rad(35)).rotated(Vector3.UP,deg_to_rad(45))

func prepare() -> void:
    setup()
    camera.position=Vector3.UP*.88+look*8.
    camera.look_at(Vector3.UP*.88)
    camera.size=span
    var offset := 0
    for clip: String in CLIPS:
        slots[clip]=offset
        offset+=registry.clips[clip].keys.size()
    assert(offset<=340)
    print("SLOTS ",offset)

func run() -> void:
    prepare()
    root.transparent_bg=true
    root.msaa_3d=Viewport.MSAA_4X
    make_handles()
    var timing := {}
    for id: String in MODELS:
        var a := actor(id)
        for size: int in [144,320]:
            if size==320 and id!="Bfitted":
                continue
            root.size=Vector2i(384,384)
            await process_frame
            await RenderingServer.frame_post_draw
            for d in (4 if size==144 else 1):
                var file := target+"../atlas/"+id+"_"+str(size)+"_"+str(d)+".png"
                if FileAccess.file_exists(file):
                    continue
                var start := Time.get_ticks_msec()
                var sheet := Image.create_empty(size*20,size*17,false,Image.FORMAT_RGBA8)
                a.node.rotation.y=d*PI*.5
                for clip: String in CLIPS:
                    for i in registry.clips[clip].keys.size():
                        sample(a,clip,i)
                        show_handles(a,clip,i)
                        await RenderingServer.frame_post_draw
                        var frame := root.get_texture().get_image()
                        assert(frame.get_width()==frame.get_height())
                        frame.resize(size,size,Image.INTERPOLATE_LANCZOS)
                        frame.convert(Image.FORMAT_RGBA8)
                        var slot: int=slots[clip]+i
                        sheet.blit_rect(frame,Rect2i(0,0,size,size),Vector2i(slot%20,slot/20)*size)
                assert(sheet.save_png(file)==OK)
                timing[file]=Time.get_ticks_msec()-start
                FileAccess.open(target+"../bake.json",FileAccess.WRITE).store_string(JSON.stringify(timing))
                print(file," ",timing[file])
        a.node.free()
    quit()
