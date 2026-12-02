extends SceneTree
## Verify catalogue coverage through the same cache used by GearScreen and gunsmith.

func _initialize() -> void:
	var failures := 0
	for id: String in Inventory.ITEMS:
		var texture := DZ.gear_texture(id)
		if texture == null or texture.get_width() < 256 or texture.get_height() != 256:
			push_error("Missing or invalid inventory thumbnail: " + id)
			failures += 1
	if DZ.gear_texture("rifle") != DZ.gear_texture(Inventory.DEFAULT_RIFLE):
		push_error("Legacy rifle does not share its canonical thumbnail")
		failures += 1
	print("Inventory thumbnails: %d items checked, %d failures" % [Inventory.ITEMS.size(), failures])
	quit(1 if failures else 0)
