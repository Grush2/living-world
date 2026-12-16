"""Дополнительные пробы. Контрольные комбинации исключены из обучения форм."""
from mathutils import Matrix
from math import sin,pi

def extend(frames,curve,labels,rig,conv):
    flip=Matrix.Diagonal((-1.,1.,1.,1.))
    source=frames['raise120']
    mirror={}
    for n,c in source['transforms'].items():
        other=n[:-1]+('r' if n[-1]=='l' else 'l') if n.endswith(('_r','_l')) else n
        mirror[other]=list(map(list,flip@Matrix(c)@flip))
    frames['right120']=dict(source,transforms=mirror)
    rest={b.name:conv@b.matrix_local for b in rig.data.bones}
    def local(label):
        mat={n:Matrix(c).transposed()@rest[n] for n,c in frames[label]['transforms'].items()}
        return {b.name:mat[b.parent.name].inverted()@mat[b.name] if b.parent else mat[b.name] for b in rig.data.bones}
    neutral=local('reference')
    for prefix,lower,upper in [('armsL','reference','raise120'),('armsR','reference','right120'),
                               ('holdTurn','rise04','turn5'),('holdStep','left4','right120'),
                               ('holdReach','walk06','elbow')]:
        lo,hi=local(lower),local(upper)
        for i in range(1,13):
            t=sin(i*pi/24)
            pose={}
            for b in rig.data.bones:
                n=b.name
                m=lo[n] if n in ('Root','pelvis') or n.startswith(('thigh','calf','foot','ball')) else hi[n]
                pose[n]=(pose[b.parent.name] if b.parent else Matrix.Identity(4))@neutral[n].lerp(m,t)
            label=prefix+'%02d'%i
            frames[label]=dict(transforms={n:list(map(list,(m@rest[n].inverted()).transposed())) for n,m in pose.items()},
                offset=frames['reference']['offset']*(1-t)+frames[lower]['offset']*t,
                bend=[t*x for x in frames[lower]['bend']])
            curve[label]=curve[lower]*t
            labels.append(label)
