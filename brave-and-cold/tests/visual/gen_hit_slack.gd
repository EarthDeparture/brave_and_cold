extends SceneTree
## Offline: measures every v3 infected's per-triangle drift from rigid (all clips, 12 frames each) for InfectedHitMesh
## and writes res://data/infected_hit_slack.json. Re-run after regenerating the infected GLBs (warm() warns if stale).
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var out := {}
	for v in 4:
		var mp := "res://assets/infected/v3/infected_v3_%d.glb" % v
		var t0 := Time.get_ticks_msec()
		var rec := InfectedHitMesh.slack_record(mp, 12)
		var mx := 0; var sum := 0
		for x: int in rec.slack_mm: mx = maxi(mx, x); sum += x
		print("SLACK %s tris %d max %d mm mean %.1f mm (%d ms)" % [mp, rec.tris, mx, float(sum) / rec.tris, Time.get_ticks_msec() - t0])
		out[mp] = rec
	var f := FileAccess.open(InfectedHitMesh.SLACK_CACHE, FileAccess.WRITE)
	f.store_string(JSON.stringify(out)); f.close()
	print("SLACK written")
	quit(0)
