extends SceneTree
## Loads one script and prints its parse / compile errors (godot hides them behind "could not parse global class").
func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		var sc := load(a) as GDScript
		print("PARSE ", a, " ", sc != null and sc.can_instantiate())
	quit(0)
