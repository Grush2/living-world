extends SceneTree
# Isolated comparison. Godot Skin at left, BAT at right.
const CODE := """
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D bat : filter_nearest, repeat_disable;
uniform int frame;
uniform bool baked;
uniform sampler2D corr : filter_nearest, repeat_disable;
uniform sampler2D drivers : filter_nearest, repeat_disable;
uniform int offset;
void vertex(){
 if(baked){
 int id=VERTEX_ID-offset;
 int phase=(frame+int(INSTANCE_CUSTOM.x*80.0))%81;
 if(id>=0){
  for(int j=0;j<2;j++){
   vec4 c=texelFetch(drivers,ivec2(j,phase),0);
   for(int a=0;a<4;a++){VERTEX+=texelFetch(corr,ivec2(id,4*j+a),0).xyz*c[a];}
  }
 }
 vec4 p=vec4(VERTEX,1.0);vec3 v=vec3(0.);
 for(int i=0;i<4;i++){
 int k=3*int(CUSTOM0[i]);int f=(frame+int(INSTANCE_CUSTOM.x*80.0))%81;
 v+=CUSTOM1[i]*vec3(dot(texelFetch(bat,ivec2(k,f),0),p),dot(texelFetch(bat,ivec2(k+1,f),0),p),dot(texelFetch(bat,ivec2(k+2,f),0),p));
 }
 VERTEX=v;
 }
}
void fragment(){
 vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
 ALBEDO=vec3(.99,.74,.56)*(.35+.65*abs(dot(n,normalize(vec3(.3,.5,1.)))));
}
"""
var path:=ProjectSettings.globalize_path("res://../")
var report:Array=[]
var prefix:="full" if OS.get_cmdline_user_args().has("full") else ""
func _initialize()->void:
 call_deferred("run")
func run()->void:
 root.size=Vector2i(1280,640)
 var cam:=Camera3D.new()
 root.add_child(cam)
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 cam.size=235
 cam.position.z=500
 cam.far=2000
 RenderingServer.set_default_clear_color(Color("#142234"))
 RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
 for tag:String in (["C","E3"] if prefix=="full" else ["C","E","D","G"]):
  await test(tag)
 var file:=FileAccess.open(path+"technical/"+prefix+"gpu.json",FileAccess.WRITE)
 file.store_string(JSON.stringify(report))
 file.close()
 quit()
func test(tag:String)->void:
 var loading:=Time.get_ticks_usec()
 var f:=FileAccess.open(path+"technical/"+prefix+tag+".bin",FileAccess.READ)
 var n:=f.get_32()
 var ni:=f.get_32()
 var a:Array=[]
 a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=f.get_buffer(12*n).to_vector3_array()
 a[Mesh.ARRAY_INDEX]=f.get_buffer(ni*4).to_int32_array()
 var ids:=f.get_buffer(16*n).to_int32_array()
 var weights:=f.get_buffer(16*n).to_float32_array()
 var rows:=f.get_buffer(48*81*16)
 var im:=Image.create_from_data(48,81,false,Image.FORMAT_RGBAF,rows)
 var tex:=ImageTexture.create_from_image(im)
 var shader:=Shader.new()
 shader.code=CODE
 var mat:=ShaderMaterial.new()
 mat.shader=shader
 mat.set_shader_parameter("baked",true)
 mat.set_shader_parameter("bat",tex)
 var corrected:=tag in ["E","G","E3"]
 var shape:=PackedByteArray()
 var coeff:=PackedFloat32Array()
 var rest:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
 mat.set_shader_parameter("offset",n-1811 if corrected else n)
 if corrected:
  shape=f.get_buffer(1811*8*8)
  var drv:=f.get_buffer(81*8*4)
  coeff=drv.to_float32_array()
  mat.set_shader_parameter("corr",ImageTexture.create_from_image(Image.create_from_data(1811,8,false,Image.FORMAT_RGBAH,shape)))
  mat.set_shader_parameter("drivers",ImageTexture.create_from_image(Image.create_from_data(2,81,false,Image.FORMAT_RGBAF,drv)))
 var sk:=Skeleton3D.new()
 root.add_child(sk)
 var bind:=Skin.new()
 for i in 16:
  sk.add_bone("joint"+str(i))
  bind.add_bind(i,Transform3D.IDENTITY)
 var src:=MeshInstance3D.new()
 sk.add_child(src)
 var ref:=ArrayMesh.new()
 a[Mesh.ARRAY_BONES]=ids
 a[Mesh.ARRAY_WEIGHTS]=weights
 ref.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 src.mesh=ref
 src.skin=bind
 src.skeleton=NodePath("..")
 var plain:=ShaderMaterial.new()
 plain.shader=shader
 plain.set_shader_parameter("bat",tex)
 src.material_override=plain
 a[Mesh.ARRAY_BONES]=null
 a[Mesh.ARRAY_WEIGHTS]=null
 a[Mesh.ARRAY_CUSTOM0]=PackedFloat32Array(Array(ids))
 a[Mesh.ARRAY_CUSTOM1]=weights
 var mesh:=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
 mesh.surface_set_material(0,mat)
 var batch:=MultiMeshInstance3D.new()
 root.add_child(batch)
 var mm:=MultiMesh.new()
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.use_custom_data=true
 mm.mesh=mesh
 batch.multimesh=mm
 mm.instance_count=1
 var basis:=Basis(Vector3.RIGHT,-.55)*Basis(Vector3.UP,.38)
 sk.transform=Transform3D(basis,Vector3(-92,0,0))
 mm.set_instance_transform(0,Transform3D(basis,Vector3(143,0,0)))
 mm.set_instance_custom_data(0,Color(0,0,0))
 if prefix=="full":
  basis=Basis.IDENTITY
  sk.transform=Transform3D(basis,Vector3(-117.5,0,0))
  mm.set_instance_transform(0,Transform3D(basis,Vector3(117.5,0,0)))
 var loaded:=(Time.get_ticks_usec()-loading)*.001
 var data:=rows.to_float32_array()
 for k in range(0,81 if prefix=="" else 1,2):
  if corrected and prefix=="":
   var points:=rest.duplicate()
   for i in 1811:
    var d:=Vector3.ZERO
    for j in 8:
     var h:=(j*1811+i)*8
     d+=Vector3(shape.decode_half(h),shape.decode_half(h+2),shape.decode_half(h+4))*coeff[8*k+j]
    points[i]+=d
   var arrays:=ref.surface_get_arrays(0)
   arrays[Mesh.ARRAY_VERTEX]=points
   ref.clear_surfaces()
   ref.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
  for b in 16:
   var idx:int=(k*16+b)*12
   var tr:=Transform3D()
   for h in 3:
    for x in 3:tr.basis[x][h]=data[idx+4*h+x]
    tr.origin[h]=data[idx+4*h+3]
   sk.set_bone_pose(b,tr)
  mat.set_shader_parameter("frame",k)
  await process_frame
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(path+"intermediate/"+prefix+tag+str(k)+".png")
 sk.free()
 if prefix=="":
  mm.instance_count=2
  for i in 2:
   mm.set_instance_transform(i,Transform3D(basis,Vector3(-92+235*i,0,0)))
   mm.set_instance_custom_data(i,Color(i*.5,0,0))
  mat.set_shader_parameter("frame",0)
  await process_frame
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(path+"intermediate/phase"+tag+".png")
  batch.free()
  return
 for count:int in [1,100,500,1000,2000,1,100,500,1000,2000,1,100,500,1000,2000]:
  mm.instance_count=count
  var side:=ceili(sqrt(count/2.0))
  var size:=235.0/side
  for i in count:
   mm.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE/side),Vector3(-235+(i%(side*2)+.55)*size,-117.5+(floori(i/(2.*side))+.5)*size,0)))
   mm.set_instance_custom_data(i,Color(float(i%81)/80,0,0))
  var times:Array[float]=[]
  var gpu_ms:=0.0
  var render_cpu:=0.0
  var cpu:Array[float]=[]
  var last:=Time.get_ticks_usec()
  for i in 150:
   var start:=Time.get_ticks_usec()
   mat.set_shader_parameter("frame",i%81)
   var end:=Time.get_ticks_usec()
   await process_frame
   var now:=Time.get_ticks_usec()
   if i>=30:
    gpu_ms+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
    render_cpu+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
    times.append((now-last)*.001)
    cpu.append((end-start)*.001)
   last=now
  times.sort()
  var row:Dictionary={"load_ms":loaded,"gpu_ms":gpu_ms/120.,"render_cpu_ms":render_cpu/120.,"p50_ms":times[59],"p99_ms":times[118],"tag":tag,"count":count,"fps":120000./times.reduce(func(x:float,y:float)->float:return x+y),"p95_ms":times[113],"uniform_us":cpu.reduce(func(x:float,y:float)->float:return x+y)*1000./120,"static_bytes":OS.get_static_memory_usage(),"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"gpu":RenderingServer.get_video_adapter_name(),"viewport":str(root.size),"time":Time.get_unix_time_from_system()}
  report.append(row)
  print(row)
 batch.free()
