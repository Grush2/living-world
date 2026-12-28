extends SceneTree
var path:=ProjectSettings.globalize_path("res://../")
var file:FileAccess
var cam:Camera3D
var slots:Array[Node3D]=[]
var seq:Array=[]
var shader:=Shader.new()
func _initialize()->void:
 call_deferred("run")
func mesh(color:Color)->ArrayMesh:
 var n:=file.get_32()
 var ni:=file.get_32()
 var a:Array=[]
 a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=file.get_buffer(n*12).to_vector3_array()
 a[Mesh.ARRAY_NORMAL]=file.get_buffer(n*12).to_vector3_array()
 a[Mesh.ARRAY_INDEX]=file.get_buffer(ni*4).to_int32_array()
 var model:=ArrayMesh.new()
 model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 var mat:=ShaderMaterial.new()
 mat.shader=shader
 mat.set_shader_parameter("tint",color)
 model.surface_set_material(0,mat)
 return model
func attach(parent:Node3D,model:ArrayMesh)->MeshInstance3D:
 var node:=MeshInstance3D.new()
 node.mesh=model
 parent.add_child(node)
 return node
func shot(name:String,idx:int,angle:float,tilt:float)->void:
 var basis:=Basis(Vector3.RIGHT,tilt)*Basis(Vector3.UP,angle)
 for i in 6:
  var slot:=slots[i]
  var hand:MeshInstance3D=slot.get_child(0)
  hand.mesh=seq[i][idx]
  slot.get_child(1).visible=idx>41 and idx<=82
  if idx>41 and idx<=82 and i>=2:
   var u:=clampf(float(idx-42)/(17.6 if i>=3 else 22.8),0.,1.)
   slot.get_child(1).position.z=60.*(1.-u*u*(3.-2.*u))
  slot.transform=Transform3D(basis,Vector3((i-2.5)*244,0,0)-basis*Vector3(-17,0,28))
 await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(path+"intermediate/"+name+".png")
func run()->void:
 root.size=Vector2i(3000,500)
 RenderingServer.set_default_clear_color(Color("#142234"))
 shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec4 tint:source_color;
void fragment(){
 vec3 n=normalize(NORMAL);
 if(n.z<0.) n=-n;
 ALBEDO=tint.rgb*(.42+.58*max(0.,dot(n,normalize(vec3(-.4,.65,.7)))))+vec3(.07)*pow(max(0.,n.z),8.);
}
"""
 cam=Camera3D.new()
 root.add_child(cam)
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 cam.size=244
 cam.position.z=3000
 cam.far=6000
 file=FileAccess.open(path+"technical/scene.bin",FileAccess.READ)
 var rod:=mesh(Color("#46abcd"))
 var body:=Node3D.new()
 root.add_child(body)
 for i in 6:
  var node:=Node3D.new()
  body.add_child(node)
  for k in file.get_32():
   var shade:Color=[Color("#efb894"),Color("#866244"),Color("#543225"),Color("#743725"),Color("#603928"),Color("#674731"),Color("#729b93"),Color("#a57f63")][k%8]
   attach(node,mesh(shade))
  var box: AABB=node.get_child(0).mesh.get_aabb()
  node.position=Vector3((i-2.5)*1900,0,0)-box.get_center()
  var frames:Array=[]
  for k in 165:frames.append(mesh(Color("#efb894")))
  seq.append(frames)
  var slot:=Node3D.new()
  slots.append(slot)
  root.add_child(slot)
  attach(slot,frames[0])
  attach(slot,rod)
  slot.hide()
 cam.size=1900
 await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(path+"intermediate/body.png")
 body.free()
 if OS.get_cmdline_user_args().has("body"):
  quit()
  return
 cam.size=244
 for s in slots:s.show()
 for i in 165:await shot("pose"+str(i),i,-.57,.53)
 for i in [0,15,30,45]:
  for k:int in [1,41,82]:await shot("turn%d_%d"%[k,i],k,i*TAU/60.,.08)
 for i in [1,41,82,21,31]:await shot("side"+str(i),i,0.,PI/2.)
 for i in [1,41,82]:await shot("low"+str(i),i,.9,-.85)
 quit()
