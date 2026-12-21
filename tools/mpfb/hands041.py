"""Shared metacarpal reference, independent digit chains and offline arm clearance."""
from math import sin,cos,pi,radians
from mathutils import Matrix as M,Vector as V
import json
from pathlib import Path
CAL={}
if Path(__file__).with_name('grips041.json').exists():
    CAL=json.loads(Path(__file__).with_name('grips041.json').read_text())

# Absolute flexion directions in the palm plane, degrees. Thumb uses opposition.
POSES={'relaxed':(17,41,57),'fist':(78,162,220),'power_grip':(56,121,176),
       'precision_grip':(42,95,142),'open_palm':(3,6,9),'spherical_grip':(36,83,127)}
PROPS={'thin':('power_grip',.014),'thick':('power_grip',.023),
       'box':('precision_grip',.014),'orb':('spherical_grip',.032),'bar':('power_grip',.017)}
DIGITS=('index','middle','ring','pinky')

STABLE=False
def configure():
    global STABLE
    if STABLE:return
    STABLE=True
    CAL.update(json.loads(Path(__file__).with_name('grips042.json').read_text()))
    # Interpolate cylinder controls, without fitting to the validation cylinder.
    def cylinder(r):
        t=(r-.014)/.009
        return {k:[a+(b-a)*t for a,b in zip(v,CAL['thick'][k])] for k,v in CAL['thin'].items()}
    PROPS['medium']=('power_grip',.0185)
    CAL['medium']=cylinder(PROPS['medium'][1])
    CAL['power_grip']=cylinder(.017)
    CAL['fist']={'thumb':[14,18,0]}


def smooth(x):
    x=min(1.,max(0.,x))
    return x*x*(3-2*x)

def axes(rest,s):
    origin=rest['middle_01_'+s]
    d=(origin-rest['hand_'+s]).normalized()
    n=d.cross(rest['index_01_'+s]-rest['pinky_01_'+s]).normalized()*(1 if s=='l' else -1)
    w=n.cross(d)*(1 if s=='l' else -1)
    return origin,d,n,w

def fingers(tr,rest,tails,s,kind,amount,radius,adjust=None,item=None):
    origin,d,n,w=axes(rest,s)
    palm=tr['hand_'+s]
    for j,digit in enumerate((*DIGITS,'thumb')):
        parent=palm
        strength=amount*(adjust or {}).get(digit,1.)
        for i in range(3):
            tweak=CAL.get(item,{}).get(digit,[0.,0.,0.])[i]
            key=digit+'_0'+str(i+1)+'_'+s
            a=rest[key]
            b=tails[key]
            if j<4:
                def direction(style):
                    deg=POSES[style][i]
                    if style=='power_grip':
                        deg+=(.017-radius)*[900,1700,2200][i]-j*2
                    if style=='relaxed':
                        deg+=j*3
                    if style=='precision_grip' and j>1:
                        deg+=20
                    angle=radians(deg+(tweak if style==kind else 0))
                    spread=(1.35-j)*(.11 if style=='open_palm' else .025)
                    return (d*cos(angle)+n*sin(angle)+w*spread).normalized()
            else:
                def direction(style):
                    if style=='open_palm':return (b-a).normalized()
                    bend=[(.61,.70,.38),(.84,.5,.18),(.95,.29,-.15)] if style=='relaxed' else [
                          (.34,.91,.23),(.72,.68,-.22),(.64,.02,-.77)]
                    x,y,z=bend[i]
                    if style==kind:
                        z+=tweak*.025
                    return (d*x+n*y+w*z).normalized()
            target=direction('open_palm' if STABLE and item=='orb' and amount<1 else 'relaxed').lerp(direction(kind),strength).normalized()
            rot=(b-a).rotation_difference(target).to_matrix().to_4x4()
            tr[key]=M.Translation(parent@a)@palm.to_3x3().to_4x4()@rot@M.Translation(-a)
            parent=tr[key]

def apply(tr,rest,tails,kind,t,display=None,action=None):
    held=display if display in PROPS else {'bar':'bar','use':'thin','pickup':'orb'}.get(kind)
    amount=1.
    if kind=='pickup':amount=smooth((t-.34)/.09)*smooth((.66-t)/.09)
    if STABLE and kind=='pickup':amount=smooth((t*48-16)/5)
    if kind=='use':amount=smooth(t/.21)*smooth((1-t)/.21)
    for i,s in enumerate('lr'):
        sign=1-2*i
        shoulder,elbow,wrist=[k+'_'+s for k in ('upperarm','lowerarm','hand')]
        start=tr[shoulder]@rest[shoulder]
        mid=tr[elbow]@rest[elbow]
        end=tr[wrist]@rest[wrist]
        # Lateral corridor based on the outer garment, with added room for pelvis sway.
        wave=sin(2*pi*t) if kind in ('walk','run') else 0.
        moving=kind in ('walk','run')
        clearance=.32+.025*sign*wave if moving else .31
        bend=sin(pi*min(1.,t*3,(1-t)*3)/2)**2 if kind=='pickup' else 0.
        if STABLE and kind=='pickup':
            bend=sin(pi*(.5*min(1,t*3)+.5*max(0,(48*t-21)/27)))**2
        clearance+=.073*bend
        upper=(mid-start).normalized()
        lower=(end-mid).normalized()
        def lateral(v,side):
            v.x=0.
            v.normalize()
            return v*(1-side*side)**.5+V((side*sign,0,0))
        length=(mid-start).length
        width=.268+.03*sign*wave if moving else .265
        width+=.081*bend
        upper=lateral(upper,(width-start.x*sign)/length)
        lower=lateral(lower,(clearance-width)/(end-mid).length)
        if kind!='bar':
            for a,b,axis in [(shoulder,elbow,upper),(elbow,wrist,lower)]:
                delta=rest[b]-rest[a]
                rot=delta.rotation_difference(axis).to_matrix().to_4x4()
                tr[a]=M.Translation(start)@rot@M.Translation(-rest[a])
                start+=axis*delta.length
            end=start
        else:
            lower=(end-mid).normalized() if STABLE else V((0,-1,0))
        o,d,n,w=axes(rest,s)
        inward=V((-sign,0,0)) if kind!='bar' else V((0,0,-1))
        forward=lower.copy()
        if kind=='pickup' and i:
            forward=forward.lerp(V((0,-1,0)),bend*(.79 if STABLE else 1)).normalized()
            inward=inward.lerp(V((0,0,-1)),bend).normalized()
        under=action=='under' or (action=='mixed' and not i)
        if STABLE and kind=='bar':
            forward.x=0.
            forward.normalize()
            inward=V((0,forward.z,-forward.y))*(1 if under else -1)
        normal=(inward-forward*forward.dot(inward)).normalized()
        target=M((forward,normal,forward.cross(normal))).transposed()
        source=M((d,n,d.cross(n))).transposed()
        rot=(target@source.inverted()).to_4x4()
        if kind=='bar':
            axis=(rot@mount(rest,s,'bar')).col[1].xyz
            rot=axis.rotation_difference(V((sign if under else -sign,0,0))).to_matrix().to_4x4()@rot
        if STABLE and (kind=='bar' or (kind=='pickup' and i)):
            # Split the roll around the forearm, leaving wrist position invariant.
            arm=tr[elbow].to_3x3()
            from math import atan2
            q=(rot.to_3x3()@arm.inverted()).to_quaternion()
            if q.w<0:q.negate()
            twist=2*atan2(V((q.x,q.y,q.z)).dot(lower),q.w)
            delta=M.Rotation(max(-1.48,min(1.48,twist*.72*(bend if kind=="pickup" else 1.))),4,lower)
            tr[elbow]=M.Translation(end)@delta@M.Translation(-end)@tr[elbow]
        tr[wrist]=M.Translation(end)@rot@M.Translation(-rest[wrist])
        active=held if i or kind=='bar' or display else None
        style,radius=PROPS.get(active,(display if display in POSES else 'relaxed',.017))
        if STABLE and kind=='pickup' and i:
            # Open before touching the ball, then blend into its calibrated pose.
            if t<=1/3:
                style,amount='open_palm',smooth(t*4)
                active=None
        fingers(tr,rest,tails,s,style,amount,radius,item=active or (style if STABLE else None))

def mount(rest,s,item):
    o,d,n,w=axes(rest,s)
    radius=PROPS[item][1]
    along,inward,skew,tilt=CAL.get(item,{}).get('center',[-.017,.026+radius,0.,0.])
    center=o+d*along+n*inward-w*.005
    axis=(w+skew*d+tilt*n).normalized()
    z=d.cross(axis).normalized()
    m=M((axis.cross(z),axis,z)).transposed().to_4x4()
    m.translation=center
    return m

def alternative(rest):
    span=sum((rest['index_01_'+s]-rest['pinky_01_'+s]).length for s in 'lr')/2
    # All three profiles share a skeleton. Normalise the diameter to metacarpal span.
    for name,r in [('check32',.016),('medium',.0185),('check42',.021)]:
        PROPS[name]=('power_grip',r)
        t=(r-.014)/.009
        CAL[name]={k:[a+(b-a)*t for a,b in zip(v,CAL['thick'][k])] for k,v in CAL['thin'].items()}
        CAL[name]['center'][1]+=.011*span*4*t*(1-t)
    CAL['fist']={'thumb':[21,24,3]}
