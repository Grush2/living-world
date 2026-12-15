"""Blender 5.3, corrected.blend B/04. Arguments after -- : output directory."""
import sys, json, time, random
from pathlib import Path
from math import sin, cos, exp, pi, radians
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).parent))
import deformation as lab
from motions import frames
from sleeve_control import holdout, extra, apply_pose

start = time.perf_counter()
out = Path(sys.argv[-1])
o = bpy.data.objects
rig = lab.rig = o['Human.rig']
body, eyes = o['Fixed'], o['EyeMesh']
original = lab.xyz(body.data)
baseline = body.copy()
baseline.data = body.data.copy()
bpy.context.scene.collection.objects.link(baseline)
baseline.hide_render = True
base_weights = lab.weights(body)
parts = [body,eyes]
for obj in bpy.context.scene.objects:
    obj.hide_render = obj not in parts+[rig]
    obj.hide_set(obj.hide_render)

def gauss(x,c,w):
    return exp(-((x-c)/w)**2)

def morph(x,y,z):
    a = abs(x)
    s = 1 if x>0 else -1
    front = min(1,max(0,(-y-.04)/.085))
    # Temple, cheekbone, jaw, neck, ear. Units are metres.
    jaw = gauss(z,1.539,.042)
    ear = gauss(a,.080,.012)*gauss(z,1.596,.034)
    dx = a*(.048*gauss(z,1.66,.067)-.114*jaw-.095*gauss(z,1.475,.045))
    dx += .002*gauss(z,1.60,.022)*front+.002*ear
    dy = .004*ear+.004*front*gauss(z,1.47,.055)
    dz = .004*jaw*front-.003*ear
    eye = gauss(a,.030,.025)*gauss(z,1.621,.022)*front
    dx += (a-.030)*.19*eye
    dz += ((z-1.620)*.54+(a-.030)*.155)*eye
    # Narrow nose, retain tip, soften lips and lift mouth corners.
    dx -= .32*a*gauss(a,0,.019)*gauss(z,1.585,.020)*front
    dy += front*(.004*gauss(a,0,.017)*gauss(z,1.581,.017)
                 -.002*gauss(a,0,.009)*gauss(z,1.607,.021)
                 +.003*gauss(z,1.554,.011)-.003*gauss(z,1.527,.012))
    dz += .0017*gauss(a,.019,.009)*gauss(z,1.553,.009)*front
    lip=gauss(z,1.555,.012)*gauss(a,0,.026)*front
    dy += (-.157+4*x*x-y)*.57*lip
    dz -= (z-1.555)*.42*lip
    dy += .003*gauss(z,1.60,.013)*gauss(a,.032,.018)*front
    dx += .004*gauss(z,1.54,.022)*gauss(a,.044,.024)
    return (s*dx,dy,dz)

for m in parts:
    for v in m.data.vertices:
        x,y,z = v.co
        if z>1.41 and abs(x)<.096:
            v.co += Vector(morph(x,y,z))*min(1,(z-1.41)/.045,(.096-abs(x))/.009)
    m.data.update()
np.save(out/'face_delta.npy',lab.xyz(body.data)-original)
assert lab.weights(body)==base_weights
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
    x,y,z = v.co
    a = abs(x)
    cheek = gauss(a,.043,.027)*gauss(z,1.598,.017) if y<-.10 else 0
    mouth = gauss(x,0,.021)*gauss(z,1.555,.0045) if y<-.138 else 0
    shade = .055*gauss(z,1.49,.045)+.025*gauss(z,1.23,.017)
    if 1.04<z<1.38 and y<-.08:
        shade+=.043*gauss(a,0,.013)+.057*gauss(z,1.257-.042*a,.012)
        shade+=sum(.036*gauss(z,h,.009)*gauss(a,0,.079) for h in (1.09,1.15,1.205))
    return (.947-.19*mouth-shade,.737-.28*mouth-.042*cheek-shade,.588-.19*mouth-.025*cheek-shade)

paint(body,skin)
bpy.context.view_layer.update()
verts, faces, colors, weights = [],[],[],[]
rng = random.Random(3052)
V = Vector

def vertex(point,tint,weight):
    verts.append(tuple(point))
    colors.append(tint)
    weights.append(weight)

def finish(name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    ob = bpy.data.objects.new(name,mesh)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = rig
    for i,w in enumerate(weights):
        for bone,value in w.items():
            group = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
            if value>0:
                group.add([i],value,'REPLACE')
    ob.modifiers.new('Follow','ARMATURE').object = rig
    paint(ob,lambda v:colors[v.index])
    parts.append(ob)
    for arr in (verts,faces,colors,weights):
        arr.clear()
    return ob

def tint(rgb,k):
    return tuple(min(1,c*k) for c in rgb)

def loft(rows,n,closed=True,caps=False,reverse=False):
    first = len(verts)-rows*n
    for i in range(rows-1):
        for j in range(n if closed else n-1):
            a = first+i*n+j
            b = first+i*n+(j+1)%n
            q = (a,b,b+n,a+n)
            faces.append(q[::-1] if reverse else q)
    if caps:
        faces.extend([tuple(range(first+n-1,first-1,-1)),tuple(range(len(verts)-n,len(verts)))])

def lock(path,width,normal,color,depth=.46,weight=None,n=8):
    for i,p in enumerate(path):
        t = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        u = normal[i].cross(t).normalized()
        v = t.cross(u)
        for j in range(n):
            a = j*2*pi/n
            k = .74+.35*sin(a)+.11*sin(a*3+.4)
            vertex(p+width[i]*(u*cos(a)+depth*v*sin(a)),tint(color,k),weight or {'head':1})
    loft(len(path),n,caps=True)

def line(path,w,color):
    lock(path,w,[V((0,-1,0))]*len(path),color,.64)

# Map the upper lid loop from the masked B topology by position before morphing.
for s in [-1,1]:
    brow = []
    for i in range(13):
        t=i/12
        x=s*(.010+.043*t)
        z=1.631+.006*sin(t*2.35)+.003*t
        hit,p,_,_=body.ray_cast((x,-.26,z),(0,1,0))
        assert hit
        brow.append(p+V((0,-.00095,0)))
    line(brow,[.00025+.00286*(1-(i/12)**1.7) for i in range(13)],(.27,.141,.10))
    lid=[]
    for idx in (9111,9106,9105,9104,9086,9087,9088,9089,9090,9091,9092):
        pos=np.array(o['Body'].data.vertices[idx].co)
        pos[0]=s*abs(pos[0])
        nearest=np.argmin(((original-pos)**2).sum(1))
        assert np.linalg.norm(original[nearest]-pos)<.0002
        lid.append(body.data.vertices[int(nearest)].co+V((0,-.00055,0)))
    line(lid,[.00032+.00106*sin(i*pi/11) for i in range(11)],(.19,.084,.055))
    p=V((s*.0306-.0023,-.1426,1.6208))
    line([p+V((0,0,(i-2)*.00057)) for i in range(5)],[.00025,.001,.0012,.001,.00025],(1,.98,.92))
finish('Features')

# Parting, swept temples and layered crown. Root and tip use skull polar coordinates.
def scalp(a,b,r):
    n=V((sin(a)*sin(b),-cos(a)*sin(b),cos(b)))
    return V((.078*n.x,-.045+.112*n.y,1.63+.112*n.z))+r*n,n

def strand(a,b,end_a,end_b,r,w,flare,lift):
    path,normals,widths=[],[],[]
    for i in range(9):
        t=i/8
        p,n=scalp(a+(end_a-a)*t,b+(end_b-b)*t,r+.010*sin(pi*t)+flare*t**4)
        p.z+=lift*t**3
        path.append(p)
        normals.append(n)
        widths.append(.00035+w*(.34+.75*sin(pi*t**.82))*(1-t**5))
    lock(path,widths,normals,tint((.493,.304,.21),rng.uniform(.76,1.21)),.45)

for i in range(12):
    for j in range(40):
        a=j*pi/20
        b=.012+(1.51-.55*cos(a)+.22*max(0,-cos(a)))*i/11
        vertex(scalp(a,b,.001)[0],(.245,.128,.088),{'head':1})
loft(12,40,reverse=True)
faces.append(tuple(range(40)))
for s in (-1,1):
    for row in range(5):
        for j in range(10):
            a=(j+.26*(row%2))*.316
            end=a+.47-.31*(a/pi)**2
            edge=1.68-.45*cos(end)+.22*max(0,-cos(end))-.18*gauss(end,1.58,.26)
            b=edge*(.36+row*.16)+rng.uniform(-.05,.05)
            strand(s*a,max(.04,b-.49),s*end,b,.012-.0017*row,.0185,
                   rng.uniform(.012,.029),.014-.004*row)
    for j in range(5):
        strand(.045,.76-j*.085,s*(.27+j*.215),1.395-j*.018,.011,.014,.006,-.003)
    for j in range(5):
        strand(.09,.64-j*.124,s*(1.71+j*.30),.84+.12*sin(j*2.4),.013,.018,.024,.015)
    for j in range(4):
        strand(s*(.55+j*.086),1.02,s*(.79+j*.15),1.66-j*.064,.006,.014,.013,.001)
for j in range(13):
    a=j*2*pi/13
    strand(a,.07,a+.73,.77+.15*sin(a*4),.006,.022,.015,.007)
for j in range(12):
    a=1.87+j*.23
    strand(a-.16,.49,a+.19,1.42+.14*sin(j*2.7),.010,.020,.022,.013)
for j in range(7):
    strand(.09,.43,.98+j*.44,.65+.16*sin(j*3),.015,.016,.024,.025+.009*sin(j*4))
finish('Hair')

def side(x):
    return 'l' if x>0 else 'r'

def hips(x,z,y):
    t=min(1,max(0,(.963-z)/.19))*min(1,max(0,(y+.174)/.19))
    f=min(1,max(0,.5+x/.21))
    return {'pelvis':1-t,'thigh_l':f*t,'thigh_r':(1-f)*t}

def waist(a,z):
    t=min(1,max(0,(1.02-z)/.22))
    rx=.150+.056*t
    ry=.113+.030*t
    return V((rx*sin(a),-.035+.009*t-ry*cos(a),z))

# Overlapping woven panels and asymmetric triangular hems.
for row in range(10):
    for j in range(80):
        a=j*pi/40
        z=.836+.176*row/9
        p=waist(a,z)
        p.y+=.004*sin(17*a)
        vertex(p,tint((.37,.209,.118),.90+.10*cos(19*a)),hips(p.x,z,p.y))
loft(10,80)
for a0,arc,length in [(a,.74,.246) for a in (1.32,-1.32,1.93,-1.93)]+[(a,.69,.274) for a in (.79,-.79,2.38,-2.38)]+[(0,.77,.353),(pi,.78,.354)]:
    for i in range(16):
        t=i/15
        for j in range(19):
            u=(j-9)/9
            a=a0+arc*u*(1-.976*t**1.48)
            z=1.006-t*length+.004*(j%2)*t
            p=waist(a,z)
            fold=.006*cos(10*u+sin(t*3))+.003*sin(u*15)
            p+=V((sin(a),-cos(a),0))*(.005+fold+.009*t+.024*abs(cos(a0))**5)*min(1,t*5+.20)
            if z<.84:
                p.y-=cos(a)*(.84-z)*.08
            color=tint((.563,.337,.196),.90+.11*cos(10*u+sin(t*3))+.08*sin(4*t+u)-.12*abs(u)**9)
            vertex(p,color,hips(p.x,z,-.022-.153*cos(a0)))
    loft(16,19,False,reverse=True)
finish('Wrap')

rope=(.86,.68,.424)
for phase in (0,pi):
    for j in range(193):
        a=j*pi/96
        radial=V((sin(a),-cos(a),0))
        for i in range(6):
            b=i*pi/3
            f=phase+32*a
            p=waist(a,.982-.015*cos(a)) + radial*(.018+.021*abs(cos(a))**2+.004*cos(f)+.006*cos(b))
            p.z+=.004*sin(f)+.006*sin(b)
            vertex(p,tint(rope,.92+.08*cos(b)),{'pelvis':1})
    loft(193,6,reverse=True)
for s in [-1,1]:
    path=[V((.016+s*(.007+.012*t),-.213-.011*sin(pi*t),.975-(.159+.018*s)*t)) for t in np.linspace(0,1,20)]
    for j,p in enumerate(path):
        p.y+=.004-.029*j/19
    lock(path,[.007 if j<17 else .011 for j in range(20)],[V((0,-1,0))]*20,rope,1,{'pelvis':1})
path=[V((.015+.019*cos(a),-.217+.009*sin(2*a),.968+.013*sin(a))) for a in np.linspace(0,2*pi,32)]
lock(path,[.008]*32,[V((0,-1,0))]*32,rope,1,{'pelvis':1})
finish('Cord')

# Two optional pose correctives, in rest space. Pivot the front panels at the belt.
for m in parts[-2:]:
    # Godot generates blend-shape tangents even for vertex-painted materials.
    # Project each face on its dominant plane, no texture atlas is needed here.
    uv=m.data.uv_layers.new(name='Local')
    for face in m.data.polygons:
        axis=max(range(3),key=lambda j:abs(face.normal[j]))
        for loop in face.loop_indices:
            p=m.data.vertices[m.data.loops[loop].vertex_index].co
            uv.data[loop].uv=(p[(axis+1)%3],p[(axis+2)%3])
    m.shape_key_add(name='Basis')
    for angle in [32,65]:
        key=m.shape_key_add(name='Bend'+str(angle))
        key.value=0.0
        for v in m.data.vertices:
            x,y,z=v.co
            amount=min(1,max(0,(-y+.008)/.16))
            if m.name=='Wrap' and v.index>=800:
                # Each side panel flexes with its own thigh, avoiding shear across folds.
                panel=(v.index-800)//304
                amount=[.31,.31,0,0,.88,.88,0,0,1,0][panel]
            a=radians(angle*1.08)*amount
            length=max(0,.969-z)
            spread=1+angle*.0022*min(1,length/.095)
            clearance=(angle/65)**3*gauss(abs(x),.127,.075)*min(1,max(0,-y/.070))
            clearance*=min(1,max(0,(1.007-z)/.067))*gauss(z,.918,.126)
            key.data[v.index].co=(x*spread,y-length*sin(a)-.028*clearance,
                                  z+length*(1-cos(a))+.040*clearance)

for s in (-1,1):
    foot='foot_'+side(s)
    ball='ball_'+side(s)
    def shoe(x,y,z,c):
        f=min(1,max(0,(-.107-y)/.066))
        vertex((s*x,y,z),c,{foot:1-f,ball:f})
    # Closed cross sections, sole and forefoot.
    sections=[(-.227,.202,.004,.021),(-.222,.202,.032,.036),(-.20,.202,.049,.048),
              (-.17,.204,.056,.055),(-.14,.206,.057,.063),(-.11,.206,.056,.077),
              (-.083,.207,.051,.090),(-.03,.204,.045,0),(.026,.201,.040,0),
              (.05,.20,.030,0),(.058,.20,.006,0)]
    for upper in (False,True):
        rows=sections[:7] if upper else sections
        for y,x,w,h in rows:
            for j in range(24):
                a=j*pi/12
                u=cos(a)
                z=sin(a)
                if upper:
                    shoe(x+w*u,y,.005+(h-.005)*max(z,0)**.62,tint((.39,.229,.153),.99+.08*cos(4*a)))
                else:
                    shoe(x+(w+.004)*u,y,.009 if z>0 else -.009,(.237,.138,.096))
        loft(len(rows),24,caps=True,reverse=s>0)
    for k in range(3):
        path=[]
        normals=[]
        for i in range(49):
            a=i*pi/24
            f=i/48
            angle=a if not k else (1 if k==1 else -1)*(1.49-3.43*f**1.8)
            z=.124 if not k else .005+.118*f
            y=-.011-(.046 if not k else .046+.052*(1-f))*cos(angle)
            width=.034 if not k else .048-.014*f
            path.append(V((s*(.202+width*sin(angle)),y,z)))
            normals.append(V((s*sin(angle),-cos(angle),0)))
        lock(path,[.010]*49,normals,(.407,.245,.164),.19,{foot:1},6)
finish('Leather')

def pose(settings):
    for p in rig.pose.bones:
        p.matrix_basis=Matrix.Identity(4)
    for name,(axis,degrees) in settings.items():
        p=rig.pose.bones[name]
        r=p.bone.matrix_local.to_3x3()
        p.matrix_basis=(r.inverted()@Matrix.Rotation(radians(degrees),3,axis)@r).to_4x4()
    bpy.context.view_layer.update()

pose({})
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=rig
report={'blender':bpy.app.version_string,'components':{},'poses':{},'checks':{}}
for m in parts:
    m.select_set(True)
    w=lab.weights(m)
    m.data.calc_loop_triangles()
    report['components'][m.name]=dict(vertices=len(w),polygons=len(m.data.polygons),
        triangles=len(m.data.loop_triangles),materials=len(m.data.materials))
    report['checks']['weights '+m.name]=all(0<len(x)<=4 and abs(sum(x.values())-1)<.0001 for x in w)
    report['checks']['geometry '+m.name]=not m.data.validate() and bool(np.isfinite(lab.xyz(m.data)).all())
rig.select_set(True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'candidate.blend'),copy=True)
bpy.ops.export_scene.gltf(filepath=str(out/'candidate.glb'),export_format='GLB',use_selection=True,
                          export_animations=False,export_extras=False)
report['build_seconds']=time.perf_counter()-start
report['checks']['unchanged weights']=base_weights==lab.weights(body)
report['checks']['rig']=len(rig.data.bones)==53
conv=Matrix.Rotation(-pi/2,4,'X')
def point(p):
    return list(conv@p)
skeleton={b.name:[point(b.head_local),point(b.tail_local)] for b in rig.data.bones}
def grips():
    return {s:(rig.matrix_world @ rig.pose.bones['hand_'+s].matrix).inverted() @
            o['Rod_'+s].matrix_world for s in 'lr'}
initial=grips()
report['anchors']={s:point(o['Rod_'+s].matrix_world.translation) for s in 'lr'}
(out/'wire.json').write_text(json.dumps({m.name:[[point(v.co) for v in m.data.vertices],
    [list(e.vertices) for e in m.data.edges]] for m in parts}))
report['checks']['full topology']=all([tuple(p.vertices) for p in body.data.polygons]==
    [tuple(p.vertices) for p in m.data.polygons] for m in [baseline,o['FullFour']])
report['checks']['grips']=all('hand_'+s in skeleton and 'Rod_'+s in o for s in 'lr')
report['checks']['head binding']=all(w=={'head':1.0} for m in parts[1:4] for w in lab.weights(m))
tests={'raise120':lab.arm(120),'stride':{'thigh_l':('X',-32),'thigh_r':('X',24),'calf_r':('X',28),
       'upperarm_r':('X',-24),'upperarm_l':('X',18)},'elbow':{'lowerarm_r':('X',-62),'lowerarm_l':('X',-62)},
       'knee':{'calf_l':('X',67)},'head':{'head':('Z',42)}}
tests.update(dict(frames()))
tests.update(dict(holdout()))
tests.update(dict(extra()))
samples={m.name:lab.measurement(m) for m in parts}
baseline.hide_set(False)
compare=lab.measurement(baseline)
def tree(m):
    mesh=lab.ev(m)
    return BVHTree.FromPolygons([v.co for v in mesh.vertices],[p.vertices[:] for p in mesh.polygons])
motion={}
for name,settings in tests.items():
    lift=max(0,*[-settings.get('thigh_'+s,('X',0))[1] for s in 'lr'])
    bend=[max(0,min(lift/32,(65-lift)/33)),min(1,max(0,(lift-32)/33))]
    for m in parts[4:6]:
        for k,value in zip(['Bend32','Bend65'],bend):
            m.data.shape_keys.key_blocks[k].value=value
    apply_pose(rig,pose,settings)
    bpy.context.view_layer.update()
    ground=min(v.co.z for v in lab.ev(parts[-1]).vertices)
    motion[name]=dict(offset=-ground,bend=bend,transforms={b.name:[list(v) for v in
        (conv@b.matrix@b.bone.matrix_local.inverted()@conv.inverted()).transposed()] for b in rig.pose.bones})
    skin_tree=tree(body)
    stats={m.name:samples[m.name]() for m in parts}
    hits={m.name:len(skin_tree.overlap(tree(m))) for m in parts[3:]}
    before=compare()
    error=max(abs(value[i][j]-initial[s][i][j]) for s,value in grips().items()
              for i in range(4) for j in range(4))
    report['checks']['socket '+name]=error<.00001
    report['poses'][name]=dict(stretch=stats,hits=hits,original=before)
    report['checks']['regression '+name]=not set(stats['Fixed']['anomalies']).difference(before['anomalies'])
    report['checks']['stretch '+name]=max(x['max'] for x in stats.values())<=3
    report['checks']['intersection '+name]=sum(hits.values())==0
(out/'motion.json').write_text(json.dumps(dict(skeleton=skeleton,frames=motion)))
report['total_seconds']=time.perf_counter()-start
(out/'audit.json').write_text(json.dumps(report,indent=2))
