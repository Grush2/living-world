"""Vertex-to-solid distances in each grip frame, in metres."""
import sys,json
from pathlib import Path
import numpy as np
sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).parent))
from contacts041 import read,load,skin,interpolate

def distance(points,tag):
    if tag in ('box','block','stick','plank'):
        half=dict(box=[.014,.028,.014],block=[.0475,.092,.0475],stick=[.016,.016,.18],plank=[.305,.0165,.0165])[tag]
        return np.max(abs(points)-half,axis=1)
    if tag=='orb':
        return np.linalg.norm(points,axis=1)-.032
    return np.maximum(np.linalg.norm(points[:,[0,2]],axis=1)-dict(check32=.016,check42=.021,medium=.0185,thin=.014,thick=.023,bar=.017)[tag],abs(points[:,1])-(.32 if tag=='bar' else .115))

def evaluate(root,source,middle=False):
    c=read(root/'contract.json')
    reg=read(root/'registry.json')['clips']
    frames=read(root/'motion.json')['frames']
    conv=np.array([[1.,0,0,0],[0,0,1,0],[0,-1,0,0],[0,0,0,1]])
    results={}
    for p in 'ABC':
        mesh=load(source/'godot'/(p+'fitted.glb'),'Fixed')
        profile=read(source/(p+'.json'))
        anchors=profile['anchors']
        dom=np.array(mesh['bones'])[np.take_along_axis(mesh['JOINTS_0'],mesh['WEIGHTS_0'].argmax(1)[:,None],axis=1)[:,0]]
        for k,spec in reg.items():
            tag={'under':'bar','mixed':'bar','carry':'orb','bar':'bar','use':'thin','pickup':'orb'}.get(k,k.removeprefix('demo_'))
            if tag not in ('bar','thin','orb','box','thick','medium','check32','check42'):continue
            for idx,key in enumerate(spec['keys']):
                if middle and idx==len(spec['keys'])-1:continue
                if 'mounts' in c and k=='use' and not 6<=idx<=24:continue
                f=frames[key]['transforms']
                if middle:
                    f=interpolate(f,frames[spec['keys'][idx+1]]['transforms'],c['bones'])
                ch=profile['channels'][key]
                if middle:ch={n:(v+profile['channels'][spec['keys'][idx+1]][n])*.5 for n,v in ch.items()}
                x=skin(mesh,f,ch)
                for s in 'rl':
                    if s=='l' and k in ('pickup','carry','use'):continue
                    wrist='hand_'+s
                    mat=np.array(f[wrist]).T@conv@np.array(c['bones'][wrist]['rest'])@np.array(c['grips'][s])
                    mask=np.array([n.endswith('_'+s) and n.startswith(('hand','thumb','index','middle','ring','pinky')) for n in dom])
                    prop=tag
                    if 'mounts' in c:
                        mat=mat@np.array(c['mounts'][s][tag])
                        if k=='pickup' and (idx<16 or (idx+.5*middle>32 and 'carry' not in reg)):
                            mat=np.array(frames['pickup_16']['transforms'][wrist]).T@conv@np.array(c['bones'][wrist]['rest'])@np.array(c['grips'][s])@np.array(c['mounts'][s][tag])
                    elif k=='bar':
                        mat=np.eye(4)
                        mat[:3,3]=anchors[key][s]
                        mat[0,3]=0
                        prop='plank'
                    elif k=='pickup':
                        mat[:3,:3]=np.eye(3)
                        if idx<24:
                            mat[:3,3]=anchors['pickup_24'][s]
                            mat[1,3]=.083
                        prop='block'
                    else:prop='stick'
                    if tag=='bar' and 'carry' in reg:
                        if s=='r':
                            primary=mat.copy()
                            if idx==0:
                                other=np.array(f['hand_l']).T@conv@np.array(c['bones']['hand_l']['rest'])@np.array(c['grips']['l'])@np.array(c['mounts']['l']['bar'])
                                secondary=(np.linalg.inv(mat)@other)[:3,3]
                        mat=primary.copy()
                        mat[:3,3]+=mat[:3,:3]@(secondary*.5)
                    q=(x[mask]-mat[:3,3])@mat[:3,:3]
                    dist=distance(q,prop)
                    parts={n:round(float(dist[np.char.startswith(dom[mask],n)].min()*1000),2) for n in ('hand','thumb','index','middle','ring','pinky')}
                    tri=mesh['tri']
                    faces=tri[mask[tri].all(1)]
                    coords=(x[faces]-mat[:3,3])@mat[:3,:3]
                    extra=np.concatenate([coords.mean(1),*((coords[:,j]+coords[:,(j+1)%3])*.5 for j in range(3))])
                    depth=max(0.,-min(parts.values()),-1000*float(distance(extra,prop).min()))
                    results[p+key+s]=dict(mm=parts,center=mat[:3,3].tolist(),floor=float(x[mask,1].min()+.009),depth=round(depth,3))
                    if '--tips' in sys.argv:
                        named=dom[mask]
                        results[p+key+s]['distal']={d:round(float(dist[named==d+'_03_'+s].min()*1000),2)
                            for d in ('thumb','index','middle','ring','pinky') if np.any(named==d+'_03_'+s)}
    return results

if __name__=='__main__':
    source,root,dest=map(Path,sys.argv[-3:])
    middle='--mid' in sys.argv
    (dest/('solid_mid.json' if middle else 'solid.json')).write_text(json.dumps(evaluate(root,source,middle),indent=2))
