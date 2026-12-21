"""Профили посадки 003.3. Все координаты в метрах относительно принятого рига."""
from math import sin,cos,pi,sqrt
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
import bpy
import deformation as lab

def sat(x):
    return min(1.,max(0.,x))

def smooth(x):
    x=sat(x)
    return x*x*(3-2*x)

def mix(a,b,t):
    pairs=sorted(((n,a.get(n,0)*(1-t)+b.get(n,0)*t) for n in a.keys()|b.keys()),key=lambda x:(-x[1],x[0]))[:4]
    total=sum(x for _,x in pairs)
    return {n:x/total for n,x in pairs if x>0}

def fitted(body,mesh,relief=False,stable=False):
    # Обрезка по непрерывному полю вместо отбора целых полигонов по центрам.
    data=body.data
    weights=lab.weights(body)
    def field(p):
        x,y,z=p
        arm=.155-abs(x)-.038*smooth((z-1.26)/.132)+.039*smooth((abs(y+.014)-.015)/.08)
        if relief:
            # Уводим край из перехода между плечом и торсом, сохраняя вырез.
            arm-=.031*smooth((z-1.205)/.084)*(1-smooth((z-1.315)/.118))
        if stable and z>1.17:
            # Continuous oval clearance around the axilla.
            arm+=smooth((z-1.17)/.09)*(.012-.028*smooth((abs(y+.014)-.015)/.08))
        collar=1.469-z-(.101 if y<-.02 else .061)*max(0,1-(x/.084)**2)
        return min(z-.995,arm,collar)
    values=[field(v.co) for v in data.vertices]
    pts,faces,ws,shade=[],[],[],[]
    ids={}
    def point(a,b):
        a,b=sorted((a,b))
        t=0 if a==b else values[a]/(values[a]-values[b])
        if t<.015:
            b,t=a,0
        elif t>.985:
            a,t=b,0
        if (a,b) not in ids:
            ids[a,b]=len(pts)
            u,v=data.vertices[a],data.vertices[b]
            p=u.co.lerp(v.co,t)
            n=u.normal.lerp(v.normal,t)
            pts.append(p+n*.0075)
            ws.append(mix(weights[a],weights[b],t))
            shade.append(.68 if a!=b else 1.)
        return ids[a,b]
    data.calc_loop_triangles()
    for tri in data.loop_triangles:
        ring=[]
        verts=list(tri.vertices)
        for a,b in zip(verts,verts[1:]+verts[:1]):
            if values[a]>=0:
                ring.append(point(a,a))
            if (values[a]>=0)!=(values[b]>=0):
                ring.append(point(a,b))
        ring=list(dict.fromkeys(ring))
        if len(ring)>2:
            faces.append(ring)
    return mesh('Vest',pts,faces,ws,shade)

def skirt(body,mesh,grid,morph,length,clearance_fit=False):
    # Мерки пояса и таза. Движение колена распространяется на соседнюю, но не противоположную складку.
    p=lab.xyz(body.data)
    def bounds(z):
        row=p[(abs(p[:,2]-z)<.023)&(abs(p[:,0])<.214)]
        return np.ptp(row,axis=0)[:2]*.5
    waist=bounds(1.02)+[.012,.013]
    hips=bounds(.822)+[.019,.023]
    calf=bounds(.435)+[.029,.026]
    pts,ws,shade=[],[],[]
    delta={k:[] for k in ('LiftL','LiftR','BackL','BackR')}
    for i in range(25):
        t=i/24
        h=length*t
        q=smooth(h/.22)
        for j in range(64):
            a=2*pi*j/64
            u,v=sin(a),cos(a)
            f=(abs(u)**2.7+abs(v)**2.7)**(-1/2.7)
            fold=(.007*sin(11*a+.6*t)+.003*cos(17*a))*smooth(t*3)
            rx,ry=waist*(1-q)+hips*q+np.array([.029,.026])*t+fold
            if clearance_fit:
                rx+=.008*q+max(0.,calf[0]+.015-hips[0])*.65*smooth((h-.31)/.26)
            clearance=.024*smooth(h/.075)*(1-smooth((h-.119)/.117))*smooth(-v)
            pts.append((rx*u*f,-.035+.023*q-ry*v*f+clearance,1.027-h+.005*cos(9*a)*t))
            spine=.38*(1-smooth(h/.092))
            ws.append({'pelvis':1-spine,'spine_01':spine})
            shade.append((1+.12*sin(11*a+.6*t))*(.62 if i<2 or i==23 else 1))
            for s,sign in [('L',1),('R',-1)]:
                side=.5+.46*sign*u
                front=.52+.48*v
                push=side*front
                delta['Lift'+s].append((.026*u*q*push,-.422*sat(h/.29)*push,
                    (.19*sat(h/.47)**1.6+.036*sin(t*pi))*push))
                delta['Back'+s].append((.024*t*u*side,.34*t*side*(1-front),.045*t*side*(1-front)))
    ob=mesh('Hem',pts,[f[::-1] for f in grid(64,25)],ws,shade)
    morph(ob,delta)

def cloak(body,mesh,grid,morph,free=False):
    surface=lab.xyz(body.data)
    shoulder=surface[(abs(surface[:,0])>.13)&(abs(surface[:,0])<.19)&(surface[:,2]>1.39)]
    lift=max(0.,float(shoulder[:,2].max())-1.446)
    pts,ws,shade=[],[],[]
    delta={'BackL':[],'BackR':[],'Bowing':[]}
    for i in range(25):
        t=i/24
        for j in range(64):
            u=2*j/63-1
            x=u*(.164+.112*t)
            neck=smooth(1-abs(u)*1.72)
            y=.117+.045*sat(t/.48)+.052*t-.022*u*u+.012*sin(14*u)*t
            z=1.535-1.005*t-.047*u*u
            w={'spine_03':1.}
            if i<4:
                y=(.060*neck-.055*(1-neck))*(1-i/3)+(.119-.017*u*u)*i/3
                z=1.504-.048*u*u-.007*i*i+lift*smooth(abs(u)*1.4)
                if free:
                    y+=.024*(1-i/3)*smooth(1-abs(u)*1.3)
                    z+=.007*u*u
                    x*=.94+.06*i/3
            else:
                w=mix(w,{'pelvis':1.},smooth((t-.16)/.38))
            # Плавное влияние плечевого пояса вместо скачков ближайшей вершины.
            side='l' if u>0 else 'r'
            factor=smooth(abs(u)*1.12)*(1-smooth(t/.25))
            w=mix(w,{'clavicle_'+side:.80,'upperarm_'+side:.20},factor)
            pts.append((x,y,z))
            ws.append(w)
            shade.append((1+.11*sin(14*u))*(.57 if j in (0,1,62,63) or i==23 else 1))
            for s,sign in [('L',1),('R',-1)]:
                side=.5+.36*u*sign
                delta['Back'+s].append((.026*sign*t*t,.228*t*t*side,.03*t*side))
            delta['Bowing'].append((0,-.116*t**2+.023*sin(t*pi),.048*t*t))
    ob=mesh('Cape',pts,grid(64,25,False),ws,shade)
    morph(ob,delta)

def cap(body,hair,mesh,grid):
    # Кольца строятся по сечениям черепа. Внутренний кант и внешний купол образуют одну оболочку.
    xyz=lab.xyz(body.data)
    center=-.052
    short=hair.copy()
    short.data=hair.data.copy()
    short.name='Short'
    bpy.context.scene.collection.objects.link(short)
    for v in short.data.vertices:
        x,y,z=v.co
        f=smooth((z-1.594)/.048)
        v.co=(x*(1-.39*f),center+(y-center)*(1-.42*f),z-.59*max(0,z-1.649))
    short.data.update()
    top=xyz[:,2].max()
    pts,shade=[],[]
    for z,margin in [(1.656,.006),(1.639,.006),(1.639,.014),(1.647,.015),(1.661,.014),(1.666,.010),
                     (1.686,.012),(1.706,.013),(top-.007,.016),(top+.009,.009)]:
        row=xyz[(xyz[:,2]>min(z,top-.009)-.012)&(xyz[:,2]<z+.015)]
        radius=np.sqrt((row[:,0]/.79)**2+(row[:,1]-center)**2).max()+margin
        for j in range(64):
            a=j*pi/32
            pts.append((.79*radius*sin(a),center-radius*cos(a),z))
            shade.append(.52 if z<=1.661 else 1.)
    mesh('Cap',pts,grid(64,10)+[tuple(range(576,640))],[{'head':1}]*len(pts),shade)

def extend(frames,curve,labels,rig,conv,extra=None):
    # Зеркальная поза в мировых осях с обменом анатомических сторон.
    flip=Matrix.Diagonal((-1.,1.,1.,1.))
    for j in range(1,6):
        src='knee_up'+str(j)
        key='left'+str(j)
        frame=frames[src]
        ts={}
        for n,c in frame['transforms'].items():
            opposite=n[:-1]+('r' if n[-1]=='l' else 'l') if n.endswith(('_r','_l')) else n
            ts[opposite]=list(map(list,flip@Matrix(c)@flip))
        frames[key]=dict(frame,transforms=ts)
        labels.append(key)
        curve[key]=0.
    # Интерполяция локальных вращений, с восстановлением цепочки костей от корня.
    rest={b.name:conv@b.matrix_local for b in rig.data.bones}
    def local(label):
        mat={n:Matrix(c).transposed()@rest[n] for n,c in frames[label]['transforms'].items()}
        return {b.name:mat[b.parent.name].inverted()@mat[b.name] if b.parent else mat[b.name] for b in rig.data.bones}
    ref='reference'
    sequences={'pace':(['walk%02d'%j for j in range(16)]+['walk00'],3),
               'sit':([ref]+['rise%02d'%j for j in range(1,13)],4),
               'knees':([ref]+[p+str(i) if i else ref for p in ['left','knee_up'] for i in [1,2,3,4,5,4,3,2,1,0]],3),
               'look':([ref,'head',ref,'head',ref],18)}
    if extra:
        sequences=extra
    for clip,(keys,n) in sequences.items():
        for i,(a,b) in enumerate(zip(keys,keys[1:])):
            u,v=local(a),local(b)
            for k in range(n):
                t=k/n
                key=clip+'%03d'%(n*i+k)
                pose={}
                for bone in rig.data.bones:
                    name=bone.name
                    m=u[name].lerp(v[name],t)
                    pose[name]=pose[bone.parent.name]@m if bone.parent else m
                ts={name:list(map(list,(m@rest[name].inverted()).transposed())) for name,m in pose.items()}
                frames[key]=dict(transforms=ts,offset=(1-t)*frames[a]['offset']+t*frames[b]['offset'],
                    bend=[(1-t)*x+t*y for x,y in zip(frames[a]['bend'],frames[b]['bend'])])
                curve[key]=(1-t)*curve[a]+t*curve[b]
                labels.append(key)
