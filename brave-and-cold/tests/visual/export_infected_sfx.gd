extends SceneTree
## Writes the W21 infected body sounds (procedural) to shots/audio/ so they can be listened to outside the game.
func _initialize() -> void:
	Sfx.recorded_enabled = false
	DirAccess.make_dir_recursive_absolute("res://shots/audio")
	for id in ["bonesnap", "bodyfall_snow", "bodyfall_wood", "rasp", "rasp_winded", "headcrack", "fleshhit"]:
		var st := Sfx.get_stream(id)
		st.save_to_wav("res://shots/audio/%s.wav" % id)
		print("SFX %s %.2f s" % [id, st.get_length()])
	quit(0)
