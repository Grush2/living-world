"""Blender background script. Arguments: factory root, JSON preset, unique run name."""
import sys, json, hashlib, math
from pathlib import Path
import bpy, addon_utils
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

root, preset, run, *options = sys.argv[sys.argv.index('--')+1:]
study = '--study' in options
costume = 'male_casualsuit04' if '--second' in options else 'male_casualsuit01'
if study:
    sys.path.insert(0,str(Path(__file__).parent))
    sys.dont_write_bytecode = True
    import deformation as lab
root = Path(root)
src = root/'source'
params = json.loads(Path(preset).read_text())
profile = params.pop('id')
out = root/'builds'/run
out.mkdir(parents=True, exist_ok=False)
assert root.resolve() in Path(bpy.utils.user_resource('EXTENSIONS')).resolve().parents
assert addon_utils.enable('bl_ext.user_default.mpfb', default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService as H
from bl_ext.user_default.mpfb.services.targetservice import TargetService as T
scene = bpy.context.scene
for ob in list(scene.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
macro = T.get_default_macro_info_dict()
macro.update(params)
body = H.create_human(macro_detail_dict=macro, scale=0.1, feet_on_ground=True)
rig = H.add_builtin_rig(body,'game_engine')
def attach(path,kind):
    return H.add_mhclo_asset(str(src/path),body,asset_type=kind,subdiv_levels=0,material_type='NONE')
eyes = attach('eyes/low-poly/low-poly.mhclo','Eyes')
def dress():
    return attach(f'clothes/{costume}/{costume}.mhclo','Clothes')
def geometry(ob):
    return [tuple(v.co) for v in ob.data.vertices]
first = dress()
fit = geometry(first)
H.unload_mhclo_asset(body,first)
removed = not any('Delete.' in m.name for m in body.modifiers)
suit = dress()
bpy.context.view_layer.update()
print('FIT',removed,fit==geometry(suit),[m.name for m in body.modifiers])

def digest(a):
    return hashlib.sha256(json.dumps(a,sort_keys=True).encode()).hexdigest()
def topology(mesh):
    return digest([list(p.vertices) for p in mesh.polygons])
def evaluated(ob):
    return ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
mask = next(m for m in body.modifiers if m.name.startswith('Delete.'))
masked = len(evaluated(body).vertices)
mask.show_viewport = False
full = len(evaluated(body).vertices)
bare = evaluated(body)
groups = {g.index for g in body.vertex_groups if g.name in rig.data.bones}
bare_zero = sum(not any(g.weight>0 and g.group in groups for g in v.groups) for v in bare.vertices)
bare_topology = topology(bare)
if study:
    lab.setup(rig,body,suit,out,options)
mask.show_viewport = True
metrics = dict(bare_zero=bare_zero,bare_topology=bare_topology,params=macro,removed=removed,refit=fit==geometry(suit),masked=masked,full=full,
               base=[len(body.data.vertices),len(body.data.polygons),topology(body.data)],
               bones={b.name:[b.parent.name if b.parent else '',list(b.head_local),list(b.tail_local)] for b in rig.data.bones},
               meshes={},poses={},grips={})
def material(ob,name,rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb,1)
    mat.use_nodes = True
    tree = mat.node_tree
    shader = tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Roughness'].default_value = .88
    if name=='Eyes':
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(src/'eyes/materials/brown_eye.png'))
        tex.image.pack()
        tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
    ob.data.materials.clear()
    ob.data.materials.append(mat)

material(body,'Skin',(.64,.36,.21))
material(suit,'Cloth',(.11,.23,.33))
material(eyes,'Eyes',(.64,.62,.58))
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=str(out/'author.blend'))
# Freeze the fitted, masked surface only on delivery copies. Preserve vertex-group indices.
def bake(original,name):
    ob = original.copy()
    ob.data = bpy.data.meshes.new_from_object(original.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    scene.collection.objects.link(ob)
    ob.name = name
    ob.modifiers.clear()
    ob.modifiers.new('Skin','ARMATURE').object = rig
    original.hide_render = True
    original.hide_set(True)
    deform = {g.index:g for g in ob.vertex_groups if g.name in rig.data.bones}
    weights, raw = [], []
    for v in ob.data.vertices:
        items = sorted([(g.weight,g.group) for g in v.groups if g.group in deform and g.weight>0],reverse=True)
        raw.append((len(items),sum(w for w,i in items)))
        for w,i in items[4:]:
            deform[i].remove([v.index])
        total = sum(w for w,i in items[:4])
        for w,i in items[:4]:
            deform[i].add([v.index],w/total,'REPLACE')
        weights.append([(deform[g.group].name,g.weight) for g in v.groups if g.group in deform and g.weight>0])
    mesh = ob.data
    metrics['meshes'][name] = dict(verts=len(mesh.vertices),faces=len(mesh.polygons),tri=sum(len(p.vertices)-2 for p in mesh.polygons),
        topology=topology(mesh),coords=digest(geometry(ob)),uv=digest([list(p.uv) for p in mesh.uv_layers.active.data]),
        weights=digest(weights),groups=len(deform),zero=sum(not w for w in weights),max_before=max(n for n,s in raw),
        over4=sum(n>4 for n,s in raw),bad_before=sum(abs(s-1)>1e-5 for n,s in raw),
        max_after=max(map(len,weights)),error=max(abs(sum(v for k,v in w)-1) for w in weights),
        armature=any(m.type=='ARMATURE' and m.object==rig for m in original.modifiers))
    print('MESH',name,metrics['meshes'][name])
    return ob
skin,cloth,eye = [bake(o,n) for o,n in [(body,'Body'),(suit,'Suit'),(eyes,'EyeMesh')]]
if study and '--ease' in options and '--second' in options:
    lab.ease_short_sleeves(cloth)
    metrics['meshes']['Suit']['coords']=digest(geometry(cloth))
def export(objects,name):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = rig
    for o in [rig]+objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),use_selection=True,export_format='GLB',export_animations=False,export_extras=False)
def grip(side):
    b = rig.pose.bones['hand_'+side]
    mid = (b.head+rig.pose.bones['middle_01_'+side].head)*.5
    bpy.ops.mesh.primitive_cylinder_add(vertices=12,radius=.012,depth=.46,location=mid)
    stick = bpy.context.object
    stick.name = 'Rod_'+side
    material(stick,'Wood_'+side,(.38,.17,.055))
    stick.parent = rig
    stick.parent_type = 'BONE'
    stick.parent_bone = b.name
    stick.matrix_world = Matrix.Translation(mid)
    bpy.context.view_layer.update()
    return stick
sticks = [grip(side) for side in 'lr']
def local(st):
    return (rig.matrix_world @ rig.pose.bones[st.parent_bone].matrix).inverted() @ st.matrix_world
for st in sticks:
    metrics['grips'][st.name]=[list(row) for row in local(st)]
if study:
    lab.prepare(skin,cloth,eye,metrics)
if not study:
    export([skin,cloth,eye]+sticks,'character')
for st in sticks:
    st.hide_render = True
    st.hide_set(True)
poses = {'neutral':{},'elbow':{'lowerarm_r':('X',-62),'lowerarm_l':('X',-62)},
    'knee':{'calf_l':('X',67)},'arm':{'upperarm_l':('Y',-82)},'head':{'head':('Z',42)},
    'bend':{'spine_01':('X',18),'spine_02':('X',12)},
    'stride':{'thigh_l':('X',-32),'thigh_r':('X',24),'calf_r':('X',28),'upperarm_r':('X',-24),'upperarm_l':('X',18)},
    'squat':{'pelvis':('X',17),**{part+'_'+s:('X',angle) for s in 'lr' for part,angle in [('thigh',-55),('calf',75),('foot',-20)]}}}
def pose(settings):
    rig.location.z = 0
    for p in rig.pose.bones:
        p.matrix_basis = Matrix.Identity(4)
    for name,(axis,degrees) in settings.items():
        p = rig.pose.bones[name]
        r = p.bone.matrix_local.to_3x3()
        p.matrix_basis = (r.inverted() @ Matrix.Rotation(math.radians(degrees),3,axis) @ r).to_4x4()
    bpy.context.view_layer.update()
    if settings:
        rig.location.z = -min(v.co.z for v in evaluated(skin).vertices)
        bpy.context.view_layer.update()
def tree(mesh):
    return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])
def lengths(mesh):
    return [(mesh.vertices[e.vertices[0]].co-mesh.vertices[e.vertices[1]].co).length for e in mesh.edges]
if study:
    lab.inspect(poses,pose)
    pose({})
    for st in sticks:
        st.hide_set(False)
    export([skin,cloth,eye]+sticks,'character')
    for st in sticks:
        st.hide_set(True)
    pose({})
for name,settings in poses.items():
    pose(settings)
    floor = -rig.location.z
    a,c = evaluated(skin),evaluated(cloth)
    edges = lengths(a)+lengths(c)
    if name=='neutral':
        rest = edges
    overlaps = tree(a).overlap(tree(c))
    worst = max((x/y,k) for k,(x,y) in enumerate(zip(edges,rest)) if y>.001)[1]
    part,idx = ('Body',worst) if worst<len(a.edges) else ('Suit',worst-len(a.edges))
    orig = (skin if part=='Body' else cloth).data
    point = orig.vertices[orig.edges[idx].vertices[0]].co
    body_stretch = max(x/y for x,y in zip(edges[:len(a.edges)],rest) if y>.001)
    metrics['poses'][name] = dict(body_stretch=body_stretch,worst=[part,idx,list(point),rest[worst],edges[worst]],elongated=sum(x>3*y and y>.001 for x,y in zip(edges,rest)),
        motion={o.name:max((v.co-u.co).length for v,u in zip(evaluated(o).vertices,o.data.vertices)) for o in (skin,cloth)},pairs=len(overlaps),contact_z=sorted(set(round(a.polygons[i].center.z,2) for i,j in overlaps)),floor_offset=-floor,skin_faces=len(set(i for i,j in overlaps)),
        stretch=max(x/y for x,y in zip(edges,rest) if y>.001),minimum=min(v.co.z for v in a.vertices),
        hand_error=max(abs(local(st)[i][j]-metrics['grips'][st.name][i][j]) for st in sticks for i in range(4) for j in range(4)),
        counts=[len(a.vertices),len(c.vertices)])
pose({})
(out/'poses.json').write_text(json.dumps(poses))
(out/'metrics.json').write_text(json.dumps(metrics,indent=2))
if not study and not run.endswith('repeat'):
    sys.path.insert(0,str(Path(__file__).parent))
    sys.dont_write_bytecode = True
    from capture import capture
    capture(out,rig,[skin,cloth,eye],sticks,poses,pose)
if profile=='B' and costume=='male_casualsuit01':
    body.hide_set(False)
    proxy = attach('proxymeshes/male1591/male1591.proxy','Proxymeshes')
    from bl_ext.user_default.mpfb.services.clothesservice import ClothesService
    ClothesService.interpolate_vertex_group_from_basemesh_to_clothes(body,proxy,mask.name,
        mhclo_full_path=str(src/'proxymeshes/male1591/male1591.proxy'))
    pm = proxy.modifiers.new('Covered','MASK')
    pm.vertex_group = mask.name
    pm.invert_vertex_group = True
    metrics['proxy_full'] = [len(proxy.data.vertices),len(proxy.data.polygons)]
    bpy.context.view_layer.update()
    print('PROXY',len(proxy.data.vertices),[m.name for m in proxy.modifiers])
    material(proxy,'ProxySkin',(.64,.36,.21))
    proxy_copy = bake(proxy,'Proxy')
    proxy.hide_render = True
    body.hide_render = True
    skin.hide_render = True
    if not study and not run.endswith('repeat'):
        scene.render.filepath = str(out/'proxy.png')
        scene.camera.location=(0,-5,.9)
        scene.camera.rotation_euler=(math.pi/2,0,0)
        scene.camera.data.ortho_scale=2
        scene.render.resolution_x=480
        bpy.ops.render.render(write_still=True)
    export([proxy_copy,cloth,eye],'low')
    (out/'metrics.json').write_text(json.dumps(metrics,indent=2))
