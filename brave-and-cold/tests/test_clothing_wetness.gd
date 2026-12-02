extends SceneTree
## Weather, thermal and roof regressions without a full valley build.
var checks := 0
var failures := 0

class TreeSnow extends SnowField:
	func canopy_height_at(_x: float, _z: float) -> float: return 20.0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)

func advance_body(body: BodyTemperature, ambient: float, heat: float, activity: int, wetting: float, seconds := 3600) -> void:
	for step in seconds: body.update(1, ambient, 0, true, heat, activity, wetting, false)

func run() -> void:
	var weather := Weather.new()
	for state in [Weather.S.CLEAR, Weather.S.CLOUDY, Weather.S.FLURRY, Weather.S.SNOW]:
		weather.lock_state(state)
		check(weather.clothing_precipitation() == 0, "%s does not soak clothing" % weather.state_name())
	weather.lock_state(Weather.S.BLIZZARD)
	check(is_equal_approx(weather.clothing_precipitation(), 0.05), "full blizzard retains its established wetting rate")
	weather.wind = 40; weather.lock_state(Weather.S.SNOW); weather.wind = 40
	check(weather.clothing_precipitation() == 0, "a brief gust during normal snowfall cannot cause wetness")
	weather.precip = 0.825; weather.wind_base = 14
	var transition := weather.clothing_precipitation()
	check(transition > 0 and transition < 0.05, "severe weather blends wetness in gradually")
	weather.lock_state(Weather.S.BLIZZARD); weather.set_state(Weather.S.CLEAR)
	check(is_equal_approx(weather.clothing_precipitation(), 0.05), "storm wetness does not vanish before the weather clears")
	for activity in [0, 1, 2]:
		var dry := BodyTemperature.new(); dry.warmth = 0.95
		advance_body(dry, 18, 0, activity, 0)
		check(dry.wetness == 0 and dry.core <= 37.05, "heated room and activity %d remain dry without overheating" % activity)
		var near_fire := BodyTemperature.new(); near_fire.warmth = 0.95
		advance_body(near_fire, 18, 250, activity, 0)
		check(near_fire.wetness == 0, "direct fire and activity %d never generate sweat wetness" % activity)
	var room := BodyTemperature.new(); room.warmth = 0.95; room.wetness = 1
	advance_body(room, 12, 0, 1, 0)
	check(is_equal_approx(room.wetness, 5.0 / 6.0), "wet clothing dries throughout a warm room even while walking")
	var fireside := BodyTemperature.new(); fireside.warmth = 0.95; fireside.wetness = 1
	advance_body(fireside, 12, 150, 1, 0)
	check(is_equal_approx(fireside.wetness, 0.5), "direct heat dries clothing faster, preserving two-hour drying balance")
	var cold := BodyTemperature.new(); cold.wetness = 0.4
	advance_body(cold, -10, 0, 0, 0)
	check(is_equal_approx(cold.wetness, 0.4), "cold shelter blocks new moisture without instantly drying existing wetness")
	var exposed := BodyTemperature.new()
	advance_body(exposed, -15, 0, 0, 0.05, 300)
	check(exposed.wetness > 0, "exposure to a severe storm wets clothing")
	var waterproof := BodyTemperature.new(); waterproof.waterproof = 1
	advance_body(waterproof, -15, 0, 0, 0.05, 300)
	check(waterproof.wetness == 0, "waterproofing still protects against precipitation")
	var rain := BodyTemperature.new()
	advance_body(rain, 5, 0, 0, 0.1, 60)
	check(rain.wetness > 0, "the body still accepts exposed liquid precipitation")

	var world: Node3D = load("res://world/game_world.gd").new()
	world.set_process(false); world.set_physics_process(false) # Never add this host: avoid building the valley.
	var actor := Player.new(); actor.set_process(false); actor.set_physics_process(false)
	root.add_child(actor)
	actor.snow = TreeSnow.new()
	world.player = actor; world.weather.lock_state(Weather.S.BLIZZARD)
	var cabin := Cabin.new(); root.add_child(cabin); cabin.set_process(false)
	cabin.floor_y = Cabin.FLOOR_LOCAL_Y
	actor.cabins = [cabin]
	actor.position = Vector3(0, 2, 0)
	check(actor.is_under_roof() and world.clothing_precipitation() == 0, "actual world precipitation stops inside an unlit cabin")
	cabin.door_open = true
	check(world.clothing_precipitation() == 0, "an open door does not make the whole roofed room rain indoors")
	actor.position.x = Cabin.HX - 0.3
	check(world.clothing_precipitation() == 0, "far side of the room stays dry independently of fire distance")
	actor.position = Vector3(0, 2, Cabin.HZ + 1)
	check(not actor.is_under_roof() and world.clothing_precipitation() > 0, "stepping outside the doorway exposes the player")
	actor.position = Vector3(0, 7, 0)
	check(not actor.is_under_roof(), "standing above a roof is not indoor precipitation cover")
	actor.position = Vector3(0, 2, 0); cabin.burned = true
	check(not actor.is_under_roof() and world.clothing_precipitation() > 0, "a burned roofless cabin cannot stop precipitation")
	actor.cabins.clear()
	check(actor.is_sheltered() and not actor.is_under_roof() and world.clothing_precipitation() > 0, "dense canopy shelters wind but does not provide an invulnerable storm roof")
	for building: Node3D in [Store.new(), Hut.new(), Clinic.new(), Greenhouse.new(), Outbuilding.new(), OutpostHQ.new()]:
		building.set_process(false); building.set_physics_process(false)
		root.add_child(building)
		building.position = Vector3(25, 8, -10); building.rotation.y = 0.7
		building.set("floor_y", 8.3)
		actor.cabins = [building]; actor.position = building.to_global(Vector3(0, 1.8, 0))
		if building is Outbuilding:
			check(not actor.is_under_roof(), "a non-enterable prop footprint does not create an artificial indoor room")
		else:
			check(world.clothing_precipitation() == 0, "roof protection applies to %s at a rotated, elevated site" % building.get_script().resource_path.get_file())
		building.queue_free()
	actor.cabins.clear()
	var lookout := FireLookout.new(); root.add_child(lookout)
	actor.spatial_structures = [lookout]
	actor.position = Vector3(0, FireLookout.DECK_Y + 1.7, 0)
	check(world.clothing_precipitation() == 0, "the elevated lookout room stops storm wetness")
	actor.position = Vector3(0, 2, 0)
	check(world.clothing_precipitation() > 0, "the ground beneath the lookout is not mistaken for its room")
	world.player = null; world.free()
	actor.queue_free(); cabin.queue_free(); lookout.queue_free()
	await process_frame
	if OS.get_cmdline_user_args().has("world"): await test_world()
	print("CLOTHING_WETNESS_TEST checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func test_world() -> void:
	SaveGame.pending = {}; seed(29)
	var world: Node3D = load("res://world/game_world.gd").new(); root.add_child(world)
	for frame in 2400:
		await process_frame
		if bool(world.get("built")): break
	freeze(world); world.out_path = "test-no-autosave"; world._frames = 100; world.player.god = true
	world.weather.lock_state(Weather.S.BLIZZARD)
	var cabin: Cabin = world.cabins[0]
	cabin.stove_fuel_s = 8 * 3600
	world.player.position = cabin.to_global(Vector3(0, Cabin.FLOOR_LOCAL_Y + 1.7, 0))
	world.player.activity = 1; world.body.warmth = 0.95
	var climate: RoomClimate = world.room_at(world.player.position)
	climate.room_c = 18
	world.body.wetness = 0
	for frame in 120: world._process(0.1)
	check(world.body.wetness == 0, "real survival loop: walking in a heated cabin during a blizzard stays dry")
	world.body.wetness = 0.6
	for frame in 120: world._process(0.1)
	check(world.body.wetness < 0.6, "real survival loop: existing wetness dries away from the stove")
	world.player.position = cabin.to_global(Vector3(0, Cabin.FLOOR_LOCAL_Y + 1.7, Cabin.HZ + 2))
	world.body.wetness = 0
	for frame in 120: world._process(0.1)
	check(world.body.wetness > 0, "real survival loop: leaving the roof exposes clothing to the blizzard")
	world.weather.lock_state(Weather.S.SNOW); world.body.wetness = 0
	for frame in 120: world._process(0.1)
	check(world.body.wetness == 0, "real survival loop: ordinary outdoor snowfall does not wet clothing")
	world.queue_free(); await process_frame
