extends SceneTree
## W25 S7: dump the planned road centreline (world x, z) to res://shots/road_points.json (offline analysis).
## Run with `-- road=grid` for the old grid planner's line (tools/plan_road.py's input).
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var r := RoadNet.new(); root.add_child(r)
	await r.plan()
	var a: Array = []
	for p in r.points: a.append([p.x, p.y])
	DirAccess.make_dir_recursive_absolute("res://shots")
	var f := FileAccess.open("res://shots/road_points.json", FileAccess.WRITE); f.store_string(JSON.stringify(a)); f.close()
	print("DUMPED ", a.size())
	quit(0)
