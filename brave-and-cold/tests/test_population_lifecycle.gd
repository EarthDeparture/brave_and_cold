extends SceneTree
class FlatPopulation extends Population:
 func _ready()->void:pass
 func _ground(_x:float,_z:float)->float:return 0.0
var pop:Population
var player:Player
var checks:=0
var failures:=0
var created:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func make(at:Vector3,id:int)->Zombie:
 created+=1
 var z:=Zombie.new();root.add_child(z);z.set_process(false);z._model=Node3D.new();z.add_child(z._model);z._id=id;z.position=at
 pop.world_list.append(z);return z
func corpse(at:Vector3,age:float,owned:=true)->Zombie:
 var z:=make(at,1);z.state=Zombie.State.DEAD;z.hp=0;z._dead_t=age;z.from_pop=owned
 z.add_to_group("bodies");z.set_meta("military_profile",MilitaryLoot.profile(at,"soldier"));pop.active.append(z)
 return z
func run()->void:
 player=Player.new();root.add_child(player);player.set_process(false);player.set_physics_process(false)
 pop=FlatPopulation.new();root.add_child(pop);pop.player=player;pop.make_zombie=make
 pop.outfit_at=func(_x:float,_z:float)->String:return "soldier"
 var body:=corpse(Vector3.ZERO,301)
 player.position=Vector3(1,1.69,0);pop._despawn_step();pop._lifecycle_step(.5)
 check(pop.active.is_empty() and pop.renewals.size()==1,"death releases its living cap slot and creates one delayed renewal")
 check(pop.world_list.has(body) and body.is_in_group("bodies"),"old nearby corpse remains lootable")
 check(not body.is_processing() and body.get_meta("corpse_frozen",false),"settled corpse no longer runs per-frame animation/AI")
 player.position.x=400;pop._lifecycle_step(119)
 check(pop.world_list.has(body),"leaving briefly does not remove a corpse")
 player.position.x=1;pop._lifecycle_step(.5);player.position.x=400;pop._lifecycle_step(119)
 check(pop.world_list.has(body),"returning resets the continuous absence timer")
 var proxy:=CorpseLootItem.new();proxy.id="military_backpack";proxy.corpse=body;body.add_child(proxy)
 pop._lifecycle_step(2)
 check(not pop.world_list.has(body) and pop.pool.has(body) and not body.is_in_group("bodies"),"old distant body is removed from world and recycled into bounded pool")
 check(body.get_children().filter(func(child:Node)->bool:return child is CorpseLootItem).is_empty(),"recycled corpses leave no ghost Nearby item references")
 check(pop.count_alive()==0 and pop.renewals.size()==1,"corpse cleanup does not instantly spawn a replacement")
 pop._lifecycle_step(200)
 check(pop.renewals.is_empty() and pop.count_virtual()==1 and pop.renewed_total==1,"cooldown and continuous absence create exactly one virtual replacement")
 check(pop.active.is_empty(),"renewal happens as data, with no distant AI node")
 player.position=Vector3(0,1.69,0);pop._spawn_step()
 check(pop.active.size()==1 and pop.world_list.size()==1 and pop.active[0]==body,"return materializes one recycled actor without duplicate world registration")
 check(not body.is_in_group("bodies") and not body.has_meta("corpse_loot") and not body.has_meta("renewal_id"),"reused actor has no corpse state or duplicated loot")
 body.state=Zombie.State.SLEEP;body.position.y=6.4
 check(pop.all_alive().is_empty() and pop.sleeper_list().size()==1,"active sleeper is saved once through sleeper collection")
 body.state=Zombie.State.IDLE
 check(absf(float(pop.all_alive()[0].y)-6.4)<.001,"multi-level living actor retains its saved height")
 # Persist cooldown progress independently from corpse nodes.
 var point:=Vector3(20,0,0);pop.schedule_replacement(point,MilitaryLoot.profile(point,"soldier"),100)
 player.position.x=400;pop._lifecycle_step(120)
 var saved:Dictionary=JSON.parse_string(JSON.stringify(pop.lifecycle_dict()))
 var restored:=FlatPopulation.new();root.add_child(restored);restored.player=player;restored.make_zombie=make
 restored.restore_lifecycle(saved)
 check(restored.renewals.size()==1 and restored.renewals[0].age==220 and restored.renewals[0].away==120,"save/reload preserves renewal and absence clocks")
 restored.queue_free()
 # A crowded cleanup sweep remains bounded and duplicates cannot accelerate timers.
 pop.active.clear();pop.world_list.clear();pop.renewals.clear();pop.cells.clear();pop.pool.clear()
 for i in 9:
  var dead:=corpse(Vector3(i,0,0),400,false);dead.set_meta("corpse_away_s",119)
  pop.world_list.append(dead)
 player.position.x=400;pop._despawn_step();pop._lifecycle_step(1)
 check(pop.corpses_cleaned==5 and pop.world_list.size()==5,"cleanup removes at most four corpses per step and repairs duplicate references")
 pop._lifecycle_step(1);pop._lifecycle_step(1)
 check(pop.world_list.is_empty() and pop.pool.size()==9,"all eligible bodies eventually clear without ghosts")
 # Invalid/free entries and corpses cannot permanently exhaust the active cap.
 for i in Population.T0_CAP:
  var dead:=corpse(Vector3(i,0,0),0,false)
 pop._despawn_step()
 check(pop.active.is_empty(),"sixty corpses cannot consume sixty living spawn slots")
 for dead:Zombie in pop.world_list:
  dead._dead_t=400;dead.set_meta("corpse_away_s",120)
 for step in 16:pop._lifecycle_step(1)
 check(pop.world_list.is_empty() and pop.pool.size()==Population.T0_CAP,"corpse recycling cannot grow the parked pool beyond its budget")
 pop.cells.clear();pop.renewals.clear();pop.add_virtual(Vector3.ZERO)
 var before:=created;var conserved:=true
 for cycle in 100:
  player.position=Vector3(0,1.69,0);pop._spawn_step()
  if pop.active.size()!=1:conserved=false;break
  var actor:Zombie=pop.active[0];actor.state=Zombie.State.DEAD;actor.hp=0;actor._dead_t=601
  player.position.x=400;pop._despawn_step();pop._lifecycle_step(301)
  conserved=conserved and pop.world_list.is_empty() and pop.count_virtual()==1 and pop.renewals.is_empty()
 check(conserved,"100 leave/kill/renew/return cycles conserve one population member without accumulating bodies")
 check(created==before and pop.pool.size()==Population.T0_CAP,"100 cycles reuse the existing actor pool without new allocations")
 pop.cells.clear();pop.renewals.clear()
 player.cam=Camera3D.new();player.add_child(player.cam);player.cam.far=1000
 player.position=Vector3(0,1.69,0);player.cam.look_at(Vector3(0,.3,-150));player.cam.make_current()
 var watched:=corpse(Vector3(0,0,-150),400,false);watched.set_meta("corpse_away_s",120)
 pop._despawn_step();pop._lifecycle_step(1)
 check(pop.world_list.has(watched),"a visible distant corpse is protected from cleanup")
 player.cam.look_at(Vector3(0,1.69,150));pop._lifecycle_step(1)
 check(not pop.world_list.has(watched),"eligible corpse clears after the player looks away")
 print("POPULATION_LIFECYCLE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
