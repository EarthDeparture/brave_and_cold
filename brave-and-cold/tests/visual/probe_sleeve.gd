extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var rig := SurvivorHandRig.new(); root.add_child(rig)
	await process_frame
	var sk := rig.skeleton
	for b in sk.get_bone_count():
		print("RIGPROBE bone ", b, " ", sk.get_bone_name(b), " parent=", sk.get_bone_parent(b), " grest_y=", snapped(sk.get_bone_global_rest(b).basis.y, Vector3.ONE*0.01), " o=", snapped(sk.get_bone_global_rest(b).origin, Vector3.ONE*0.001))
	for g in ["Relaxed", "ToolGrip", "StockGrip", "ForeGrip", "Trigger", "Shaft"]:
		if not rig.grips.has(g): continue
		rig.pose(g)
		var hb := sk.find_bone("hand")
		print("RIGPROBE grip ", g, " hand_y=", snapped(sk.get_bone_global_pose(hb).basis.y, Vector3.ONE*0.01), " hand_z=", snapped(sk.get_bone_global_pose(hb).basis.z, Vector3.ONE*0.01), " neutral=", snapped(rig.neutral_elbow_dir(), Vector3.ONE*0.01))
	print("RIGPROBE skeleton xf=", sk.transform, " parent=", sk.get_parent().name, " ", sk.get_parent().transform)
	quit(0)
