"""Render isolated Blender diagnostics from the masked export copies."""
import bpy, math, json
from mathutils import Vector

def views(out,rig,skin,cloth,eye,before,full4,fixed,arm,poses,apply,second):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'Standard'
    shading = scene.display.shading
    shading.light = 'STUDIO'
    shading.color_type = 'TEXTURE'
    shading.show_specular_highlight = False
    shading.show_cavity = True
    shading.cavity_type = 'WORLD'
    scene.display.render_aa = '8'
    cam = bpy.data.cameras.new('Preview')
    scene.camera = camera = bpy.data.objects.new('Preview',cam)
    scene.collection.objects.link(camera)
    cam.type = 'ORTHO'
    def snap(name, angle=0, center=(0,0,.9), height=2, w=480, h=720):
        t = math.radians(angle)
        direction = Vector((math.sin(t),-math.cos(t),0))
        camera.location = Vector(center)+direction*5
        camera.rotation_euler = (-direction).to_track_quat('-Z','Y').to_euler()
        cam.ortho_scale = height*max(1,w/h)
        scene.render.resolution_percentage = 100
        scene.render.resolution_x, scene.render.resolution_y = w,h
        scene.render.filepath = str(out/(name+'.png'))
        bpy.ops.render.render(write_still=True)
    def choose(*objects):
        for obj in [skin,cloth,before,full4,fixed]:
            obj.hide_render = obj not in objects
    def photo(label,p,angle=0):
        apply(p)
        snap(label,angle,(.08,0,1.02),2.2,540,720)
    choose(skin,cloth)
    photo('front',{})
    photo('raised',arm(120))
    photo('walk',poses['stride'],45)
    if out.name=='B':
        for mode,garment,body in [('before',before,full4),('after',cloth,fixed)]:
            choose(skin,garment)
            for k in ('stride','squat'):
                photo(mode+k,poses[k],45)
            for deg in [30,60,90,120]:
                photo(mode+str(deg),arm(deg,mode=='after'))
            for angle in [0,70,165]:
                apply(arm(120,mode=='after'))
                snap(mode+'cloth'+str(angle),angle,(.28,0,1.50),.74,500,500)
                choose(body)
                # Isolated upper body, bottom of view always above pelvis.
                snap(mode+'body'+str(angle),angle,(.28,0,1.50),.74,500,500)
                choose(skin,garment)
        if not second:
            for k in range(25):
                photo('motion%02d'%k,arm(75-45*math.cos(math.pi*k/24)))
    choose(skin,cloth)
    apply({})
