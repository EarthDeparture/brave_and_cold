class_name BunkerHydroponics
extends RefCounted
## Six reusable Farming plots on a small recirculating grow rack. Light is not
## free: the old backup generator must be fed with scavenged gasoline.

const PLOT_COUNT := 6
const WATER_CAP_L := 24.0
const START_WATER_L := 20.0
const HOURS_PER_GAS_CAN := 72.0
const LED_FACTOR := 0.82
const STARTER_WATER_VERSION := 2
const SUPPLY_HEADER_Y := -9.07
const LEVELS := [0.10, 0.86, 1.62]
const RACKS := [Vector3(-0.95, -12.0, 29.55), Vector3(2.95, -12.0, 29.55)]
const CROP_SHADER := preload("res://world/shaders/crop_leaf.gdshader")

var host
var plots: Array[Dictionary] = []
var water_l := START_WATER_L
var generator_hours := 0.0
var generator_on := false
var starter_fuel_issued := false
var _plants: Array[Node3D] = []
var _led_material: StandardMaterial3D
var _grow_lights: Array[OmniLight3D] = []


func build(bunker, saved: Dictionary = {}) -> void:
	host = bunker
	water_l = clampf(float(saved.get("water_l", START_WATER_L)), 0.0, WATER_CAP_L)
	if int(saved.get("version", 0)) < STARTER_WATER_VERSION:
		water_l = maxf(water_l, START_WATER_L)
	generator_hours = maxf(0.0, float(saved.get("generator_hours", 0.0)))
	starter_fuel_issued = bool(saved.get("starter_fuel_issued", generator_hours > 0.0))
	var commissioning_legacy_save := not starter_fuel_issued
	if not starter_fuel_issued:
		# Existing saves had an empty, inaccessible generator. Commission it once so
		# the bunker can demonstrate its intended food-growing loop without scavenging.
		generator_hours = HOURS_PER_GAS_CAN
		generator_on = true
		starter_fuel_issued = true
	else:
		generator_on = bool(saved.get("generator_on", false)) and generator_hours > 0.0
	var saved_plots: Array = saved.get("plots", [])
	for i in PLOT_COUNT:
		var plot := Farming.new_plot()
		if i < saved_plots.size() and saved_plots[i] is Dictionary:
			plot.merge(saved_plots[i], true)
			# Earlier bunker versions let unpowered crops dry-kill without a usable
			# initial charge. Restore only those drought deaths during this one-time fix.
			if commissioning_legacy_save and bool(plot.dead) and float(plot.frost_s) < Farming.rule("frost_kill_h") * 3600.0 and float(plot.dry_s) >= Farming.rule("dry_kill_h") * 3600.0:
				plot.dead = false
				plot.dry_s = 0.0
				plot.water = maxf(float(plot.water), 0.6)
				water_l = maxf(0.0, water_l - 0.5)
		plots.append(plot)
	_build_racks()
	_set_light_visual(generator_on)
	for i in PLOT_COUNT:
		var root := Node3D.new()
		root.name = "HydroponicCrop_%02d" % i
		var rack: Vector3 = RACKS[int(i / 3)]
		root.position = Vector3(rack.x, -12.0 + LEVELS[i % 3] + 0.24, rack.z)
		host.add_child(root)
		_plants.append(root)
		_refresh_plot(i)


func _material(key: String, color: Color, roughness := 0.82, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "BunkerHydro_" + key
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat


func _box(at: Vector3, size: Vector3, material: Material, name: String) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.name = name
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	host.add_child(mi)


func _tube(a: Vector3, b: Vector3, radius: float, material: Material, name: String, segments := 10) -> void:
	var delta := b - a
	if delta.length_squared() < 0.0001:
		return
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = delta.length()
	mesh.radial_segments = segments
	mesh.material = material
	mi.name = name
	mi.mesh = mesh
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, delta.normalized()))
	host.add_child(mi)


func _member(at: Vector3, size: Vector3, material: Material, name: String, shot: Array[AABB]) -> void:
	_box(at, size, material, name)
	shot.append(AABB(at - size * 0.5, size))


func _rack_group(boxes: Array[AABB]) -> void:
	if boxes.is_empty():
		return
	var bounds := boxes[0]
	for i in range(1, boxes.size()):
		bounds = bounds.merge(boxes[i])
	host.fixture_shot_groups.append({"bounds": bounds, "boxes": boxes})


func _build_racks() -> void:
	var frame := _material("rack_frame", Color(0.22, 0.28, 0.26), 0.70, 0.42)
	var enamel := _material("rack_enamel", Color(0.39, 0.45, 0.41), 0.74, 0.22)
	var channel := _material("nutrient_channel", Color(0.19, 0.25, 0.23), 0.48, 0.16)
	var water := _material("nutrient_water", Color(0.16, 0.25, 0.22), 0.30, 0.08)
	var rubber := _material("grommet", Color(0.10, 0.13, 0.12), 0.91)
	_led_material = _material("grow_led", Color(0.20, 0.24, 0.21), 0.42)
	_led_material.emission_enabled = true
	_led_material.emission = Color(0.70, 0.76, 0.58)
	var rack_block := Vector3(1.14, 2.28, 2.55)
	for rack_i in RACKS.size():
		var center: Vector3 = RACKS[rack_i]
		var boxes: Array[AABB] = []
		for xoff: float in [-0.51, 0.51]:
			for zoff: float in [-1.05, 1.05]:
				var post_x: float = center.x + xoff
				var post_z: float = center.z + zoff
				_tube(Vector3(post_x, -11.92, post_z), Vector3(post_x, -9.90, post_z), 0.035, frame, "RackPost")
				boxes.append(AABB(Vector3(post_x - 0.035, -11.92, post_z - 0.035), Vector3(0.07, 2.02, 0.07)))
		for zoff: float in [-1.05, 1.05]:
			for rail_y: float in [-11.91, -9.90]:
				_tube(Vector3(center.x - 0.51, rail_y, center.z + zoff), Vector3(center.x + 0.51, rail_y, center.z + zoff), 0.03, frame, "RackEndRail")
			for rail_x: float in [-0.51, 0.51]:
				_tube(Vector3(center.x + rail_x, -11.92, center.z - 1.05), Vector3(center.x + rail_x, -11.92, center.z + 1.05), 0.026, frame, "RackFootRail")
		for tier in range(3):
			var y: float = -12.0 + LEVELS[tier]
			# A real channel has a shallow rim, removable end caps and drain returns.
			_member(Vector3(center.x, y + 0.06, center.z), Vector3(1.00, 0.12, 2.22), enamel, "NutrientTrough", boxes)
			_member(Vector3(center.x, y + 0.128, center.z), Vector3(0.83, 0.014, 2.02), water, "TroughWaterSurface", boxes)
			for xedge: float in [-0.43, 0.43]:
				_member(Vector3(center.x + xedge, y + 0.17, center.z), Vector3(0.035, 0.09, 2.08), channel, "TroughLip", boxes)
			for zend: float in [-1.08, 1.08]:
				_member(Vector3(center.x, y + 0.16, center.z + zend), Vector3(0.89, 0.08, 0.055), enamel, "TroughEndCap", boxes)
			for cup_z: float in [-0.63, 0.0, 0.63]:
				var cup := MeshInstance3D.new()
				var pot := CylinderMesh.new()
				pot.top_radius = 0.095
				pot.bottom_radius = 0.066
				pot.height = 0.08
				pot.radial_segments = 10
				pot.material = rubber
				cup.name = "NetCup"
				cup.mesh = pot
				cup.position = Vector3(center.x, y + 0.20, center.z + cup_z)
				host.add_child(cup)
			# Low voltage bars sit below the shelf above each crop level.
			var led_y: float = y + (0.64 if tier < 2 else 0.69)
			for zoff: float in [-0.48, 0.48]:
				_member(Vector3(center.x, led_y, center.z + zoff), Vector3(0.72, 0.035, 0.06), _led_material, "LEDBar", boxes)
				for xoff: float in [-0.31, 0.31]:
					_member(Vector3(center.x + xoff, led_y + 0.055, center.z + zoff), Vector3(0.035, 0.08, 0.035), frame, "LEDClip", boxes)
			# Feed lines follow the rear upright; each tray gets one short, supported branch.
			_tube(Vector3(center.x + 0.47, y + 0.22, center.z - 0.95), Vector3(center.x + 0.47, y + 0.22, center.z + 0.95), 0.018, enamel, "DripManifold")
			_tube(Vector3(center.x + 0.47, y + 0.22, center.z + 0.95), Vector3(center.x + 0.47, y + 0.22, center.z + 1.23), 0.018, enamel, "FeedBranch")
			# Each tier has a short drain to one rear return riser; no loose drops through the trays.
			_tube(Vector3(center.x - 0.47, y + 0.015, center.z + 0.74), Vector3(center.x - 0.47, y + 0.015, center.z + 1.23), 0.022, enamel, "TrayDrain")
			var grow_light := OmniLight3D.new()
			grow_light.name = "HydroponicGrowLight"
			grow_light.position = Vector3(center.x, led_y - 0.08, center.z)
			grow_light.light_color = Color(0.78, 0.88, 0.66)
			grow_light.light_energy = 0.72
			grow_light.omni_range = 2.15
			grow_light.shadow_enabled = false
			grow_light.visible = false
			host.add_child(grow_light)
			_grow_lights.append(grow_light)
		# A cross brace at the rear stops the tall rack from swaying.
		_tube(Vector3(center.x - 0.42, -11.78, center.z - 0.99), Vector3(center.x + 0.42, -9.98, center.z - 0.99), 0.022, frame, "CrossBrace")
		_tube(Vector3(center.x + 0.42, -11.78, center.z - 0.99), Vector3(center.x - 0.42, -9.98, center.z - 0.99), 0.022, frame, "CrossBrace")
		var footprint := Rect2(center.x - rack_block.x * 0.5, center.z - rack_block.z * 0.5, rack_block.x, rack_block.z)
		host._block.append({"r": footprint, "y0": -12.0, "y1": -9.72})
		_rack_group(boxes)
	# Insulated pump cabinet, recirculation sump, sight tube and pressure gauge.
	_build_return_pump()


func _build_return_pump() -> void:
	var steel := _material("pump_steel", Color(0.34, 0.40, 0.38), 0.55, 0.48)
	var dark := _material("pump_dark", Color(0.17, 0.22, 0.21), 0.72, 0.32)
	var brass := _material("pump_brass", Color(0.48, 0.40, 0.25), 0.50, 0.55)
	var glass := _material("sight_glass", Color(0.28, 0.39, 0.37, 0.68), 0.22, 0.20)
	var center := Vector3(0.95, -12.0, 31.45)
	var boxes: Array[AABB] = []
	_member(center + Vector3(0, 0.14, 0), Vector3(0.74, 0.28, 0.58), dark, "PumpSkid", boxes)
	_member(center + Vector3(0, 0.53, 0), Vector3(0.57, 0.46, 0.44), steel, "PumpMotor", boxes)
	_member(center + Vector3(0, 0.79, 0), Vector3(0.60, 0.055, 0.47), dark, "MotorCover", boxes)
	# Motor cooling ribs and fasteners make the silhouette read as equipment at distance.
	for zoff in [-0.14, -0.07, 0.0, 0.07, 0.14]:
		_member(center + Vector3(0.30, 0.53, zoff), Vector3(0.025, 0.28, 0.025), dark, "MotorFin", boxes)
	for xoff in [-0.28, 0.28]:
		for zoff in [-0.20, 0.20]:
			var bolt := MeshInstance3D.new()
			var bolt_mesh := CylinderMesh.new(); bolt_mesh.top_radius = 0.032; bolt_mesh.bottom_radius = 0.032; bolt_mesh.height = 0.025; bolt_mesh.radial_segments = 8; bolt_mesh.material = brass
			bolt.mesh = bolt_mesh; bolt.position = center + Vector3(xoff, 0.823, zoff); bolt.name = "PumpBolt"; host.add_child(bolt)
	var tank := MeshInstance3D.new()
	var tank_mesh := CylinderMesh.new(); tank_mesh.top_radius = 0.22; tank_mesh.bottom_radius = 0.24; tank_mesh.height = 0.80; tank_mesh.radial_segments = 16; tank_mesh.material = steel
	tank.mesh = tank_mesh; tank.position = center + Vector3(-0.43, 0.53, -0.02); tank.name = "NutrientReservoir"; host.add_child(tank)
	for yoff in [0.16, 0.84]:
		var rim := MeshInstance3D.new(); var rim_mesh := TorusMesh.new(); rim_mesh.inner_radius = 0.22; rim_mesh.outer_radius = 0.245; rim.mesh = rim_mesh; rim.position = center + Vector3(-0.43, yoff, -0.02); rim.material_override = dark; rim.name = "ReservoirSeam"; host.add_child(rim)
	_tube(center + Vector3(-0.43, 0.93, -0.02), center + Vector3(-0.43, 1.05, -0.02), 0.10, dark, "ReservoirNeck")
	_tube(center + Vector3(-0.43, 0.35, 0.23), center + Vector3(-0.43, 0.72, 0.23), 0.035, glass, "WaterSightTube")
	_tube(center + Vector3(-0.43, 0.35, 0.23), center + Vector3(-0.43, 0.39, 0.23), 0.055, brass, "SightLowerValve")
	var panel_center := center + Vector3(0.08, 0.56, 0.30)
	_member(panel_center, Vector3(0.36, 0.42, 0.045), dark, "PumpControlPanel", boxes)
	_member(panel_center + Vector3(0, 0.12, 0.028), Vector3(0.22, 0.12, 0.012), _material("panel_face", Color(0.50, 0.52, 0.45), 0.8), "PanelLabel", boxes)
	var gauge := MeshInstance3D.new(); var face := CylinderMesh.new(); face.top_radius = 0.095; face.bottom_radius = 0.095; face.height = 0.035; face.radial_segments = 20; face.material = glass
	gauge.mesh = face; gauge.position = panel_center + Vector3(-0.06, -0.06, 0.048); gauge.rotation.x = PI * 0.5; gauge.name = "PressureGauge"; host.add_child(gauge)
	# Main supply stays inside the rear wall and ceiling slab. Only the short rack drops
	# emerge into the room; this avoids an exposed pipe crossing the ceiling.
	var feed_start := center + Vector3(0.25, 0.53, -0.18)
	_tube(center + Vector3(0.25, 0.35, -0.18), feed_start, 0.035, steel, "PumpDischarge")
	_tube(feed_start, Vector3(1.20, -11.47, 31.96), 0.035, steel, "PumpWallConnection")
	_tube(Vector3(1.20, -11.47, 31.96), Vector3(1.20, SUPPLY_HEADER_Y, 31.96), 0.035, steel, "HiddenSupplyWallRiser")
	_tube(Vector3(1.20, SUPPLY_HEADER_Y, 31.96), Vector3(1.20, SUPPLY_HEADER_Y, 30.78), 0.035, steel, "HiddenCeilingSupply")
	for rack: Vector3 in RACKS:
		var feed_x := rack.x + 0.47
		var return_x := rack.x - 0.47
		_tube(Vector3(1.20, SUPPLY_HEADER_Y, 30.78), Vector3(feed_x, SUPPLY_HEADER_Y, 30.78), 0.035, steel, "HiddenCeilingBranch")
		_tube(Vector3(feed_x, SUPPLY_HEADER_Y, 30.78), Vector3(feed_x, -11.75, 30.78), 0.028, steel, "RackFeedRiser")
		_tube(Vector3(return_x, -10.20, 30.78), Vector3(return_x, -12.12, 30.78), 0.028, steel, "RackReturnRiser")
		for tier in range(3):
			var manifold_y: float = -12.0 + LEVELS[tier] + 0.22
			_tube(Vector3(feed_x, manifold_y, 30.50), Vector3(feed_x, manifold_y, 30.78), 0.018, brass, "FeedRiserBranch")
		# Pipe saddles fix the exposed feed/return drops to the rack's rear uprights.
		for clip_y: float in [-10.3, -11.6]:
			_tube(Vector3(rack.x - 0.51, clip_y, 30.60), Vector3(return_x, clip_y, 30.78), 0.018, brass, "RackPipeClip")
			_tube(Vector3(rack.x + 0.51, clip_y, 30.60), Vector3(feed_x, clip_y, 30.78), 0.018, brass, "RackPipeClip")
		_tube(Vector3(return_x, -12.12, 30.78), Vector3(return_x, -12.12, 31.96), 0.028, steel, "HiddenFloorReturnBranch")
	# The return main stays below the floor slab and rises inside the pump skid.
	_tube(Vector3(RACKS[0].x - 0.47, -12.12, 31.96), Vector3(RACKS[1].x - 0.47, -12.12, 31.96), 0.035, steel, "HiddenFloorReturnHeader")
	_tube(Vector3(0.60, -12.12, 31.96), Vector3(0.60, -12.12, 31.20), 0.035, steel, "HiddenPumpReturn")
	_tube(Vector3(0.60, -12.12, 31.20), Vector3(0.60, -11.55, 31.20), 0.035, steel, "PumpReturnInlet")
	host._block.append({"r": Rect2(center.x - 0.55, center.z - 0.36, 1.1, 0.72), "y0": -12.0, "y1": -10.55})
	_rack_group(boxes)


func actions(inv: Inventory, say: Callable) -> Array:
	var out: Array = []
	var pump_at: Vector3 = host.room_world_pos(Vector3(0.95, -11.35, 31.45))
	var room_water := "Irrigation reserve • %.1f / %.0f L" % [water_l, WATER_CAP_L]
	if water_l <= WATER_CAP_L - 0.5 and inv.count("snow_portion") > 0:
		out.append({"pos": pump_at, "r": 2.0, "tol": 0.65, "text": "Melt clean snow into grow-water • %.1f L reserve" % water_l, "hold": 2.0,
			"act": func() -> void:
				if water_l >= WATER_CAP_L - 0.01 or inv.count("snow_portion") < 1: return
				inv.remove("snow_portion"); water_l = minf(WATER_CAP_L, water_l + 0.5)
				say.call("Added 0.5 L to the non-potable irrigation reserve")})
	elif water_l <= WATER_CAP_L - 0.5 and inv.count("clean_water") > 0 and inv.can_add("empty_bottle"):
		out.append({"pos": pump_at, "r": 2.0, "tol": 0.65, "text": "Pour clean water into the grow reserve • %.1f L" % water_l, "hold": 1.5,
			"act": func() -> void:
				if water_l >= WATER_CAP_L - 0.01 or inv.count("clean_water") < 1 or not inv.can_add("empty_bottle"): return
				inv.remove("clean_water"); inv.add("empty_bottle"); water_l = minf(WATER_CAP_L, water_l + 0.5)
				say.call("Added 0.5 L to the non-potable irrigation reserve")})
	else:
		out.append({"pos": pump_at, "r": 2.0, "tol": 0.65, "text": room_water, "hold": 0.0, "act": func() -> void:
			say.call("The closed loop feeds the trays. Top it up with a snow portion or a clean-water bottle")})

	var panel_at: Vector3 = host.room_world_pos(Vector3(9.66, -10.92, 31.15))
	if generator_hours > 0.01:
		out.append({"pos": panel_at, "r": 2.1, "tol": 0.7, "text": "%s hydroponic backup • %.1f h fuel" % ["Stop" if generator_on else "Start", generator_hours], "hold": 1.0,
			"act": func() -> void:
				generator_on = not generator_on
				_set_light_visual(generator_on)
				say.call("Grow lights and nutrient-loop freeze protection %s • %.1f h fuel remains" % ["on" if generator_on else "off", generator_hours])})
	elif inv.count("gas_can") > 0 and inv.can_add("gas_can_empty"):
		out.append({"pos": panel_at, "r": 2.1, "tol": 0.7, "text": "Fuel the backup generator • 5 L gasoline", "hold": 3.0,
			"act": func() -> void:
				if generator_hours > 0.01 or inv.count("gas_can") < 1 or not inv.can_add("gas_can_empty"): return
				inv.remove("gas_can"); inv.add("gas_can_empty"); generator_hours = HOURS_PER_GAS_CAN; generator_on = true
				_set_light_visual(true)
				say.call("Generator started • grow lights and freeze protection have %.0f game-hours of fuel" % generator_hours)})
	else:
		out.append({"pos": panel_at, "r": 2.1, "tol": 0.7, "text": "Grow-light generator • %s" % ("running" if generator_on else "out of fuel"), "hold": 0.0,
			"act": func() -> void: say.call("The grow LEDs need a gasoline can; the stove still supplies heat")})

	for i in plots.size():
		var p: Dictionary = plots[i]
		var pos := plot_world(i)
		var status := Farming.status(p)
		if generator_hours <= 0.0 or not generator_on:
			if Farming.can_grow(p): status += " • grow lights off"
		if String(p.crop) == "":
			var added := false
			for crop_id: String in Farming.crop_ids():
				var seed_id := String(Farming.crop(crop_id).seed)
				if inv.count(seed_id) <= 0: continue
				var cid := crop_id
				out.append({"pos": pos, "r": 2.25, "tol": 0.55, "text": "Plant %s • %s x%d" % [Farming.crop(cid).name, inv.name_of(seed_id).to_lower(), inv.count(seed_id)], "hold": 3.0,
					"act": func() -> void:
						var result := Farming.plant(plots[i], cid, inv)
						if result.begins_with("Planted") and water_l >= 0.5:
							var starter_irrigation := {"water_l": water_l}
							result += " • " + Farming.water(plots[i], inv, starter_irrigation)
							water_l = float(starter_irrigation.water_l)
						say.call(result); _refresh_plot(i)})
				added = true
			if not added:
				out.append({"pos": pos, "r": 2.25, "tol": 0.55, "text": "Empty grow tray • needs seed or seed potato", "hold": 0.0,
					"act": func() -> void: say.call("The bunker racks use the same seeds as the greenhouse")})
			continue
		if Farming.ripe(p) or bool(p.dead):
			out.append({"pos": pos, "r": 2.25, "tol": 0.55, "text": ("Clear " if bool(p.dead) else "Harvest ") + status, "hold": 2.0,
				"act": func() -> void: say.call(Farming.harvest(plots[i], inv)); _refresh_plot(i)})
		elif float(p.water) < 0.95:
			var source := "reserve %.1f L" % water_l if water_l >= 0.5 else ("clean-water bottle" if inv.count("clean_water") > 0 else "needs irrigation water")
			out.append({"pos": pos, "r": 2.25, "tol": 0.55, "text": "Water %s • %s" % [status, source], "hold": 1.5 if water_l >= 0.5 or inv.count("clean_water") > 0 else 0.0,
				"act": func() -> void:
					var barrel := {"water_l": water_l}
					var result := Farming.water(plots[i], inv, barrel)
					water_l = float(barrel.water_l)
					say.call(result); _refresh_plot(i)})
		else:
			out.append({"pos": pos, "r": 2.25, "tol": 0.55, "text": status, "hold": 0.0, "act": func() -> void: say.call(status)})
	return out


func plot_world(i: int) -> Vector3:
	var rack: Vector3 = RACKS[int(i / 3)]
	var level: float = LEVELS[i % 3]
	# Aim just in front of the trough lip from the aisle side. Each tier and rack
	# has a distinct, unobstructed target that stays within reach while standing close.
	return host.room_world_pos(Vector3(rack.x, -12.0 + level + 0.22, rack.z - 1.40))


func advance(game_s: float, air_c: float) -> void:
	if game_s <= 0.0:
		return
	var powered_s := minf(game_s, generator_hours * 3600.0) if generator_on else 0.0
	var light := LED_FACTOR if powered_s > 0.0 else 0.0
	for i in plots.size():
		var p: Dictionary = plots[i]
		var before := Farming.stage(p) + Farming.status(p)
		var powered_air := maxf(air_c, 15.0)
		var dormant_air := maxf(air_c, 8.0)
		if powered_s > 0.0: Farming.advance(p, powered_s, powered_air, light)
		if game_s > powered_s:
			# The insulated nutrient loop retains a cool dormant temperature when off;
			# powered operation supplies freeze protection for reliable winter production.
			# Dormancy also lowers transpiration so outages do not dry-kill a crop at once.
			Farming.advance(p, (game_s - powered_s) * 0.1, dormant_air, 0.0)
		if Farming.stage(p) + Farming.status(p) != before: _refresh_plot(i)
	if generator_on:
		generator_hours = maxf(0.0, generator_hours - game_s / 3600.0)
		if generator_hours <= 0.001:
			generator_hours = 0.0
			generator_on = false
			_set_light_visual(false)


func _set_light_visual(on: bool) -> void:
	if _led_material == null:
		return
	_led_material.albedo_color = Color(0.70, 0.76, 0.58) if on else Color(0.20, 0.24, 0.21)
	_led_material.emission_energy_multiplier = 1.8 if on else 0.0
	for grow_light: OmniLight3D in _grow_lights:
		grow_light.visible = on


func _refresh_plot(i: int) -> void:
	var root := _plants[i]
	for child in root.get_children():
		child.queue_free()
	var p: Dictionary = plots[i]
	if String(p.crop) == "":
		return
	var crop_mesh := Greenhouse._crop_mesh("crop_%s_%s" % [String(p.crop), Farming.stage(p)])
	if crop_mesh == null:
		return
	var rng := RandomNumberGenerator.new(); rng.seed = 901 + i * 37
	for plant_i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = crop_mesh
		mi.position = Vector3((plant_i - 1) * 0.18, 0.0, (plant_i - 1) * 0.29)
		mi.rotation.y = rng.randf_range(0.0, TAU)
		var scale := rng.randf_range(0.44, 0.51)
		mi.scale = Vector3(scale, scale, scale)
		var mat := ShaderMaterial.new(); mat.shader = CROP_SHADER
		mat.set_shader_parameter("jitter", rng.randf_range(-1.0, 1.0))
		mat.set_shader_parameter("frost", clampf(float(p.frost_s) / (Farming.rule("frost_kill_h") * 3600.0), 0.0, 1.0) if not bool(p.dead) else 0.0)
		mat.set_shader_parameter("withered", 1.0 if bool(p.dead) else 0.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
		root.add_child(mi)


func state_dict() -> Dictionary:
	return {"version": 2, "plots": plots.duplicate(true), "water_l": water_l, "generator_hours": generator_hours, "generator_on": generator_on, "starter_fuel_issued": starter_fuel_issued}
