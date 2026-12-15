"""Additional holdout frames for the frozen armhole proposal."""
from math import sin,pi

def holdout():
    for i in range(1,9):
        t=i/8
        yield 'cross%02d'%i,{'spine_02':('Z',-21*t),'clavicle_r':('Z',11*t),
            'upperarm_r':('X',-73*t),'lowerarm_r':('X',-37*t),'upperarm_l':('X',31*t)}
        yield 'carry%02d'%i,{'spine_01':('X',19*t),'spine_03':('Z',18*t),
            'upperarm_r':('X',-57*t),'upperarm_l':('X',-69*t),'lowerarm_l':('X',-24*t),
            'thigh_r':('X',-29*t),'calf_r':('X',41*t)}
        yield 'side%02d'%i,{'clavicle_r':('Y',14*t),'upperarm_r':('Y',56*t),
            'lowerarm_r':('X',-38*t),'spine_01':('Y',-9*t),'upperarm_l':('X',-32*t)}
    for i in range(12):
        t=sin(i*pi/6)
        yield 'swing%02d'%i,{'spine_02':('Z',-12*t),'upperarm_r':('X',-21-46*t),
            'upperarm_l':('X',-21+46*t),'lowerarm_l':('X',-22-12*t),
            'lowerarm_r':('X',-22+12*t)}

def extra():
    for i in range(16):
        t=sin(i*pi/16)
        yield 'squat_twist%02d'%i,{'spine_01':('X',11*t),'spine_02':('Z',-14*t),
            'thigh_l':('X',-42*t),'thigh_r':('X',-42*t),'calf_l':('X',61*t),'calf_r':('X',61*t),
            'foot_l':('X',-19*t),'foot_r':('X',-19*t),'upperarm_l':('X',-56*t),
            'upperarm_r':('X',-46*t),'lowerarm_r':('X',-27*t),'lowerarm_l':('X',-19*t),
            'axial':22*sin(i*pi/8)}

def apply_pose(rig,pose,settings):
    from mathutils import Matrix
    settings=dict(settings)
    twist=settings.pop('axial',0)
    pose(settings)
    if twist:
        import bpy
        for side,sign in [('l',1),('r',-1)]:
            p=rig.pose.bones['upperarm_'+side]
            p.matrix_basis=p.matrix_basis@Matrix.Rotation(sign*twist*pi/180,4,'Y')
        bpy.context.view_layer.update()
