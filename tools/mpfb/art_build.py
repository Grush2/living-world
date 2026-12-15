"""Blender background, open the archived 002.4.1 B/04 corrected.blend first."""
import sys, json, hashlib, random
from pathlib import Path
from math import sin, cos, pi, exp
import bpy
import numpy as np
from mathutils import Vector

root, key = sys.argv[-2:]
root = Path(root)
scene = bpy.context.scene
objects = bpy.data.objects
rig = objects['Human.rig']
body, eyes, suit = [objects[k] for k in ('Body', 'EyeMesh', 'Suit')]
style = 'ABC'.index(key)
eye, jaw, nose, sweep, layers = [
    (.035, .025, .001, .14, 4), (.20, .09, .005, .32, 4),
    (.34, .15, .009, .48, 3)][style]
bones = {b.name for b in rig.data.bones}
parts = [body, eyes, suit]


def fingerprint(obj):
    groups = {g.index for g in obj.vertex_groups if g.name in bones}
    weights = [[(g.group, g.weight) for g in v.groups if g.group in groups and g.weight > 0]
               for v in obj.data.vertices]
    assert all(1 <= len(w) <= 4 and abs(sum(a for _, a in w)-1) < .0001 for w in weights)
    return hashlib.sha256(repr(weights).encode()).hexdigest()


original = [fingerprint(m) for m in parts]
rest = {m.name: np.array([v.co[:] for v in m.data.vertices]) for m in parts}
for m in (body, eyes):
    for v in m.data.vertices:
        x, y, z = v.co
        if z < 1.49 or y > -.065:
            continue
        def fall(a, b, c):
            return exp(-((abs(x)-a)/b)**2-((z-1.620)/c)**2)
        mask = min(1., (-y-.065)/.05, (z-1.49)/.03)
        f = eye * fall(.0305, .024, .023) * mask
        v.co.x += ((abs(x)-.0305)*f*.8 - abs(x)*jaw*exp(-((z-1.54)/.044)**2)*mask)*(1 if x > 0 else -1)
        v.co.z += (z-1.62)*f*1.95 + mask*jaw*.042*exp(-((z-1.52)/.045)**2)
        v.co.y += mask*nose*exp(-(x/.017)**2-((z-1.581)/.022)**2)
    m.data.update()


def paint(m, fn):
    mat = bpy.data.materials.new('Pigment_'+m.name)
    mat.use_nodes = True
    tree = mat.node_tree
    color = tree.nodes.new('ShaderNodeVertexColor')
    color.layer_name = 'Art'
    bsdf = tree.nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = .88
    tree.links.new(color.outputs[0], bsdf.inputs['Base Color'])
    m.data.materials.clear()
    m.data.materials.append(mat)
    layer = m.data.color_attributes.new(name='Art', type='FLOAT_COLOR', domain='POINT')
    for v in m.data.vertices:
        layer.data[v.index].color_srgb = (*fn(v), 1)
    for p in m.data.polygons:
        p.use_smooth = True


def skin(v):
    x, y, z = v.co
    r = exp(-((abs(x)-.038)/.024)**2-((z-1.599)/.016)**2) if y < -.10 else 0
    lip = exp(-(x/.021)**4-((z-1.553)/.006)**2) if y < -.138 else 0
    return (.946-.15*lip, .735-.062*r-.29*lip, .58-.03*r-.19*lip)


def cloth(v):
    x, y, z = v.co
    if .968 < z < 1.012:
        return (.28,.158,.115)
    if z < .968:
        return (.29,.218,.193)
    if z > 1.49 or abs(x) > .295:
        return (.412,.244,.156)
    return (.625,.403,.266)


paint(body, skin)
paint(suit, cloth)
bpy.context.view_layer.update()
verts, faces, colors = [], [], []
rng = random.Random(25)


def ribbon(path, widths, depth, tint, normals):
    # Closed, tapered elliptical sections. Orient rings in the strand tangent frame.
    start = len(verts)
    n = 8
    for i, point in enumerate(path):
        tangent = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        across = normals[i].cross(tangent).normalized()
        outer = tangent.cross(across)
        for j in range(n):
            angle = j*2*pi/n
            verts.append(point+widths[i]*(across*cos(angle)+outer*depth*sin(angle)))
            colors.append(tuple(c*(.88+.20*sin(angle)+.07*cos(2*angle)) for c in tint))
            a = start+i*n+j
            b = start+i*n+(j+1)%n
            if i:
                faces.append((a-n,b-n,b,a))
    faces.extend([tuple(range(start+n-1,start-1,-1)), tuple(range(len(verts)-n,len(verts)))])


# Build the swept fringe, temples and nape over a denser inner row.
for row in range(layers):
    count = [34,26,21,15][row]
    for j in range(count):
        theta = 2*pi*(j+rng.random()*.38)/count
        front = max(0,cos(theta))
        rear = max(0,-cos(theta))
        end = 1.91-.81*front**2+.36*rear + rng.uniform(-.125,.125) - row*.24
        end += front**3*(.20*sin(theta*6)-.08+.05*style)
        flick = rng.uniform(.3,1.3)*(.002+style*.009+row*.004)
        path, widths, normals = [], [], []
        for i in range(10):
            t = i/9
            a = theta+sweep*(t-.78)+.12*sin(theta*3)*t
            b = (.03+row*.05)*(1-t)+end*t
            normal = Vector((sin(a)*sin(b),-cos(a)*sin(b),cos(b)))
            flare = flick*t**5
            p = Vector((.078*normal.x,-.045+.113*normal.y,1.63+.116*normal.z))
            p += normal*(.004*row+flare)
            p.x += .014*(1-t)**3
            p.z -= (.014-.008*row)*t**4
            p.x += flick*t**4*(.5+sin(theta)*.33)
            path.append(p)
            widths.append(.00045+(.019+row*.002)*(.63+.45*sin(pi*t))*(1-t**5))
            normals.append(normal)
        k = rng.uniform(.78,1.15)+row*.065
        ribbon(path,widths,.51,(.31*k,.175*k,.116*k),normals)

for sign in (-1,1):
    path = []
    for i in range(11):
        t = i/10
        x = sign*(.013+.038*t)
        z = 1.637+.004*sin(t*pi*.97)+.001*style*(t-.25)
        hit, p, normal, _ = body.ray_cast((x,-.3,z),(0,1,0))
        assert hit
        path.append(p+Vector((0,-.00075,0)))
    ribbon(path,[.00028+(.0027+.00035*style)*(1-(i/10)**2) for i in range(11)],
           .48,(.222,.123,.095),[Vector((0,-1,0))]*11)
    # Follow the upper lid loop of this MPFB topology, reflecting the left eye.
    lid = []
    for idx in (9111,9106,9105,9104,9086,9087,9088,9089,9090,9091,9092):
        x,y,z = body.data.vertices[idx].co
        lid.append(Vector((sign*x,y-.00038,z)))
    ribbon(lid,[.00016+(.00061+.00021*style)*sin(i*pi/10) for i in range(11)],
           .75,(.24,.12,.08),[Vector((0,-1,0))]*11)
    glint = Vector((sign*.0306-.0022,-.1426,1.621))
    ribbon([glint+Vector((0,0,(i-2)*.00057)) for i in range(5)],
           [.00025,.001,.0012,.001,.00025],.55,(1.,.98,.92),[Vector((0,-1,0))]*5)

mesh = bpy.data.meshes.new('Locks')
mesh.from_pydata(verts,[],faces)
mesh.update()
hair = bpy.data.objects.new('Locks',mesh)
scene.collection.objects.link(hair)
hair.parent = rig
hair.vertex_groups.new(name='head').add(list(range(len(verts))),1,'REPLACE')
hair.modifiers.new('Follow','ARMATURE').object = rig
paint(hair, lambda v: colors[v.index])
assert original == [fingerprint(m) for m in parts]
parts.append(hair)
data = dict(profile=key, blender=bpy.app.version_string, eye=eye, jaw=jaw, nose=nose,
            sweep=sweep, layers=layers, seed=25, bones=len(bones), meshes={})
for m in parts:
    assert not m.data.validate(verbose=True)
    m.data.calc_loop_triangles()
    xyz = np.array([v.co[:] for v in m.data.vertices])
    assert np.isfinite(xyz).all()
    data['meshes'][m.name] = dict(vertices=len(xyz), polygons=len(m.data.polygons),
        triangles=len(m.data.loop_triangles), weights=fingerprint(m),
        coordinates=hashlib.sha256(xyz.tobytes()).hexdigest())
frames = json.loads((root/'sources'/'transfer.json').read_text())['frames']
for m in parts:
    new = np.array([v.co[:] for v in m.data.vertices])
    old = rest.get(m.name,new)
    changed = (new!=old).any(axis=1)
    edges = np.array([e.vertices[:] for e in m.data.edges])
    relevant = edges[changed[edges].any(axis=1)]
    stats = dict(changed=int(changed.sum()),incident_edges=len(relevant),new_failures=0)
    data['meshes'][m.name]['comparison'] = stats
    if not len(relevant):
        continue
    ids, ix = np.unique(relevant,return_inverse=True)
    u,v = ix.reshape(-1,2).T
    names = sorted(bones)
    w = np.zeros((len(ids),len(names)))
    for i, index in enumerate(ids):
        for g in m.data.vertices[int(index)].groups:
            name = m.vertex_groups[g.group].name
            if name in bones:
                w[i,names.index(name)] = g.weight
    def ratios(points, matrices):
        p = points[ids][:,[0,2,1]]*[1,1,-1]
        q = np.einsum('ijk,ik->ij',matrices[:,:,:3],p)+matrices[:,:,3]
        length = np.linalg.norm(p[u]-p[v],axis=1)
        return np.linalg.norm(q[u]-q[v],axis=1)/np.where(length>.001,length,np.inf)
    peak = 0.
    for frame in frames.values():
        transforms = np.array([frame['transforms'][name] for name in names]).transpose(0,2,1)
        mat = (w@transforms.reshape(len(names),16)).reshape(-1,4,4)[:,:3]
        after = ratios(new,mat)
        peak = max(peak,float(after.max()))
        stats['new_failures'] += int(((after>3)&(ratios(old,mat)<=3)).sum())
    stats.update(peak=peak,frames=len(frames))
    assert not stats['new_failures']
(root/'manifests'/f'{key}.json').write_text(json.dumps(data,indent=2))
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = rig
for m in [rig]+parts:
    m.hide_set(False)
    m.hide_render = False
    m.select_set(True)
out = root/'builds'/key
out.mkdir(parents=True,exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.export_scene.gltf(filepath=str(out/'character.glb'), use_selection=True,
    export_format='GLB', export_animations=False, export_extras=False)
for obj in scene.objects:
    if obj not in parts and obj != rig:
        obj.hide_render = True
cam = bpy.data.objects.new('Portrait',bpy.data.cameras.new('Portrait'))
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (0,-3.95,1.625)
cam.rotation_euler = (pi/2,0,0)
cam.data.type = 'ORTHO'
cam.data.ortho_scale = .36
scene.render.engine = 'CYCLES'
scene.cycles.samples = 4
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = 600
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format='PNG'
scene.world = bpy.data.worlds.new('Studio')
scene.render.film_transparent = False
scene.world.use_nodes = True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value = (.57,.62,.68,1)
scene.world.color = (.57,.62,.68)
sun = bpy.data.objects.new('Key',bpy.data.lights.new('Key','SUN'))
scene.collection.objects.link(sun)
sun.rotation_euler = Vector((.5,.75,-.7)).to_track_quat('-Z','Y').to_euler()
sun.data.energy = 2.4
scene.view_settings.view_transform = 'Standard'
scene.render.filepath = str(root/'frames'/f'blender{key}.png')
bpy.ops.wm.save_as_mainfile(filepath=str(out/'profile.blend'))
bpy.ops.render.render(write_still=True)
