extends SceneTree
## W24 look check: the title screen with Play / Are You Dead Yet? -> res://shots/review/w24/menu.png
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1920, 1080)
	var m: Node = (load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for f in 150: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/review/w24")
	root.get_texture().get_image().save_png("res://shots/review/w24/menu.png")
	quit(0)
