"""Frozen independent poses in build.pose's rest-space axes. No solver imports."""
from math import pi, sin, cos

def frames():
    trials = {
        'reach': {'upperarm_l': ('X', -78), 'clavicle_l': ('Z', -13)},
        'back': {'upperarm_r': ('X', 37)},
        'flex': {'lowerarm_l': ('X', -94), 'hand_l': ('Z', 14)},
        'combo': {'upperarm_r': ('X', -49), 'lowerarm_r': ('X', -57)},
        'lift': {'upperarm_l': ('Y', -63), 'clavicle_l': ('Y', -17),
                 'spine_02': ('Z', 27), 'lowerarm_l': ('X', -43)},
        'lean': {'spine_01': ('X', 14), 'spine_02': ('X', 17), 'spine_03': ('X', 7)},
        'turn': {'spine_01': ('Z', -19), 'spine_02': ('Z', -22)},
        'knee_up': {'thigh_r': ('X', -61), 'calf_r': ('X', 77), 'foot_r': ('X', -12)},
        'balance': {'pelvis': ('Y', 7), 'thigh_l': ('Y', -7), 'thigh_r': ('X', -17),
                    'calf_r': ('X', 42), 'spine_01': ('Y', -13)},
        'diagonal': {'thigh_l': ('X', -43), 'calf_l': ('X', 49), 'spine_02': ('Z', -28),
                     'upperarm_r': ('X', -40), 'lowerarm_r': ('X', -31)}
    }
    yield 'reference', {}
    for name, pose in trials.items():
        for i in range(1, 6):
            yield name+str(i), {k:(axis, angle*i/5) for k,(axis,angle) in pose.items()}
    for i in range(16):
        t = i*pi/8
        pose = {'spine_02': ('Z', 9*cos(t))}
        for side, sign in [('l',1),('r',-1)]:
            pose.update({k+'_'+side:('X', a) for k,a in {
                'upperarm': 27*sign*cos(t), 'lowerarm': -19+9*sign*sin(t),
                'thigh': -26*sign*cos(t)-5, 'calf': 6+39*max(0,-sign*sin(t)),
                'foot': -10*sign*sin(t)}.items()})
        yield 'walk%02d'%i, pose
    for i in range(1,13):
        f = (1-cos(pi*i/6))/2
        pose = {'pelvis': ('X', 12*f), 'spine_01': ('X', 9*f)}
        for side in 'lr':
            pose.update({k+'_'+side:('X',a*f) for k,a in
                         [('thigh',-65),('calf',84),('foot',-31),('upperarm',-76)]})
        yield 'rise%02d'%i, pose

def group(name):
    if name.startswith(('diagonal','walk','rise')):
        return 'control'
    return 'reference' if name=='reference' else 'primary'
