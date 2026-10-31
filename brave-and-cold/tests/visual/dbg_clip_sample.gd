extends SceneTree
## Samples a clip's fore / hind paw positions in node space at the authored 30 fps frames (compare with Blender).
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var sc: PackedScene = load("res://assets/models/animals/wolf_rig.glb")
	var m: Node3D = sc.instantiate()
	root.add_child(m)
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["trot"]:
		ap.play(clip, 0.0)
		for f in 17:
			ap.seek(f / 30.0, true)
			for b in ["fpaw.L", "hpaw.L", "upperarm.L"]:
				var o := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin
				print("GS %s %02d %s %.4f %.4f %.4f" % [clip, f, b, o.x, -o.z, o.y])   # back to Blender axes (x, y, z)
	quit(0)
