extends SceneTree
## Render the actual inventory drawing path at cell, recipe and inspected sizes.

class ReviewWorld extends Node:
	var opening: Node = null
	var rifle_up := false
	var frostbite: Frostbite = null

class IconReview extends Control:
	const IDS := ["parka", "work_gloves", "axe", "timber_bolt_carbine", "service_9", "ammo_9mm", "gas_can", "gas_can_empty", "clean_water", "empty_bottle", "carrot_seeds", "beet_seeds", "venison_raw", "venison_cooked", "venison_dried", "trout_raw", "tea_rose_hip", "meat_stew", "bandage", "antibiotics", "cordage", "reishi", "wolf_pelt", "wolf_fur"]
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 1440, 1000), GearScreen.SURFACE)
		for i in IDS.size():
			var pos := Vector2(i % 6 * 240 + 12, floori(float(i) / 6.0) * 220 + 20)
			draw_rect(Rect2(pos, Vector2(216, 155)), GearScreen.TILE)
			DZ.gear_icon(self, IDS[i], Rect2(pos + Vector2(4, 5), Vector2(98, 98)))
			DZ.item_icon(self, IDS[i], Rect2(pos + Vector2(132, 13), Vector2(35, 35)))
			DZ.item_icon(self, IDS[i], Rect2(pos + Vector2(132, 64), Vector2(57, 34)), 0.4)
			draw_string(ThemeDB.fallback_font, pos + Vector2(4, 139), String(Inventory.ITEMS[IDS[i]]["name"]), HORIZONTAL_ALIGNMENT_LEFT, 208, 16, GearScreen.TEXT)
		DZ.gear_icon(self, "venison_raw", Rect2(20, 894, 178, 100))
		DZ.gear_icon(self, "parka", Rect2(260, 894, 178, 100))
		DZ.gear_icon(self, "timber_bolt_carbine", Rect2(500, 894, 178, 100))

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1440, 1000)
	var review := IconReview.new()
	review.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(review)
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots/icon-review")
	root.get_texture().get_image().save_png("res://shots/icon-review/godot-icons.png")
	print("Inventory icon drawing captured")
	review.queue_free()
	await process_frame
	root.size = Vector2i(1600, 900)
	var world := ReviewWorld.new()
	root.add_child(world)
	var body := BodyTemperature.new()
	var inv := Inventory.new(body)
	for id: String in IconReview.IDS: inv.add(id)
	inv.extra = {"jacket": "parka", "hands": "work_gloves"}
	inv.active_rifle = Inventory.DEFAULT_RIFLE
	var player := Player.new()
	var gear := GearScreen.new()
	root.add_child(gear)
	gear.setup(world, inv, player, Needs.new(), body, GameClock.new(), null)
	gear.visible = true
	gear._c.queue_redraw()
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/icon-review/inventory.png")
	print("GearScreen inventory captured")
	player.free()
	quit()
