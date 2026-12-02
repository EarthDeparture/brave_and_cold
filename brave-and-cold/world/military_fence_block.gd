class_name MilitaryFenceBlock
extends OutpostBlock
## The full footprint stops walkers. Shots only meet the visible substantial steel.
var steel:Array[Dictionary]=[]
var shot_bounds:=AABB()
func add_steel(xf:Transform3D,half:Vector3)->void:
 var extent:=xf.basis.x.abs()*half.x+xf.basis.y.abs()*half.y+xf.basis.z.abs()*half.z
 var bounds:=AABB(xf.origin-extent,extent*2)
 shot_bounds=bounds if steel.is_empty() else shot_bounds.merge(bounds)
 steel.append({"inverse":xf.affine_inverse(),"half":half})
func ray_t(eye:Vector3,dir:Vector3,max_t:float)->float:
 if steel.is_empty() or (not shot_bounds.has_point(eye) and shot_bounds.intersects_segment(eye,eye+dir*max_t)==null):return INF
 var best:=INF
 for part:Dictionary in steel:
  var inv:Transform3D=part.inverse;var o:=inv*eye;var d:=inv.basis*dir;var half:Vector3=part.half
  var near:=0.0;var far:=max_t
  for axis in 3:
   if absf(d[axis])<.000001:
    if absf(o[axis])>half[axis]:far=-1;break
   else:
    var enter:float=(-half[axis]-o[axis])/d[axis];var leave:float=(half[axis]-o[axis])/d[axis]
    near=maxf(near,minf(enter,leave));far=minf(far,maxf(enter,leave))
  if near<=far and far>=0:best=minf(best,near)
 return best
func sight_line_open(_a:Vector3,_b:Vector3)->bool:
 return true # Open wire is not a solid visual barrier for the infected.
