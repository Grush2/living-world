"""Read the documented ZYX CMU BVH subset, without add-ons."""
import sys,math,json,hashlib
from mathutils import Matrix as M,Vector as V
from pathlib import Path

def read(path):
    header,motion=path.read_text().split('MOTION')
    nodes=[]
    stack=[]
    for line in header.splitlines():
        p=line.split()
        if not p:continue
        if p[0] in ('JOINT','ROOT','End'):stack.append(p[1] if p[0]!='End' else None)
        elif p[0]=='}':stack.pop()
        elif p[0]=='OFFSET':offset=V(tuple(map(float,p[1:])))
        elif p[0]=='CHANNELS':
            assert p[-3:]==['Zrotation','Yrotation','Xrotation']
            nodes.append((stack[-1],stack[-2] if len(stack)>1 else None,offset))
    lines=motion.strip().splitlines()
    assert abs(float(lines[1].split()[-1])-1/120)<1e-6
    result=[]
    for line in lines[2:]:
        if not line.strip():continue
        v=list(map(float,line.split()))
        assert len(v)==3+3*len(nodes)
        world={}
        for i,(name,parent,off) in enumerate(nodes):
            mat=world[parent]@M.Translation(off) if parent else M.Rotation(math.pi/2,4,'X')@M.Translation(V(v[:3]))
            for j,axis in enumerate('ZYX'):
                mat @= M.Rotation(math.radians(v[3+3*i+j]),4,axis)
            world[name]=mat
        result.append({n:m.translation for n,m in world.items()})
    assert len(result)==int(lines[0].split()[-1])
    return result

if __name__=='__main__':
    for p in Path(sys.argv[-1]).glob('*.bvh'):
        data=read(p)
        print(p.name,len(data),list(map(tuple,[data[0]['Hips'],data[-1]['Hips']])))
        print('hips',[(i,round(x['Hips'].z,1)) for i,x in enumerate(data) if i%max(1,len(data)//12)==0])
        if p.stem.startswith('02'):
            print('feet',[(i,round(x['LeftFoot'].z,1),round(x['RightFoot'].z,1)) for i,x in enumerate(data) if i%15==0])
        print('min',min((x['Hips'].z,i) for i,x in enumerate(data)),min((x[s+'Hand'].z,i,s) for i,x in enumerate(data) for s in ('Left','Right')))

WINDOWS={'idle':('82_08',40,340),'walk':('02_01',126,254),'run':('02_03',41,130),
         'down':('22_14',101,208),'up':('22_14',208,315),'pickup':('26_09',87,444)}

def sample(folder):
    cache={}
    output={}
    for name,(stem,start,end) in WINDOWS.items():
        path=folder/(stem+'.bvh')
        if stem not in cache:cache[stem]=read(path)
        raw=cache[stem][start:end+1]
        left=sum((v['LeftArm']-v['RightArm'] for v in raw),V((0,0,0)))
        rotation=M.Rotation(-math.atan2(left.y,left.x),3,'Z')
        output[name]=[{k:rotation@(v-frame['Hips']) for k,v in frame.items()} for frame in raw]
        root=[rotation@(f['Hips']-raw[0]['Hips']) for f in raw]
        for x,t in zip(output[name],root):x['travel']=t*.056
    return output

def get(data,kind,t):
    if kind not in data:return None
    clip=data[kind]
    if kind=='pickup':t=min(1,t*3)*.548+max(0,(48*t-21)/27)*.452
    i=t*(len(clip)-1)
    j=min(len(clip)-2,int(i))
    q={k:v.lerp(clip[j+1][k],i-j) for k,v in clip[j].items()}
    if kind in ('walk','run'):
        for k in q:
            if k!='travel':q[k]-=(clip[-1][k]-clip[0][k])*(.5-.5*math.cos(math.pi*t))
    return q

def pole(start,mid,end,tip,forearm,palm,d,n,solve):
    # Rotate the elbow plane around the arm reach, without changing either socket.
    axis=(tip-start).normalized()
    def trial(deg):
        pole=M.Rotation(math.radians(deg),3,axis)@(mid-start)
        joint,_=solve(start,mid,end,tip,pole)
        rot=(end-mid).rotation_difference(tip-joint).to_matrix()@forearm
        rel=rot.inverted()@palm
        v=rel@d
        lateral=abs(v.dot(n.cross(d)))
        score=max(0,lateral-.425)**2*200+rel.to_quaternion().angle**2+.00065*deg**2
        return score,joint
    return min((trial(i) for i in range(-32,33,2)),key=lambda pair:pair[0])[1]
