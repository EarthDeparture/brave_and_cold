extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
 root.size=Vector2i(1000,600)
 var scene:=Node3D.new();root.add_child(scene)
 for i in 2:
  var id:String=["military_parka","military_trousers"][i]
  var mesh:=GroundItemArt.mesh_for(id)
  var instance:=MeshInstance3D.new();instance.mesh=mesh;instance.position.x=(i-.5)*.9;scene.add_child(instance)
  var mat:ShaderMaterial=mesh.surface_get_material(0).duplicate()
  var shader:=Shader.new();shader.code=mat.shader.code.replace("render_mode diffuse_burley;","render_mode unshaded;");mat.shader=shader;instance.material_override=mat
 var cam:=Camera3D.new();scene.add_child(cam);cam.position=Vector3(0,1.6,1.2);cam.look_at(Vector3(0,.03,0));cam.current=true
 for frame in 20:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/camo-textile-review.png")
 print("CAMO_TEXTILE_REVIEW complete");quit()
