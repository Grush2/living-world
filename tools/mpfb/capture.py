"""Render isolated Blender diagnostics from the masked export copies."""
import bpy, math, json
from mathutils import Vector

def capture(out, rig, meshes, sticks, poses, apply):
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
    apply({})
    snap('front')
    snap('profile',-90)
    if not (out.name.startswith('B') or out.name.startswith('test')):
        return
    snap('side',-90)
    snap('back',180)
    snap('angle',45)
    snap('face',25,(0,-.045,1.63),.36,480,480)
    for side in 'lr':
        p = rig.pose.bones['hand_'+side].head
        snap('hand_'+side,25 if side=='l' else -25,p+Vector((0,-.045,-.04)),.32,480,480)
    for st in sticks:
        st.hide_render = False
    snap('items')
    for st in sticks:
        st.hide_render = True
    lines = []
    for ob in meshes:
        for edge in ob.data.edges:
            coords=[ob.data.vertices[i].co for i in edge.vertices]
            if sum(v.y for v in coords)<0:
                lines.append([[round(240+360*v.x,2),round(684-360*v.z,2)] for v in coords])
    (out/'wire.json').write_text(json.dumps(lines))
    for name,settings in poses.items():
        apply(settings)
        snap(name,45 if name not in ('arm','head') else 0, (.0,0,1.02),2.26,560,720)
    apply({})

