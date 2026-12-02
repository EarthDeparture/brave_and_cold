extends SceneTree
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func run()->void:
 var holder:=Node3D.new();root.add_child(holder)
 var bays:Array[Dictionary]=[{"a":Vector3.ZERO,"b":Vector3(3,0,0)}]
 var shapes:=MilitaryFence.build(holder,PackedVector3Array([Vector3.ZERO,Vector3(3,0,0)]),bays,2.4)
 var block:=MilitaryFenceBlock.new();root.add_child(block);block.setup("fence",Vector3(1.5,0,0),0,Vector2(1.5,.06),2.52)
 for shape:Dictionary in shapes:block.add_steel(shape.xf,shape.half)
 check(block.ray_t(Vector3(1.5,1.44,-2),Vector3.BACK,4)==INF,"open mesh allows bullets from outside")
 check(block.ray_t(Vector3(1.5,1.44,2),Vector3.FORWARD,4)==INF,"open mesh allows bullets from inside")
 check(block.ray_t(Vector3(0,1.44,-2),Vector3.BACK,4)<2,"visible post stops a shot")
 check(block.ray_t(Vector3(1.5,2.305,-2),Vector3.BACK,4)<2,"visible top rail stops a shot")
 check(block.ray_t(Vector3(1.5,.12,-2),Vector3.BACK,4)<2,"visible bottom rail stops a shot")
 check(block.ray_t(Vector3(.09,1.44,-2),Vector3.BACK,4)<2,"visible panel side frame stops a shot")
 check(block.ray_t(Vector3(.075,.30,-2),Vector3.BACK,4)<2,"visible fastening bracket stops a shot")
 check(block.ray_t(Vector3(1.5,2.7,-2),Vector3.BACK,4)==INF,"shots above fence pass")
 check(block.sight_line_open(Vector3(1.5,1,-2),Vector3(1.5,1,2)),"open mesh is not an opaque AI sight wall")
 var q:=block.resolve(1.5,0,.35)
 check(absf(q.y)>=.4 and block.blocks_xz(1.5,0),"full wire panel still blocks actors and virtual population")
 check(HitZones.building_block([block],Vector3(1.5,1.44,-2),Vector3.BACK,4)==INF,"shared weapon trace respects open mesh")
 var target:=Zombie.new();root.add_child(target);target.set_process(false);target.position=Vector3(1.5,0,2);target.add_to_group("hostile")
 var trace:=HitZones.trace(self,null,null,Vector3(1.5,1.44,-2),Vector3.BACK,8,["hostile"],[block])
 check(trace.get("node")==target and not trace.get("world",false),"actual weapon trace can hit infected through the panel")
 var solid:=OutpostBlock.new();root.add_child(solid);solid.setup("wall",Vector3(1.5,0,1),0,Vector2(1.5,.1),3)
 check(HitZones.building_block([block,solid],Vector3(1.5,1.44,-2),Vector3.BACK,5)<4,"a real wall behind open mesh remains solid")
 check(MilitaryFence._wire.surface_get_array_len(0)/3<160,"wire geometry stays below 160 triangles per bay")
 check(holder.get_children().all(func(n:Node)->bool:return n is MultiMeshInstance3D),"kit creates batched geometry without individual wire nodes")
 # An inclined bay's collision is transformed with its geometry, not a tall rectangle.
 var incline:=MilitaryFence.bay_transform(Vector3(10,1,0),Vector3(13,1.6,0),2.4)
 var tilted:=MilitaryFenceBlock.new();root.add_child(tilted);tilted.setup("fence",Vector3(11.5,1,0),0,Vector2(1.5,.06),3.12)
 tilted.add_steel(incline*Transform3D(Basis.IDENTITY,Vector3(1.5,2.305,0)),Vector3(1.41,.0225,.0225))
 check(tilted.ray_t(Vector3(11.5,3.605,-2),Vector3.BACK,4)<2,"sloped rail blocks exactly at its visible height")
 check(tilted.ray_t(Vector3(11.5,3.3,-2),Vector3.BACK,4)==INF,"empty space below sloped rail stays open")
 print("MILITARY_FENCE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
