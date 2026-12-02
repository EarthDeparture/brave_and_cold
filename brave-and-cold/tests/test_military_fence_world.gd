extends "res://tests/test_town_life.gd"
func run()->void:
 create_timer(200).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 root.disable_3d=true
 var w:Node3D=await build();var outpost:Outpost=w.outpost
 var bays:Array=outpost.get_meta("fence_bays",[]);var posts:PackedVector3Array=outpost.get_meta("fence_posts",PackedVector3Array())
 var blocks:Array=outpost.blocks.filter(func(b:Node)->bool:return b is MilitaryFenceBlock)
 check(bays.size()>100 and blocks.size()>20,"entire original perimeter uses new kit (%d bays, %d walking tiles)"%[bays.size(),blocks.size()])
 var misses:=0;var blocked_open:=0;var unsafe_walk:=0;var max_shapes:=0
 for bay:Dictionary in bays:
  var xf:=MilitaryFence.bay_transform(bay.a,bay.b,2.4);var normal:=xf.basis.z
  var middle:=xf*Vector3(1.5,1.3,0)
  if HitZones.building_block(blocks,middle-normal*1.0,normal,2)!=INF:blocked_open+=1
  var rail:=xf*Vector3(1.5,2.305,0)
  if HitZones.building_block(blocks,rail-normal,normal,2)==INF:misses+=1
  var foot:Vector3=(bay.a+bay.b)*.5
  if not w._blocked_at(foot.x,foot.z):unsafe_walk+=1
 for b:MilitaryFenceBlock in blocks:max_shapes=maxi(max_shapes,b.steel.size())
 check(blocked_open==0,"all %d real panels allow shots through clear mesh (%d false blocks)"%[bays.size(),blocked_open])
 check(misses==0,"all sloped top rails retain their visible bullet cover (%d misses)"%misses)
 check(unsafe_walk==0,"all original panel footprints block virtual zombies")
 var post_miss:=0
 for post:Vector3 in posts:
  var eye:=post+Vector3(0,1.3,-.7)
  if HitZones.building_block(blocks,eye,Vector3.BACK,1.4)==INF:post_miss+=1
 check(post_miss==0,"every visible perimeter post blocks shots (%d misses)"%post_miss)
 var gate_ok:=true
 for sd:Vector2 in [Vector2(270,22),Vector2(376,60)]:
  var p:=outpost.world_xz(sd.x,sd.y)
  gate_ok=gate_ok and not blocks.any(func(b:OutpostBlock)->bool:return b.blocks_xz(p.x,p.y))
 check(gate_ok,"authored vehicle and side gate openings remain open")
 check(max_shapes<100,"coarse shot broad phase retains bounded local shapes (%d max)"%max_shapes)
 var point:=outpost.world_xz(150,22);var p:=Vector3(point.x,w._ground_y(point.x,point.y),point.y)
 var target:Zombie=w._add_zombie(p,859001);target.set_process(false)
 var bay:Dictionary=bays[8];var xf:=MilitaryFence.bay_transform(bay.a,bay.b,2.4);var normal:=xf.basis.z
 var across:=xf*Vector3(1.5,0,0)
 target.position=across+normal*2;target.position.y=w._ground_y(target.position.x,target.position.z)
 var eye:=target.position+Vector3.UP*1.44-normal*5
 var hit:=HitZones.trace(self,null,null,eye,normal,8,["hostile"],blocks)
 check(hit.get("node")==target,"actual world infected can be shot through the new fence")
 print("MILITARY_FENCE_WORLD_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
