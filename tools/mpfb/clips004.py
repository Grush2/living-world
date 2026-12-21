"""Shared in-place curves, Blender metres. No dependency on actor identity."""
from math import sin,cos,pi
from mathutils import Vector as V, Matrix as M
import hashlib,json

FPS=24
def rot(a,axis='X'):
    return M.Rotation(a,4,axis)

def solve(a,b,c,target,pole):
    axis=target-a
    l=min(axis.length,(b-a).length+(c-b).length-.0001)
    axis.normalize()
    u=((b-a).length_squared-(c-b).length_squared+l*l)/(2*l)
    mid=a+axis*u+(pole-axis*pole.dot(axis)).normalized()*max(0,(b-a).length_squared-u*u)**.5
    return mid,a+axis*l

def offset(a,b,r):
    return M.Translation(b)@r@M.Translation(-a)

def pose(rest,parents,kind,t,extra_drop=0.,stable=False,src=None):
    wave=2*pi*t
    gait=kind in ('walk','run')
    fast=kind=='run'
    step=cos(wave) if gait else 0
    ease=.5-.5*cos(pi*t)
    reach=sin(pi*t)**2
    pick=reach if kind=='pickup' else 0
    use=reach if kind=='use' else 0
    squat={'down':ease,'up':1-ease,'crouch':1,'pickup':pick}.get(kind,0)
    breath=sin(wave) if kind in ('idle','crouch') else 0
    lean=.45*squat+.94*pick+.1*use+(.18 if fast else .06 if gait else 0)+.012*breath
    drop=(.069 if fast else .044)+(.044 if fast else .023)*cos(2*wave-0.8) if gait else .021+.27*squat+.115*pick-.003*breath
    drop+=.038*pick+extra_drop
    sway=(.032 if fast else .05)*sin(wave) if gait else .006*breath
    if src and gait:
        h=src['LeftUpLeg']-src['RightUpLeg']
        sway=.5*sway-.5*(src['LeftFoot'].x+src['RightFoot'].x)*.021
        drop+=.009
    tr={'Root':M.Identity(4),'pelvis':M.Translation((sway,.137*squat-.105*pick,-drop))}
    if stable and gait:
        tr['pelvis'] @= offset(rest['pelvis'],rest['pelvis'],rot(.045*step if not src else .7*h.y/h.length,'Z')@rot(.024*sin(wave),'Y'))
    turn=-.13*step-.18*use
    if src and gait:
        shoulder_axis=src['LeftArm']-src['RightArm']
        turn=.8*shoulder_axis.y/shoulder_axis.length-.7*h.y/h.length
        lean=.5*lean-.5*src['Neck'].normalized().y
    for n,f in [('spine_01',.48),('spine_02',.27),('spine_03',.25),('neck_01',-.32),('head',-.21)]:
        tr[n]=tr[parents[n]]@offset(rest[n],rest[n],rot(lean*f)@rot(turn*f,'Z'))
    for i,s in enumerate('lr'):
        sign=1-2*i
        phase=(t+.5*i)%1
        stance=.375 if fast else .54
        u=max(0,(phase-stance)/(1-stance))
        dist=.53 if fast else .45
        y=dist*(phase/stance-.5) if not u else dist*(.5-u+sin(2*pi*u)*.24)
        lift=sin(pi*u)**2
        a,b,c=[n+'_'+s for n in ('thigh','calf','foot')]
        hip=tr['pelvis']@rest[a]
        foot=V((sign*(.09 if gait else .146),rest[c].y+(y if gait else 0),rest[c].z+((.245 if fast else .115)*lift if gait else 0)))
        prefix='Left' if not i else 'Right'
        if src and gait:
            ankle=src[prefix+'Foot']
            foot.z+=lift*(.38*(max(0.,ankle.z*.056+.85)-(.245 if fast else .115)*lift))
            foot.y+=lift*.42*(ankle.y*.056-y)
        shift=hip-rest[a] if stable else tr['pelvis'].translation
        knee,end=solve(hip,rest[b]+shift,rest[c]+shift,foot,V((sign*.13,-1,0)))
        for n,m,x,z in [(a,b,hip,knee),(b,c,knee,end)]:
            tr[n]=offset(rest[n],x,(rest[m]-rest[n]).rotation_difference(z-x).to_matrix().to_4x4())
        tr[c]=offset(rest[c],end,rot((.85 if fast else .38)*lift*(1-u) if gait else 0))
        shoulder,elbow,wrist=[n+'_'+s for n in ('upperarm','lowerarm','hand')]
        start=tr['spine_03']@rest[shoulder]
        swing=-sign*step*(.66 if fast else .39)
        angle=swing+.51*squat+.7*(use if i else 0)-.16-.24*fast+.014*breath
        bend=(1.34 if fast else .34)+.26*squat+.48*(use if i else 0)
        if stable and gait:
            bend+=.105*sign*sin(wave-.3)
            angle+=.052*sign*sin(wave)
        if stable and kind=='idle':
            angle+=.029*breath
            bend+=.021*breath
        if i and pick:
            angle=angle*(1-pick)-.12*pick
            bend=bend*(1-pick)+.16*pick
            if stable:
                angle-=.12*pick
                bend+=.46*pick
        if src:
            from math import atan2
            def pitch(a,b):
                vector=src[prefix+b]-src[prefix+a]
                return atan2(-vector.y,-vector.z)
            weight=.88 if gait else (.16 if kind=='idle' else .43)*sin(pi*t)**2
            if kind=='pickup':weight=0 if i else .45*pick
            upper=pitch('Arm','ForeArm')
            lower=pitch('ForeArm','Hand')
            bend+=weight*(max(.07,min(2.15,lower-upper))-bend)
            angle+=weight*(upper-angle)
        for n,m,ang in [(shoulder,elbow,angle),(elbow,wrist,angle+bend)]:
            axis=V((sign*(.16 if n==shoulder else -.055),-sin(ang),-cos(ang))).normalized()
            delta=rest[m]-rest[n]
            tr[n]=offset(rest[n],start,delta.rotation_difference(axis).to_matrix().to_4x4())
            start+=axis*delta.length
        tr[wrist]=tr[elbow]
        if kind=='bar':
            # Symmetric offline solve. The prop has one parent, the right grip.
            axis=V((sign*.21,-.335-.045*reach,1.02+.15*reach))
            start=tr['spine_03']@rest[shoulder]
            delta=start-rest[shoulder]
            mid,end=solve(start,rest[elbow]+delta,rest[wrist]+delta,axis,V((sign*.45,1,-1)))
            for n,m,x,z in [(shoulder,elbow,start,mid),(elbow,wrist,mid,end)]:
                tr[n]=offset(rest[n],x,(rest[m]-rest[n]).rotation_difference(z-x).to_matrix().to_4x4())
            tr[wrist]=offset(rest[wrist],end,rot(.37))
    def inherit(n):
        if n not in tr:
            tr[n]=inherit(parents[n])
        return tr[n]
    return {n:inherit(n) for n in rest},squat

def build(rig,conv,frames,curve,contract,hands=False,stable=False,capture=None):
    rest={b.name:b.head_local.copy() for b in rig.data.bones}
    parents={k:v['parent'] for k,v in contract['bones'].items()}
    clips={}
    if hands:
        import hands041 as hand
        if stable:
            hand.configure()
        tails={b.name:b.tail_local.copy() for b in rig.data.bones}
    if capture:
        import capture043 as cmu
        data=cmu.sample(capture)
        hand.alternative(rest)
        contract['capture']={k:dict(window=v,sha256=hashlib.sha256((capture/(v[0]+'.bvh')).read_bytes()).hexdigest(),root_m=[list(x['travel']) for x in data[k]]) for k,v in cmu.WINDOWS.items()}
    basis=hashlib.sha256(json.dumps(contract['bones'],sort_keys=True).encode()).hexdigest()
    lengths=dict(idle=60,walk=24,run=16,crouch=48,down=18,up=18,pickup=48,use=30,bar=24)
    if stable:
        lengths.update(under=24,mixed=24)
    for clip,count in lengths.items():
        kind='bar' if clip in ('mixed','under') else clip
        loop=kind in ('idle','walk','run','crouch')
        keys=[]
        events=[]
        if kind in ('walk','run'):
            events=[[0,'foot_l'],[count//2,'foot_r']]
        if kind in ('pickup','use'):
            events=[[count//2,'hand_contact' if kind=='pickup' else 'visual_interact']]
        if not loop:
            events.append([count,'finished'])
        for j in range(count+1):
            t=j/count
            phase=t
            if hands and kind=='pickup':
                phase=.5*min(1,t/.333333333,(1-t)/.333333333)
                phase-=.148*hand.smooth((t-.4375)/.0625)*hand.smooth((.5625-t)/.0625)
                if stable:
                    phase=.5*min(j/16,1)+.5*max(0,(j-21)/27)
            src=cmu.get(data,kind,t) if capture else None
            tr,squat=pose(rest,parents,kind,phase,stable=stable,src=src)
            if hands:
                hand.apply(tr,rest,tails,kind,t,action=clip)
                if kind=='pickup':
                    if j==0:
                        ground=pose(rest,parents,kind,.5,stable=stable)[0]
                        hand.apply(ground,rest,tails,kind,1/3)
                        bias=(ground['hand_r']@hand.mount(rest,'r','orb')).translation.z+.009-.032
                    tr,squat=pose(rest,parents,kind,phase,bias*sin(pi*phase)**2,stable,src)
                    hand.apply(tr,rest,tails,kind,t)
                if clip=='mixed':
                    # Rigid bar, right hand leads. Solve the left elbow without stretching.
                    l,r=[(tr['hand_'+s]@hand.mount(rest,s,'bar')).translation for s in 'lr']
                    shift=V((0,r.y-l.y,r.z-l.z))
                    a,b,c='upperarm_l','lowerarm_l','hand_l'
                    start,mid,end=[tr[n]@rest[n] for n in (a,b,c)]
                    joint,tip=solve(start,mid,end,end+shift,mid-start)
                    if capture:
                        _,d,n,_=hand.axes(rest,'l')
                        joint=cmu.pole(start,mid,end,tip,tr[b].to_3x3(),tr[c].to_3x3(),d,n,solve)
                    for n,x,y,u,v in [(a,start,mid,start,joint),(b,mid,end,joint,tip)]:
                        tr[n]=offset(x,u,(y-x).rotation_difference(v-u).to_matrix().to_4x4())@tr[n]
                    for n in tr:
                        if n.endswith('_l') and n.startswith(('hand','thumb',*hand.DIGITS)):
                            tr[n]=M.Translation(tip-end)@tr[n]
            key=clip+'_'+str(j)
            keys.append(key)
            frames[key]=dict(transforms={n:list(map(list,(conv@m@conv.inverted()).transposed())) for n,m in tr.items()},
                offset=.009,bend=[min(1,2*squat)*(1-squat),squat])
            curve[key]=squat
        clips[clip]=dict(id='human.'+clip+'.01',category='interaction' if kind in ('pickup','use') else 'locomotion',
            version=3,variant='default',duration=count/FPS,loop=loop,speed=1,keys=keys,events=events,
            requires=['free_right'] if kind in ('pickup','use') else [],stride={'walk':.45/.54,'run':.53/.375}.get(kind,0),
            exits=dict(down=['crouch'],up=['idle'],idle=['walk','down','use','pickup'],walk=['idle','run'],
                run=['walk'],crouch=['up'],pickup=['idle'],use=['idle'],bar=[])[kind])
    clips['bar'].update(category='diagnostic',requires=['two_hands'])
    if hands:
        clips['pickup']['events']=[[16,'hand_contact'],[21,'closed'],[24,'hold'],[28,'release'],[48,'finished']]
        if stable:
            clips['pickup'].update(events=[[16,'hand_contact'],[21,'closed'],[24,'hold'],[48,'finished']],exits=['carry'])
            frames['carry_0']=frames['carry_1']=frames['pickup_48']
            curve['carry_0']=curve['carry_1']=0.
            clips['carry']=dict(id='human.carry',category='interaction',variant='held',duration=1/FPS,loop=True,speed=1,keys=['carry_0','carry_1'],events=[],requires=['orb'],stride=0,exits=[])
            for clip in ('bar','under','mixed'):
                clips[clip].update(category='diagnostic',requires=['two_hands'],variant=clip)
        for tag in [*hand.POSES,*hand.PROPS]:
            if tag=='bar':
                continue
            tr,_=pose(rest,parents,'idle',0.)
            hand.apply(tr,rest,tails,'idle',0.,tag)
            keys=['demo_'+tag+str(i) for i in range(2)]
            for key in keys:
                frames[key]=dict(transforms={n:list(map(list,(conv@m@conv.inverted()).transposed())) for n,m in tr.items()},offset=.009,bend=[0,0])
                curve[key]=0.
            clips['demo_'+tag]=dict(id='pose.'+tag,category='hand',variant=tag,duration=1/FPS,loop=False,speed=1,keys=keys,events=[],requires=[],stride=0,exits=[])
    for a,b in [('idle','walk'),('walk','run'),('run','walk'),('walk','idle')]:
        keys=[]
        for i in range(9):
            key=a+'To'+b+str(i)
            keys.append(key)
            # Blend local joint frames to preserve bone lengths.
            result={}
            for bone in rig.data.bones:
                n=bone.name
                p=parents[n]
                def local(k):
                    ts=frames[k]['transforms']
                    m=M(ts[n]).transposed()@conv@bone.matrix_local
                    return (M(ts[p]).transposed()@conv@bone.parent.matrix_local).inverted()@m if p else m
                m=local(clips[a]['keys'][i-9]).lerp(local(clips[b]['keys'][i-9]),.5-.5*cos(pi*i/8))
                result[n]=result[p]@m if p else m
            frames[key]=dict(transforms={n:list(map(list,(m@(conv@rig.data.bones[n].matrix_local).inverted()).transposed())) for n,m in result.items()},offset=.009,bend=[0,0])
            curve[key]=0
        clips[a+'To'+b]=dict(id='bridge.'+a+'.'+b,category='bridge',version=3,variant='default',duration=8/FPS,loop=False,speed=1,keys=keys,events=[],requires=[],stride=0,exits=[b])
    if hands:
        for spec in clips.values():
            spec['version']=6 if capture else 5 if stable else 4
        for k in ('idleTowalk','walkTorun','runTowalk','walkToidle'):
            for key in clips[k]['keys']:
                ts=frames[key]['transforms']
                bottom=min((M(ts['foot_'+s]).transposed()@V((sign*.1982,-.009,.0149))).y+.009 for s,sign in [('l',1),('r',-1)])
                for n,m in ts.items():
                    if n!='Root':
                        m[3][1]+=max(0.,-bottom)
        contract['mounts']={s:{item:list(map(list,(rig.data.bones['hand_'+s].matrix_local@M(contract['grips'][s])).inverted()@hand.mount(rest,s,item))) for item in hand.PROPS} for s in 'lr'}
    return dict(skeleton=basis,fps=FPS,source='CMU / Bruce Hahne + Living World' if capture else 'Living World / clips004.py',license='CMU READMEFIRST.txt / NSF EIA-0196217' if capture else 'Project internal, no third-party clips',
        clips=clips,blend_seconds=.16,vat_dependencies=['rig','profile','panel','lower_layers','clip_version','sample_order'])
