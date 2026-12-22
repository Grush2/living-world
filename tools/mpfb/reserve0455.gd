extends "res://fast0455.gd"

# Render the same viewport without presenting. Drain the GPU queue at each
# boundary via one readback, included in the measured interval.
func run() -> void:
    init455()
    await process_frame
    var series: Array=[]
    for trial in 3:
        for n in [10,1000,2000,5000,10000]:
            setup455(n,"D")
            var cold:=Time.get_ticks_usec()
            var t:=0
            while Time.get_ticks_usec()-cold<400000:
                render455(t)
                RenderingServer.force_draw(false)
                t+=1
            var img:=root.get_texture().get_image()
            var begin:=Time.get_ticks_usec()
            var samples: Array=[]
            while Time.get_ticks_usec()-begin<2000000:
                render455(t)
                RenderingServer.force_draw(false)
                samples.append([Time.get_ticks_usec()-begin,RenderingServer.viewport_get_measured_render_time_gpu(vp)])
                t+=1
            var final_image:=root.get_texture().get_image()
            var elapsed:=(Time.get_ticks_usec()-begin)*.000001
            var active:=img.get_data()!=final_image.get_data()
            var result: Dictionary={"trial":trial,"n":n,"width":img.get_width(),"height":img.get_height(),
                "changed":active,"fps":samples.size()/elapsed,"elapsed":elapsed}
            print("NOSWAP ",result)
            result.frames=samples
            series.append(result)
            save_lod("trials",series)
            await process_frame
    quit()
