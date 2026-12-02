extends "res://tests/test_town_life.gd"
func traverse(w:Node3D,start:Vector3,finish:Vector3)->bool:
 var h:HillsideMedical=w.medical_center;var p:Player=w.player
 p.position=h.to_global(start)+Vector3.UP*p.eye_h;p.reset_jump();p._vel=Vector2.ZERO;p._camera_ground=NAN
 p.sim_on=true;p.sim_sprint=false;p.admin_cursor=false;p.god=true
 var target:=h.to_global(finish)
 for frame in 12000:
  var foot:=p.position-Vector3.UP*p.eye_h
  if foot.distance_to(target)<.55:p.sim_on=false;return true
  var next:=h.route_climb(foot,target)
  if next==Vector3.INF:break
  var dir:=next-foot;dir.y=0;p.sim_dir=dir.normalized()
  p._move(1.0/60)
 print("PLAYER_TRAVERSE stopped at ",h.to_local(p.position-Vector3.UP*p.eye_h)," goal ",finish)
 p.sim_on=false;return false
func run()->void:
 create_timer(200).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 var w:Node3D=await build()
 check(traverse(w,Vector3(-11.8,0,3.6),Vector3(-11.8,6.4,3.6)),"actual player walks both internal stair levels without jumping")
 check(traverse(w,Vector3(-11.8,6.4,3.6),Vector3(-11.8,0,3.6)),"actual player descends both internal stair levels without getting stuck")
 check(traverse(w,Vector3(17.2,0,10.5),Vector3(17.2,6.4,7.3)),"actual player walks from level apron up both exterior stair levels")
 check(traverse(w,Vector3(17.2,6.4,7.3),Vector3(17.2,0,10.5)),"actual player descends exterior stairs onto the level apron")
 w.queue_free();await process_frame;SaveGame.pending={}
 print("MEDICAL_PLAYER_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
