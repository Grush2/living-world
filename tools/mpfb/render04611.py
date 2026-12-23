"""Render the existing B surface and its diagnostic deformations in Blender Workbench."""
import sys,json,math,bpy,numpy as np
from pathlib import Path
from mathutils import Vector,Matrix
from mathutils.kdtree import KDTree
root,out,mode=sys.argv[-3:]
t=Path(out)/'technical';dst=t.parent/'intermediate'
z=np.load(t/'model.npz')
states=[np.load(t/f'v{i}.npz')['positions'] for i in range(4)]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='BLENDER_WORKBENCH'
sc.render.resolution_percentage=100
sc.render.resolution_x=sc.render.resolution_y=720
sc.render.film_transparent=True
sc.render.image_settings.file_format='PNG'
sc.render.image_settings.color_mode='RGBA'
sc.render.image_settings.compression=15
sc.view_settings.view_transform='Standard'
sh=sc.display.shading
sh.light='STUDIO'
sh.studio_light='paint.sl'
sh.color_type='SINGLE'
sh.single_color=(.76,.46,.294)
sh.show_specular_highlight=False
sh.show_cavity=True
sh.cavity_type='BOTH'
sh.curvature_ridge_factor=.6
sh.curvature_valley_factor=.85
sh.cavity_ridge_factor=1.1
sh.cavity_valley_factor=1.5
sc.display.render_aa='8'
cam=bpy.data.objects.new('Review',bpy.data.cameras.new('Diagnostic'))
sc.collection.objects.link(cam);sc.camera=cam
cam.data.type='ORTHO';cam.data.clip_end=2000
def aim(d,size=237,focus=(-18,5,32),up=(1,0,0)):
 d=Vector(d).normalized();right=Vector(up).cross(d).normalized();v=d.cross(right)
 cam.matrix_world=Matrix((right,v,d)).transposed().to_4x4()
 cam.location=Vector(focus)+d*540
 cam.data.ortho_scale=size
 bpy.context.view_layer.update()
 return [list(right),list(v),list(d),list(focus),size]
def render(name):
 sc.render.filepath=str(dst/(name+'.png'))
 bpy.ops.render.render(write_still=True)
def character():
 bpy.ops.import_scene.gltf(filepath=root+'/godot/Bfitted.glb')
 mesh=bpy.data.objects['Fixed']
 sh.color_type='VERTEX'
 for ob in sc.objects:
  if ob.type=='MESH' and ob.data.color_attributes:
   ob.data.color_attributes.active_color_index=0
 coords=z['rest']
 tree=KDTree(len(coords))
 for j,p in enumerate(coords):tree.insert((p[0],-p[2],p[1]),j)
 tree.balance()
 mapping=[tree.find(mesh.matrix_world@v.co) for v in mesh.data.vertices]
 assert max(m[2] for m in mapping)<1e-5
 inv=np.linalg.inv(z['M'])
 for i in [0,40]:
  changed=coords.copy()
  changed[z['keep']]=(states[3][i]*.001)@inv[:3,:3].T+inv[:3,3]
  correction=mesh.shape_key_add(name="Study"+str(i),from_mix=False)
  for v,(_,j,_) in zip(mesh.data.vertices,mapping):
   p=changed[j]
   correction.data[v.index].co=mesh.matrix_world.inverted()@Vector((p[0],-p[2],p[1]))
  correction.value=1.
  mesh.data.update()
  aim((-.53,-1,.09),2.02,(0,-.08,.88),(0,0,1))
  render('body%d'%i)
  pos=inv@np.array([-.018,.005,.032,1])
  aim((-.53,-1,.09),.302,(pos[0],-pos[2],pos[1]),(0,0,1))
  render('detail%d'%i)
  correction.value=0.
def hands():
 me=bpy.data.meshes.new('B right')
 P=z['coords'].copy()
 # Undo left-handed analysis axes. Weld identical UV splits for smooth normals.
 sign=np.array([1,-1,1])
 _,first,reverse=np.unique(P.round(4),axis=0,return_index=True,return_inverse=True)
 me.from_pydata((P[first]*sign).tolist(),[],reverse.reshape(-1)[z['faces']].tolist());me.update()
 for f in me.polygons:f.use_smooth=True
 ob=bpy.data.objects.new('B right',me);sc.collection.objects.link(ob)
 def setpose(k,i):
  P[z['hand']]=states[k][i]
  me.vertices.foreach_set('co',(P[first]*sign).astype('f').ravel())
  me.update()
 views=[(0,0,1),(0,0,-1),(0,-1,0),(.52,.72,1),(0,1,.32),(.47,-.86,.54)]
 matrices=[]
 for v,axis in enumerate(views):
  matrices.append(aim(axis))
  for k in [0,3,1,2]:
   if mode=='probe' and (v>3 or k in (1,2)):continue
   for i in (range(41) if mode=='all' and k in [0,3] and v in [0,2,3] else [0,20,40] if mode!='probe' else [40]):
    setpose(k,i);render(f'h{k}_{v}_{i}')
 (t/'cameras.json').write_text(json.dumps(matrices))
 if mode!='all':return
 for i in range(120):
  theta=math.tau*i/120
  aim((.3*math.sin(2*theta),math.sin(theta),math.cos(theta)))
  for j in [0,40]:
   setpose(3,j);render(f'rot{j}_{i}')
def skeletal_check():
 bpy.ops.import_scene.gltf(filepath=root+'/godot/Bfitted.glb')
 mesh=bpy.data.objects['Fixed'];rig=mesh.find_armature()
 C=Matrix.Rotation(math.pi/2,4,'X')
 tree=KDTree(len(z['rest']))
 for j,p in enumerate(z['rest']):tree.insert((p[0],-p[2],p[1]),j)
 tree.balance()
 mapping=[tree.find(mesh.matrix_world@v.co) for v in mesh.data.vertices]
 hand=set(np.where(z['keep'])[0].tolist())
 idx=[i for i,(_,j,_) in enumerate(mapping) if j in hand]
 M=Matrix(z['M'].tolist())
 names=['hand_r']+[f'{digit}_0{j}_r' for digit in ['index','middle','pinky','ring','thumb'] for j in [1,2,3]]
 records=[]
 for k in [0,2,3]:
  array=np.load(t/f'v{k}.npz')
  for i in [0,20,40]:
   offsets={}
   for n,f in zip(names,array['matrices'][i]):
    tr=Matrix(f.tolist());tr.translation*=.001
    offsets[n]=C@M.inverted()@tr@M@C.inverted()
   for n in names:
    b=rig.pose.bones[n];rt=b.bone.matrix_local
    b.matrix_basis=rt.inverted()@offsets.get(b.parent.name,Matrix.Identity(4)).inverted()@offsets[n]@rt
   bpy.context.view_layer.update()
   posed=mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
   points=np.array([list(M@C.inverted()@posed.matrix_world@posed.data.vertices[v].co) for v in idx])*1000
   # Compare point sets independently of seam vertex ordering.
   kd=KDTree(len(points))
   for j,pt in enumerate(points):kd.insert(pt,j)
   kd.balance()
   errs=[kd.find(pt)[2] for pt in array['positions'][i]]
   records.append(dict(version=k,sample=i,max_nearest_mm=max(errs),mean_nearest_mm=sum(errs)/len(errs)))
 print(records)
 (t/'skeletal.json').write_text(json.dumps(records))
if mode=='skeleton':skeletal_check()
elif mode=='body':character()
else:hands()
