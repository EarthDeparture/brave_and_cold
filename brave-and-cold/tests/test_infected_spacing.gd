extends SceneTree
class FlatPopulation extends Population:
 func _ready()->void:pass
 func _ground(_x:float,_z:float)->float:return 0.0
var checks:=0
var failures:=0
var actors:Array[Zombie]=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func actor(p:Vector3,id:=1)->Zombie:
 var z:=Zombie.new();root.add_child(z);z.set_process(false);z.position=p;z._id=id;z.add_to_group("hostile")
 z._model=Node3D.new();z.add_child(z._model);actors.append(z);return z
func pressure(z:Zombie,r:=1.4)->Vector3:
 ZombieCrowd.reset();return ZombieCrowd.pressure(z,z.position,r)
func run()->void:
 var a:=actor(Vector3.ZERO);var b:=actor(Vector3(.9,0,0))
 check(a._crowd_steering(a.position).x<0,"idle neighbours begin spreading before bodies touch")
 a.state=Zombie.State.CHASE
 check(a._crowd_steering(a.position)==Vector3.ZERO and a._separation(a.position,.1)==Vector3.ZERO,"pursuit does not inherit idle personal space")
 b.position.x=.3;ZombieCrowd.reset()
 check(a._separation(a.position,.1).x<0,"pursuit retains close body clearance")
 a.state=Zombie.State.IDLE;b.position=Vector3.ZERO
 var pa:=pressure(a);var pb:=ZombieCrowd.pressure(b,b.position,1.4)
 check(pa.length()>.9 and (pa+pb).length()<.0001,"exact overlap gets opposite directions even with identical seed ids")
 b.position=Vector3(.4,3.2,0)
 check(pressure(a)==Vector3.ZERO,"different floors do not repel each other")
 b.position=Vector3(.4,0,0)
 for state in [Zombie.State.DEAD,Zombie.State.SLEEP]:
  b.state=state;check(pressure(a)==Vector3.ZERO,"dead/sleep state excluded: "+str(state))
 b.state=Zombie.State.IDLE;b.hide()
 check(pressure(a)==Vector3.ZERO,"parked invisible pool members are excluded")
 b.show();b.knocked=true;check(pressure(a)==Vector3.ZERO,"knocked bodies are excluded");b.knocked=false
 b._vault_t=0;check(pressure(a)==Vector3.ZERO,"vaulting actors are excluded");b._vault_t=-1
 b.remove_from_group("hostile");check(pressure(a)==Vector3.ZERO,"friendly residents are excluded");b.add_to_group("hostile")
 for lod in [1,2]:
  a._lod=lod;check(pressure(a).x<0,"spacing remains active at AI LOD "+str(lod))
 ZombieCrowd.reset();ZombieCrowd.prepare(self);var builds:=ZombieCrowd.rebuilds
 b._id+=1
 check(ZombieCrowd.pressure(a,a.position,1.4)==Vector3.ZERO,"same-frame pool reuse cannot leave a ghost neighbour")
 ZombieCrowd.prepare(self);check(ZombieCrowd.rebuilds==builds,"one snapshot per frame, independent of actor count")
 var wall:=OutpostBlock.new();wall.setup("test",Vector3(.2,0,0),0,Vector2(.05,2),3);root.add_child(wall);a._near_cabins=[wall]
 check(pressure(a)==Vector3.ZERO,"a solid wall prevents pressure from an adjacent room")
 a._near_cabins=[];wall.queue_free()
 a.feeding=true;check(a._crowd_steering(a.position)==Vector3.ZERO,"feeding actor holds position");a.feeding=false
 a._stagger=1;check(a._crowd_steering(a.position)==Vector3.ZERO,"hit reaction is not interrupted");a._stagger=0
 # Spread 60 live agents across the grid: comparisons must stay local.
 for z in actors:z.position.x+=100
 var group:Array[Zombie]=[]
 for i in 60:group.append(actor(Vector3(i*5,0,20),i+50))
 ZombieCrowd.reset();var comparisons:=ZombieCrowd.comparisons;var t:=Time.get_ticks_usec()
 for z in group:ZombieCrowd.pressure(z,z.position,1.4)
 var us:=Time.get_ticks_usec()-t
 check(ZombieCrowd.comparisons-comparisons<120,"spatial buckets avoid all-pairs scans for dispersed population (%d us)"%us)
 var player:=Player.new();root.add_child(player);player.set_process(false);player.set_physics_process(false)
 var pop:=FlatPopulation.new();root.add_child(pop);pop.set_process(false);pop.player=player
 a.position=Vector3.ZERO;b.position=Vector3(0,3.2,0);pop.active=[a,b]
 seed(180);var expected:=randf();seed(180)
 var vacant:=pop._spawn_spot(Vector3.ZERO)
 check(vacant.length()>=.8 and vacant.length()<=2.7,"occupied outdoor spawn selects a nearby clear spot")
 check(randf()==expected,"spawn search does not consume gameplay random numbers")
 pop.spawn_clear=func(_from:Vector3,_to:Vector3)->bool:return false
 check(pop._spawn_spot(Vector3.ZERO)==Vector3.ZERO,"blocked routes do not teleport actors through walls")
 pop.spawn_clear=Callable();pop.blocked_at=func(_x:float,_z:float)->bool:return true
 check(pop._spawn_spot(Vector3.ZERO)==Vector3.ZERO,"no-space fallback preserves the population record")
 pop.blocked_at=Callable();a.position.x=200
 check(pop._spawn_spot(a.position)==a.position,"distant scope promotions keep their visible proxy location")
 a.position=Vector3.ZERO;a.state=Zombie.State.DEAD
 check(pop._spawn_spot(Vector3.ZERO)==Vector3.ZERO,"corpses and upstairs actors do not reserve ground-floor spawn space")
 print("INFECTED_SPACING_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
