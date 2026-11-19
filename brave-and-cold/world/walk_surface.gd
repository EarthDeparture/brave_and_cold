class_name WalkSurface
extends RefCounted
## Exact support on a ribbon's rendered triangles, indexed in world X/Z.
const CELL := 8.0
var _cells: Dictionary = {}

func build(rows: Array) -> void:
	_cells.clear()
	for i in range(rows.size()-1):
		for j in range(rows[i].size()-1):
			for triangle in [[rows[i][j],rows[i+1][j],rows[i][j+1]], [rows[i][j+1],rows[i+1][j],rows[i+1][j+1]]]:
				var a:Vector3=triangle[0];var b:Vector3=triangle[1];var c:Vector3=triangle[2]
				if absf(Vector2(b.x-a.x,b.z-a.z).cross(Vector2(c.x-a.x,c.z-a.z)))<.00001:continue
				var low:=Vector2(minf(a.x,minf(b.x,c.x)),minf(a.z,minf(b.z,c.z)))
				var high:=Vector2(maxf(a.x,maxf(b.x,c.x)),maxf(a.z,maxf(b.z,c.z)))
				for x in range(floori(low.x/CELL),floori(high.x/CELL)+1):
					for z in range(floori(low.y/CELL),floori(high.y/CELL)+1):
						var key:=Vector2i(x,z)
						if not _cells.has(key):_cells[key]=[]
						_cells[key].append(triangle)

func height_at(x:float,z:float,foot_y:float=NAN) -> float:
	var result:=NAN
	for triangle in _cells.get(Vector2i(floori(x/CELL),floori(z/CELL)),[]):
		var a:Vector3=triangle[0];var b:Vector3=triangle[1];var c:Vector3=triangle[2]
		var ab:=Vector2(b.x-a.x,b.z-a.z);var ac:=Vector2(c.x-a.x,c.z-a.z);var ap:=Vector2(x-a.x,z-a.z)
		var denominator:=ab.cross(ac)
		var u:=ap.cross(ac)/denominator;var v:=ab.cross(ap)/denominator
		if u<-.00001 or v<-.00001 or u+v>1.00001:continue
		var h:=a.y+(b.y-a.y)*u+(c.y-a.y)*v
		# Do not teleport an actor underneath a raised bridge onto its deck.
		if not is_nan(foot_y) and h>foot_y+.65:continue
		if is_nan(result) or h>result:result=h
	return result


## W21: height_at() over a whole n x n grid (x0, z0, step) at once - rasterise each triangle onto the samples in its
## bounds instead of a triangle search per sample (the ragdoll patch: 729 samples, 9 ms -> ~1). Same rules as
## height_at (highest support, ignore decks > foot_y + 0.65). NAN where nothing.
func raster(x0:float,z0:float,step:float,n:int,foot_y:float=NAN) -> PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(n*n);out.fill(NAN)
	var x1:=x0+step*(n-1);var z1:=z0+step*(n-1)
	var seen:={}
	for cx in range(floori(x0/CELL),floori(x1/CELL)+1):
		for cz in range(floori(z0/CELL),floori(z1/CELL)+1):
			for triangle:Array in _cells.get(Vector2i(cx,cz),[]):
				var id:int=triangle.hash()
				if seen.has(id):continue
				seen[id]=true
				var a:Vector3=triangle[0];var b:Vector3=triangle[1];var c:Vector3=triangle[2]
				var ix0:=maxi(0,ceili((minf(a.x,minf(b.x,c.x))-x0)/step-.0001));var ix1:=mini(n-1,floori((maxf(a.x,maxf(b.x,c.x))-x0)/step+.0001))
				var iz0:=maxi(0,ceili((minf(a.z,minf(b.z,c.z))-z0)/step-.0001));var iz1:=mini(n-1,floori((maxf(a.z,maxf(b.z,c.z))-z0)/step+.0001))
				if ix0>ix1 or iz0>iz1:continue
				var ab:=Vector2(b.x-a.x,b.z-a.z);var ac:=Vector2(c.x-a.x,c.z-a.z)
				var denominator:=ab.cross(ac)
				for iz in range(iz0,iz1+1):
					for ix in range(ix0,ix1+1):
						var ap:=Vector2(x0+ix*step-a.x,z0+iz*step-a.z)
						var u:=ap.cross(ac)/denominator;var v:=ab.cross(ap)/denominator
						if u<-.00001 or v<-.00001 or u+v>1.00001:continue
						var h:=a.y+(b.y-a.y)*u+(c.y-a.y)*v
						if not is_nan(foot_y) and h>foot_y+.65:continue
						var k:=iz*n+ix
						if is_nan(out[k]) or h>out[k]:out[k]=h
	return out

