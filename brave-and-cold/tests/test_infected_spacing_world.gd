extends "res://tests/test_town_life.gd"
func run()->void:
 create_timer(240).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 root.disable_3d=true
 var w:Node3D=await build()
 var q:Vector2=w.outpost.world_xz(230,70);var center:Vector3=w._ground(q.x,q.y)
 w.player.position=center+Vector3(75,1.69,0)
 var group:Array[Zombie]=[]
 for i in 10:
  var z:Zombie=w._add_zombie(center+Vector3((i%3)*.06,0,(i/3)*.06),820000+i)
  z.set_process(false);z.state=Zombie.State.IDLE;z._target=z.position;z.speed_now=0;z._lod=2;z._once_t=0;z._stagger=0;z.feeding=false
  group.append(z)
 if OS.get_cmdline_user_args().has("capture"):await capture(w,center,"before")
 var target0:Vector3=group[0]._target;var start_us:=Time.get_ticks_usec()
 for step in 1800:
  ZombieCrowd.reset();ZombieCrowd.prepare(self)
  for z in group:z._move(0,1.0/30)
 var elapsed:=Time.get_ticks_usec()-start_us;var min_distance:=INF;var furthest:=0.0
 for a in group:
  furthest=maxf(furthest,Vector2(a.position.x-center.x,a.position.z-center.z).length())
  for b in group:
   if a==b:continue
   min_distance=minf(min_distance,Vector2(a.position.x-b.position.x,a.position.z-b.position.z).length())
 check(min_distance>.8,"ten stationary v3 infected untangle with turning and footsteps (minimum %.2fm)"%min_distance)
 check(furthest<8,"gentle spacing stays local (%.2fm)"%furthest)
 check(group[0]._target==target0,"crowd correction preserves investigation/wander destination")
 print("CROWD_MOVEMENT 1800 snapshots / 18000 actor steps %d us"%elapsed)
 if OS.get_cmdline_user_args().has("capture"):await capture(w,center,"after")
 var chaser:Zombie=group[0];var partner:Zombie=group[1]
 chaser.position=center;partner.position=center+Vector3(.9,0,0)
 for z in group:
  if z!=chaser and z!=partner:z.hide()
 chaser.state=Zombie.State.CHASE;chaser._target=center+Vector3(0,0,-15);chaser.speed_now=0
 var before:=chaser.position
 for step in 150:
  ZombieCrowd.reset();ZombieCrowd.prepare(self);chaser._move(1.3,1.0/30)
 print("CHASE_PROGRESS ",chaser.position.distance_to(before)," snow_mult ",chaser._mcache)
 check(chaser.position.distance_to(before)>.5,"pursuit continues toward player through the idle spacing radius")
 chaser.speed_now=0;chaser._target=chaser.position;var at:=chaser.position
 ZombieCrowd.reset();chaser._move(0,1.0/30)
 check(chaser.position.distance_to(at)<.01,"stopped melee attacker does not shuffle away from its target")
 # Materialization must conserve gear identity when an occupied source is moved.
 w.pop.active.clear();w.pop.cells.clear();w.pop.events.clear()
 w.player.position=center+Vector3.UP*1.69
 w.pop._materialize(center)
 var first:Zombie=w.pop.active[-1];first.set_process(false)
 var profile:=MilitaryLoot.profile(center,"soldier");profile.pack=true;profile.home=[center.x,center.y,center.z]
 w.pop.profiles[w.pop._profile_key(center)]=profile
 w.pop._materialize(center)
 var second:Zombie=w.pop.active[-1];second.set_process(false)
 check(Vector2(first.position.x-second.position.x,first.position.z-second.position.z).length()>=.8,"successive real spawns do not share a position")
 var saved_profile:Dictionary=second.get_meta("military_profile",{})
 check(saved_profile.pack and saved_profile.outfit=="soldier" and second.outfit=="soldier","spawn nudge preserves military loot and appearance identity")
 var expected_home:Variant=profile.get("home",null)
 check(saved_profile.get("home",null)==expected_home,"spawn nudge preserves the renewal home")
 var hospital:HillsideMedical=w.medical_center
 var a:Zombie=group[2];var b:Zombie=group[3];a.show();b.show()
 a.position=hospital.to_global(Vector3(0,3.2,0));b.position=a.position+Vector3(.2,3.2,0)
 a._near_cabins=[hospital];a._climb=hospital;a.state=Zombie.State.IDLE;b.state=Zombie.State.IDLE
 ZombieCrowd.reset()
 check(a._crowd_steering(a.position)==Vector3.ZERO,"actual hospital floors do not generate cross-level separation")
 print("INFECTED_SPACING_WORLD_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
func capture(w:Node3D,center:Vector3,id:String)->void:
 root.size=Vector2i(1600,900);root.disable_3d=false
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.set_state(0,true);w.hud.hide();w.viewmodel.hide()
 Settings.graphics="quality";Settings.render_res="native";Settings.apply_graphics(root)
 var cam:=Camera3D.new();root.add_child(cam);cam.fov=55;cam.far=3000
 cam.position=center+Vector3(10,6,11);cam.look_at(center+Vector3.UP*.8);cam.make_current();w.terrain.set_camera(cam)
 for i in 35:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/crowd-"+id+".png")
 cam.queue_free();root.disable_3d=true
