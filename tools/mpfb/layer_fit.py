"""Посадка по поверхности и контроль слоёв в пространстве позы."""
import numpy as np
from math import sin,cos,pi
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import deformation as lab

def attach(body,ob,tunic):
    data=body.data
    surface=BVHTree.FromPolygons([v.co for v in data.vertices],[p.vertices[:] for p in data.polygons])
    weights=lab.weights(body)
    cape=ob.name=='Cape'
    for i,v in enumerate(ob.data.vertices):
        row=i//64
        if row> (5 if cape else 6): break
        x,y,z=v.co
        if cape:
            if row>=4: continue
            # Внешняя дуга плеча. В центре оставляем проход для шеи.
            y+=max(0.,1-abs(x)/.10)*.024*(1-row/4)
            hit,normal,face,_=surface.ray_cast((x,y,1.535),(0,0,-1),.18)
            if hit is None or normal.z<.24: continue
            target=hit+Vector((0,0,.014))
            mix=1-row/5
        else:
            d=Vector((x,y+.025,0)).normalized()
            hit,normal,face,_=surface.ray_cast((0,-.025,z),d,.24)
            if hit is None:continue
            target=hit+d*(.010 if tunic else .004)
            mix=1-min(1.,max(0.,(row-1)/5))**1.5
        v.co=v.co.lerp(target,mix)
        if row<2 and not cape:
            poly=data.polygons[face]
            j=min(poly.vertices,key=lambda j:(data.vertices[j].co-hit).length)
            for g in list(v.groups):ob.vertex_groups[g.group].remove([i])
            for n,w in weights[j].items():
                (ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n)).add([i],w,'REPLACE')
    ob.data.update()

def rear_envelope(points,layers):
    # Задняя поверхность всех нижних слоёв. Общее поле, независимо от комплекта.
    allp=np.vstack(layers)
    ys=np.full((120,100),-.5)
    def bins(p):
        return np.clip(((p[:,2]-.1)*80).astype(int),0,119),np.clip((p[:,0]*80+50).astype(int),0,99)
    np.maximum.at(ys,bins(allp),allp[:,1])
    for _ in range(2):
        ys=np.maximum.reduce([ys]+[np.roll(ys,k,a) for k in (-1,1) for a in (0,1)])
    need=np.maximum(0,ys[bins(points)]+.014-points[:,1]).reshape(25,64)
    need[:4]=0
    for _ in range(6):
        pad=np.pad(need,1,mode='edge')
        need=np.maximum(need,.245*(pad[2:,1:-1]+pad[:-2,1:-1]+pad[1:-1,:-2]+pad[1:-1,2:]))
    need[:4]=0
    points[:,1]+=need.ravel()

def intersections(ob):
    m=lab.ev(ob)
    return lab.xyz(m),[tuple(p.vertices) for p in m.polygons]

def test_layers(ob,others):
    x,f=intersections(ob)
    tree=BVHTree.FromPolygons(x,f)
    out={'self':sum(i<j and set(f[i]).isdisjoint(f[j]) for i,j in tree.overlap(tree))}
    for n,(p,faces) in others.items():
        out[n]=len(tree.overlap(BVHTree.FromPolygons(p,faces)))
    return out

def hairline(body,ob,crop,tuck=False):
    # Общая поверхность от висков к затылку под околышем.
    import bmesh
    bm=bmesh.new()
    bm.from_mesh(ob.data)
    # Убираем верхние пряди под околыш с запасом на поворот головы.
    for v in bm.verts if tuck else ():
        x,y,z=v.co
        t=max(0.,min(1.,(z-1.583)/.041))
        v.co=(x*(1-.23*t),-.052+(y+.052)*(1-.23*t),z)
    surface=BVHTree.FromPolygons([v.co for v in body.data.vertices],[p.vertices[:] for p in body.data.polygons])
    layer=bm.verts.layers.deform.verify()
    group=ob.vertex_groups['head'].index
    previous=[]
    for j in range(9):
        ring=[]
        for i in range(80):
            a=2*pi*i/80
            front=cos(a)
            low=1.556+.074*max(0.,front)+.021*abs(sin(a))+.005*sin(11*a)+(.014 if crop else 0)
            if tuck:
                low=min(low,1.614+.003*sin(7*a))
            z=low+((1.624 if tuck else 1.632)-low)*j/8
            ray=Vector((sin(a),-front,0))
            origin=Vector((0,-.052,z))
            hit,_,_,_=surface.ray_cast(origin+ray*.17,-ray,.17)
            if hit is None:hit=origin+ray*.067
            v=bm.verts.new(hit+ray*(.004+.005*(1-j/8)+.002*sin(17*a)-(.006*(j/8)**5 if tuck else 0)))
            v[layer][group]=1.
            ring.append(v)
        if previous:
            for i in range(80):
                face=bm.faces.new((previous[i-1],previous[i],ring[i],ring[i-1]))
                face.smooth=True
                for l in bm.loops.layers.color.values():
                    for loop in face.loops:loop[l]=(.068,.026,.014,1.)
        previous=ring
    for l in bm.verts.layers.float_color.values():
        for v in bm.verts:
            if v.index<0:v[l]=(.068,.026,.014,1.)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
