extends SceneTree
class Runner extends Player:
 var tier:=0
 func _step_snow_tier()->int:return tier
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func _initialize()->void:
 var p:=Runner.new();p.body=BodyTemperature.new();p.needs=Needs.new();p.sprinting=true
 for tier in 6:
  p.tier=tier;p.stamina=100;p._stamina(5)
  var new_cost:=100-p.stamina;var old_cost:=12*SnowField.PLAYER_STAMINA_COST[tier]*5
  check(absf(old_cost/new_cost-2.5)<.001,"sprint endurance is 2.5x former duration at snow tier %d"%tier)
 p.tier=0;p.stamina=100;var elapsed:=0.0
 while not p.exhausted and elapsed<30:p._stamina(1.0/60);elapsed+=1.0/60
 check(absf(elapsed-100.0/4.8)<.05 and p.stamina==0,"rested bare-ground sprint lasts about 20.8 seconds and still exhausts")
 p.sprinting=false;p.moving=false;p._stamina(1)
 check(absf(p.stamina-8)<.01,"rest recovery rate is unchanged")
 p.moving=true;p._stamina(1)
 check(absf(p.stamina-12)<.01,"walking recovery remains half of rest recovery")
 p.needs.fatigue=100;p.stamina=100;p._stamina(.01)
 check(p.stamina<=45,"fatigue continues to reduce maximum stamina")
 p.free();print("SPRINT_ENDURANCE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
