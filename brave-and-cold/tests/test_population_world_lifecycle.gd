extends "res://tests/test_town_life.gd"
func run()->void:
 create_timer(210).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 var w:Node3D=await build()
 # Isolate this population member without disturbing saved story residents.
 for z:Zombie in w.pop.active.duplicate():
  w.pop.active.erase(z)
  while w.zombies.has(z):w.zombies.erase(z)
  w.pop.park(z)
 w.pop.cells.clear();w.pop.hordes.clear();w.pop.specials.clear();w.pop.renewals.clear()
 var q:Vector2=w.outpost.world_xz(230,70);var point:Vector3=w._ground(q.x,q.y)
 w.pop._materialize(point)
 var body:Zombie=w.pop.active[-1]
 var identity:Dictionary=body.get_meta("military_profile",{});identity.pack=true;body.refresh_military_pack()
 body.hp=0;body._die();body._dead_t=310
 body.set_meta("corpse_loot",{"ammo":4,"military_backpack":1})
 w.player.position=point+Vector3.UP*w.player.eye_h
 w.pop._despawn_step();w.pop._lifecycle_step(.5)
 var id:int=body.get_meta("renewal_id",0)
 check(w.pop.renewals.size()==1 and id>0,"real airbase death schedules exactly one replacement")
 var saved:Dictionary=JSON.parse_string(JSON.stringify(w._save_data()))
 check(saved.population_lifecycle.pending.size()==1 and saved.military_corpses.any(func(c:Dictionary)->bool:return c.renewal_id==id),"save links remaining corpse loot to its delayed replacement")
 w.queue_free();await process_frame;await process_frame;w=await build(saved)
 var restored:Zombie
 for actor:Zombie in w.zombies:
  if actor.is_dead() and int(actor.get_meta("renewal_id",0))==id:restored=actor;break
 check(restored!=null and restored.from_pop and CorpseLoot.contents(restored).get("ammo",0)==4,"real reload retains population ownership and remaining loot")
 w.player.position=point+Vector3(400,w.player.eye_h,0)
 w.pop._lifecycle_step(1)
 check(w.pop.renewals.size()==1,"restored corpse cannot schedule a second replacement")
 restored.set_meta("corpse_away_s",119);w.pop._lifecycle_step(2)
 check(not w.zombies.has(restored) and w.pop.pool.has(restored) and not restored.is_in_group("bodies"),"real military body cleans up into reusable actor pool")
 w.pop._lifecycle_step(600)
 check(w.pop.renewals.is_empty() and w.pop.count_virtual()==1,"return population is ready as one virtual actor after absence")
 w.player.position=point+Vector3.UP*w.player.eye_h;w.pop._spawn_step()
 check(w.pop.active.size()==1 and w.zombies.count(w.pop.active[0])==1 and not w.pop.active[0].is_dead(),"airbase re-entry restores one living actor with no duplicate world membership")
 check(w.pop.active[0].outfit=="soldier","replacement retains valid military origin at airbase")
 # Older saves that permanently lost the garrison get a finite delayed migration.
 w.pop.active.clear();w.pop.cells.clear();w.pop.hordes.clear();w.pop.specials.clear();w.pop.renewals.clear()
 w.garrison_seeded=true;w._recover_depleted_garrison()
 check(w.pop.renewals.size()==16 and w.pop.count_virtual()==0,"depleted legacy airbase receives delayed recovery without immediate visible spawns")
 w.queue_free();await process_frame;await process_frame;SaveGame.pending={}
 print("POPULATION_WORLD_LIFECYCLE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
