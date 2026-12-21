extends "res://correct0452.gd"

func run() -> void:
    initialize_lab()
    capacity+=EXTRA.size()
    version="B"
    run_name="pair452"
    for enabled in [false,true]:
        high=enabled
        corrected=enabled
        configure(1000,"crowd")
        populate()
        for i in 30:
            advance_frame(i)
            await RenderingServer.frame_post_draw
        clear_lab()
    var records: Array=[]
    for n: int in [100,500,1000]:
        for pair in 3:
            for enabled in ([false,true] if pair%2==0 else [true,false]):
                high=enabled
                corrected=enabled
                configure(n,"crowd")
                populate()
                var frames: Array=[]
                var previous:=Time.get_ticks_usec()
                for i in 108:
                    advance_frame(i)
                    await RenderingServer.frame_post_draw
                    var now:=Time.get_ticks_usec()
                    if i>=18:
                        frames.append([(now-previous)/1000.,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp)])
                    previous=now
                records.append([n,pair,enabled,frames])
                clear_lab()
                FileAccess.open(folder+"paired.json",FileAccess.WRITE).store_string(JSON.stringify(records))
        print("Pairs ",n)
    quit()
