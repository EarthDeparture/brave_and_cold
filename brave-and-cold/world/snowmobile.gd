class_name Snowmobile
extends Node3D
## W20 V0: a worn utility snowmobile (graybox). Custom kinematic controller on Terrain3D - not VehicleBody3D (wheel
## physics fights a tracked sled on a heightfield). Design: claude/w20-snowmobile-fuel-plan-2026-11-18.md.
## W25 S8 (Troy: "feels like a semi truck"): a light, quick mountain sled. Roads 20 m/s (72 km/h), packed 16, powder 13,
## deep drifts 6 (can bog). Steering is a yaw rate that eases in (~0.2 s), tight at low speed (3.2 m min radius), and
## the skis' grip caps the lateral force per surface, so a hard turn at speed slides (more on ice) and scrubs speed.
## The sled leans into turns (the rider's view leans half as much) and the track throws a snow roost behind it.
const MAX_ROAD := 20.0
const MAX_TRACK := 16.0
const MAX_POWDER := 13.0
const MAX_DEEP := 6.0
const MAX_REVERSE := 3.0
const ACCEL := 6.0               # m/s^2 from a standstill, fading toward the surface's top speed
const BRAKE := 9.0
const DRAG := 1.4                # coasting decel, m/s^2 (track and ski drag in snow) + DRAG_V2 * v^2
const DRAG_V2 := 0.012
const R_MIN := 3.2               # tightest turn (m) at walking pace
const YAW_LOW := 1.9             # rad/s yaw cap at 5 m/s ...
const YAW_HIGH := 0.95           # ... and at 20 m/s (R 21 m before the skis let go)
const STEER_IN := 5.0            # steering eases in / out (1/s): keys are on/off, a sled's bars are not
const STEER_OUT := 7.0
const GRIP := {"road": 12.0, "track": 11.0, "powder": 10.0, "deep": 8.0, "ice": 3.5}   # lateral m/s^2 the skis hold (carving skis + a leaning rider: ~1 g on packed snow)
const OVERSTEER := 1.5          # yaw past the grip-limited turn rate at full lock (the rest is slide)
const SLIP_MAX := 0.3            # sideways : forward speed cap (~17 deg drift)
const SHIELD_K := 0.5            # share of the ride-speed wind that gets past the windshield (GameWorld wind chill)
const LEAN_MAX := 0.24           # rad (~14 deg) into the turn
const CAM_LEAN := 0.5            # the rider's head holds half of it
const CLIMB_SOFT := 0.30         # grade where uphill speed starts to fall
const CLIMB_MAX := 0.55          # grade it cannot climb (~29 deg)
const LEN := 2.9
const HALF_W := 0.55
const RADIUS := 0.75             # trunk / wall clearance
const CRASH_SPEED := 6.0
const TANK_L := 15.0
const L_PER_KM := 0.4
const IDLE_L_PER_REAL_MIN := 0.03  # idle burn on REAL time: the 30-48x survival clock would drain a tank parked
                                   # for a few real minutes (1.5 L / game h = 1.5 L every 2 real min at 30x)
const NOISE_IDLE := 100.0
const NOISE_FULL := 250.0
const SEAT_EYE := Vector3(0.0, 1.62, 0.28)   # sled-local eye position when seated (sled faces -Z)

var world: Node3D
var speed := 0.0                 # signed, m/s along the heading
var heading := 0.0               # yaw, radians (Godot: -Z forward)
var fuel_l := 3.0
var condition := 100.0
var engine_on := false
var rider: Node3D = null
var throttle := 0.0              # 0..1 (last input), for noise / audio
var steer_in := 0.0
var brake_in := 0.0
var sim_input := false           # tests drive it without key events
var sim_throttle := 0.0
var sim_steer := 0.0
var sim_brake := 0.0
var distance_m := 0.0
var crashes := 0
var last_surface := ""
var last_hit := ""
var owner_note := ""             # "mara": the crew sled (note on the seat, locked until the crew leaves it)
var locked_until_s := 0.0        # calendar-elapsed game seconds (clock.total_game_s) before it may be taken
var cargo: Dictionary = {}       # item -> count in the rear rack box, taken once
var note_read := false
var _noise_t := 0.0
var _pitch := 0.0
var _roll := 0.0
var lat := 0.0                   # sideways slide (m/s, + = left) - the skis let go past their grip
var yaw_rate := 0.0
var lean := 0.0                  # rad, + = left side down
var _steer_s := 0.0
var _spray: GPUParticles3D
var _plume: GPUParticles3D
var _idle_lo: AudioStreamPlayer3D     # the recorded idle, pitched with the revs
var _shot: AudioStreamPlayer3D        # start / sputter one-shots
const ENGINE_DB_IDLE := -15.0
const ENGINE_DB_FULL := -9.0
const PITCH_MAX := 1.15
const DUCK_DB := -14.0
var _duck_db := 0.0
## How far under the radio the engine sits: any live caption on the HUD means the player is hearing a broadcast.
func _duck(dt: float) -> float:
	var hud = world.get("hud") if world != null else null
	var hearing: bool = hud != null and String(hud.get("radio_heading")) != ""
	_duck_db = move_toward(_duck_db, DUCK_DB if hearing else 0.0, dt * (40.0 if hearing else 12.0))
	return _duck_db
var _rpm := 0.0
var _vol := 0.0                       # 0..1 engine level (fades on start / stop)
var _start_t := -1.0                  # >= 0 while a start attempt plays out
var _start_ok := false
var _warm_s := 0.0                    # real seconds of warmth left after running: a warm engine starts first pull
var headlight_on := true
var _head: SpotLight3D
var _tail: OmniLight3D
var _lure_t := 0.0
const IDLE := "res://assets/audio/local/sled_idle.ogg"       # Troy's reference recording (local only, not shipped)
const START := "res://assets/audio/local/sled_start.ogg"
const SPUTTER := "res://assets/audio/local/sled_sputter.ogg"
const START_CATCH_S := 0.15           # the recording catches almost at once
const START_SETTLE_S := 4.6           # the idle loop takes over as the warm-up clip fades
const HEAD_RANGE := 55.0
var _rng := RandomNumberGenerator.new()

func setup(w: Node3D, x: float, z: float, yaw: float) -> void:
	world = w; heading = yaw; name = "Snowmobile"; _rng.seed = 20261118
	_build_model()
	var g: Vector3 = world._ground(x, z)
	global_position = g; _settle(0.0)
	_idle_lo = _player(IDLE, true); _shot = _player("", false)
	_head = SpotLight3D.new(); _head.name = "Headlight"; add_child(_head)
	_head.position = Vector3(0.0, 0.78, -1.80); _head.rotation.x = -0.13   # just ahead of the lens: the cowl must not shadow its own beam
	_head.spot_range = HEAD_RANGE; _head.spot_angle = 28.0; _head.spot_angle_attenuation = 1.2; _head.light_energy = 12.0
	_head.light_color = Color(1.0, 0.94, 0.82); _head.shadow_enabled = true; _head.shadow_bias = 0.08; _head.light_specular = 0.3; _head.visible = false
	_tail = OmniLight3D.new(); _tail.name = "Taillight"; add_child(_tail); _tail.position = Vector3(0.0, 0.70, 2.25)
	_tail.omni_range = 3.0; _tail.light_energy = 0.25; _tail.light_color = Color(1.0, 0.08, 0.04); _tail.visible = false
	_tail.light_cull_mask = 0xFFFFF & ~ROOST_LAYER
	_build_spray()
	add_to_group("vehicles")

func _player(path: String, loop: bool) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new(); add_child(a); a.unit_size = 7.0; a.max_distance = 320.0; a.bus = "Master"
	a.attenuation_filter_cutoff_hz = 9000.0; a.attenuation_filter_db = -12.0
	if path != "" and ResourceLoader.exists(path):
		var st := load(path) as AudioStream
		if st is AudioStreamOggVorbis and loop: (st as AudioStreamOggVorbis).loop = true
		a.stream = st
	return a

# ------------------------------------------------------------------ model (graybox, TLD palette)
func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; return m
func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = m
	mi.position = pos; mi.rotation = rot; parent.add_child(mi); return mi
const GLB := "res://assets/vehicles/snowmobile.glb"   # tools/blender/gen_snowmobile.py
const BARS_PIVOT := Vector3(0.56, 1.08, 0.0)          # model space (Blender x forward -> Godot +X; the model is turned to face -Z)
const BARS_AXIS := Vector3(-0.447, 0.894, 0.0)
var _bars: Node3D
var _lamp_mat: StandardMaterial3D
var _bars_ang := 0.0

func _build_model() -> void:
	if ResourceLoader.exists(GLB) and _load_model(): return
	_build_graybox()

## W20e: the generated mountain sled. Slots: snowmobile_Body (baked), _Glass, _Bars (steers on its column), _Lamp.
func _load_model() -> bool:
	var ps := load(GLB) as PackedScene
	if ps == null: return false
	var model := ps.instantiate() as Node3D
	var body := Node3D.new(); body.name = "Body"; add_child(body); body.position.y = 0.06
	body.add_child(model); model.rotation.y = PI * 0.5; body.position.y = 0.11   # skis on the snow surface, not in it
	_lamp_mat = StandardMaterial3D.new(); _lamp_mat.albedo_color = Color(0.85, 0.84, 0.78); _lamp_mat.roughness = 0.2
	_lamp_mat.emission_enabled = true; _lamp_mat.emission = Color(1.0, 0.93, 0.80); _lamp_mat.emission_energy_multiplier = 0.0
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.03, 0.03, 0.033); dark.roughness = 0.6; dark.metallic_specular = 0.4
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 300.0
		if mi.name.ends_with("Lamp"): mi.material_override = _lamp_mat
		elif mi.name.ends_with("Glass"):   # a tinted, see-through shield (the kit's car glass is near-opaque grime)
			var g := StandardMaterial3D.new(); g.albedo_color = Color(0.14, 0.16, 0.18, 0.26); g.roughness = 0.05; g.metallic_specular = 0.9
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; g.cull_mode = BaseMaterial3D.CULL_DISABLED; mi.material_override = g
		elif mi.name.ends_with("Bars"):
			mi.material_override = dark
			_bars = Node3D.new(); _bars.name = "BarsPivot"; model.add_child(_bars); _bars.position = BARS_PIVOT
			mi.reparent(_bars, false); mi.position = -BARS_PIVOT
			_add_mitts()
		else:
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, VehicleKit._mat_for("snowmobile", mi.mesh.surface_get_material(i)))
	return true

## W25 S10: a grip's world frame for the rider's hands: origin on the grip centre, x along the bar outward,
## y up, z toward the rider (follows the steering column).
func grip_world(side: float) -> Transform3D:
	var o := Vector3(0.50, 1.235, 0.36 * side) - BARS_PIVOT
	if _bars == null: return global_transform * Transform3D(Basis.IDENTITY, Vector3(0.36 * side, 1.05, -0.55))
	var gb := _bars.global_transform
	var out := (gb.basis * Vector3(0, 0, side)).normalized()
	var fwd := (gb.basis * Vector3(1, 0, 0)).normalized()
	var up := out.cross(fwd).normalized() * side
	if up.dot(global_basis.y) < 0.0: up = -up
	var back := out.cross(up).normalized()
	if back.dot(fwd) > 0.0: back = -back
	return Transform3D(Basis(out, up, back), gb * o)

## The rider's mitts on the grips (the first-person hands rig is not posed for bars yet): shown only while seated.
var _mitts: Array[MeshInstance3D] = []
func _add_mitts() -> void:
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.11, 0.09, 0.075); m.roughness = 0.95
	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new(); var c := CapsuleMesh.new(); c.radius = 0.05; c.height = 0.17; c.radial_segments = 10; c.rings = 3
		mi.mesh = c; mi.material_override = m; _bars.add_child(mi)
		mi.position = Vector3(0.50, 1.235, 0.36 * side) - BARS_PIVOT; mi.rotation.x = PI * 0.5
		var thumb := MeshInstance3D.new(); var tc := CapsuleMesh.new(); tc.radius = 0.022; tc.height = 0.08; thumb.mesh = tc; thumb.material_override = m
		mi.add_child(thumb); thumb.position = Vector3(0.035, 0.02 * side, 0.03); thumb.rotation.z = 0.9
		mi.visible = false; _mitts.append(mi)

func _build_graybox() -> void:
	var body := Node3D.new(); body.name = "Body"; add_child(body); body.position.y = 0.14   # skis ride on the snow, not in it
	var red := _mat(Color(0.42, 0.10, 0.08), 0.7)        # faded utility red
	var black := _mat(Color(0.05, 0.05, 0.055), 0.9)
	var steel := _mat(Color(0.30, 0.31, 0.32), 0.5, 0.6)
	var seat := _mat(Color(0.09, 0.08, 0.075), 0.95)
	_box(body, Vector3(1.05, 0.42, 1.25), Vector3(0, 0.62, -0.75), red, Vector3(-0.22, 0, 0))   # hood / cowl
	_box(body, Vector3(1.05, 0.30, 1.9), Vector3(0, 0.50, 0.45), red)                          # tunnel
	_box(body, Vector3(0.55, 0.22, 1.10), Vector3(0, 0.76, 0.45), seat)                        # seat
	_box(body, Vector3(0.48, 0.30, 0.95), Vector3(0, 0.32, 0.55), black)                       # track
	var ws := _mat(Color(0.30, 0.34, 0.38, 0.35), 0.15); ws.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(body, Vector3(0.70, 0.22, 0.02), Vector3(0, 0.93, -0.50), ws, Vector3(-0.65, 0, 0))   # windshield
	_box(body, Vector3(0.70, 0.04, 0.04), Vector3(0, 1.02, -0.18), steel)                      # handlebar
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.12, 0.05, 1.45), Vector3(sx * 0.48, 0.05, -0.80), steel)           # skis
		_box(body, Vector3(0.12, 0.05, 0.30), Vector3(sx * 0.48, 0.13, -1.55), steel, Vector3(0.55, 0, 0))
		_box(body, Vector3(0.05, 0.40, 0.06), Vector3(sx * 0.42, 0.28, -0.75), steel)           # spindles
	var lamp := _mat(Color(0.9, 0.85, 0.7), 0.3); lamp.emission_enabled = true; lamp.emission = Color(1, .9, .7); lamp.emission_energy_multiplier = 0.0
	var head := _box(body, Vector3(0.24, 0.10, 0.04), Vector3(0, 0.60, -1.36), lamp, Vector3(-0.22, 0, 0)); head.name = "Headlamp"
	_lamp_mat = lamp
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false): mi.visibility_range_end = 400.0

# ------------------------------------------------------------------ riding
func can_mount(p: Node3D) -> bool:
	var d := p.global_position - global_position
	return rider == null and not locked() and Vector2(d.x, d.z).length() < 2.4 and absf(d.y) < 2.6
func locked() -> bool:
	return world != null and float(world.clock.total_game_s) < locked_until_s
func near(p: Node3D) -> bool:
	var d := p.global_position - global_position
	return rider == null and Vector2(d.x, d.z).length() < 2.6 and absf(d.y) < 2.6
func mount(p: Node3D) -> void:
	if rider != null: return
	rider = p; p.set("riding", self)
	for mi in _mitts: mi.visible = false   # W25 S10: the viewmodel's own hands and arms hold the bars
	_seat_rider(0.0)
func dismount() -> void:
	if rider == null: return
	var p := rider; rider = null; p.set("riding", null)
	if "cam_roll" in p: p.set("cam_roll", 0.0)
	for mi in _mitts: mi.visible = false
	var side := global_transform.basis.x.normalized()
	var spot := global_position + side * 1.3
	if world.forest != null:
		var q: Vector2 = world.forest.resolve_trunks(spot.x, spot.z, 0.4); spot.x = q.x; spot.z = q.y
	if p.has_method("place"): p.call("place", spot.x, spot.z)
	var g: Vector3 = world._ground(spot.x, spot.z)
	p.position = Vector3(spot.x, g.y + float(p.get("eye_h")), spot.z)
	speed = 0.0   # W20e: getting off leaves the engine as it was - a running, lit sled is a beacon

func _seat_rider(dyaw: float) -> void:
	if rider == null: return
	rider.set("yaw", float(rider.get("yaw")) + dyaw)
	rider.position = to_global(SEAT_EYE - Vector3(0.0, _comp * 0.7, 0.0))

# ------------------------------------------------------------------ driving
func surface_max() -> float:
	var x := global_position.x; var z := global_position.z
	if world.road != null and world.road.is_near(x, z, 4.0): last_surface = "road"; return MAX_ROAD
	if world.ice != null and not is_nan(world.ice.ice_at(x, z)): last_surface = "ice"; return MAX_TRACK
	var tier: int = world.snow.tier_at(x, z) if world.snow != null else 2
	if world.snow != null and world.snow.is_trampled(x, z): last_surface = "track"; return MAX_TRACK
	if tier >= 4: last_surface = "deep"; return MAX_DEEP
	last_surface = "powder"; return MAX_POWDER

func _inputs() -> void:
	if sim_input:
		throttle = sim_throttle; steer_in = sim_steer; brake_in = sim_brake; return
	if rider == null or bool(rider.get("ui_open")):
		throttle = 0.0; steer_in = 0.0; brake_in = 0.0; return
	throttle = 1.0 if Input.is_key_pressed(KEY_W) else 0.0
	brake_in = 1.0 if Input.is_key_pressed(KEY_S) else 0.0
	steer_in = (1.0 if Input.is_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_key_pressed(KEY_D) else 0.0)

func _process(delta: float) -> void:
	if world == null: return
	var dt := minf(delta, 1.0 / 30.0)
	_inputs()
	if rider == null and not sim_input: throttle = 0.0; steer_in = 0.0
	if not engine_on or fuel_l <= 0.0: throttle = 0.0
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	# slope: grade along the heading from the ski tips to the track
	var gf: Vector3 = world._ground(global_position.x + fwd.x * LEN * 0.5, global_position.z + fwd.z * LEN * 0.5)
	var gr: Vector3 = world._ground(global_position.x - fwd.x * LEN * 0.5, global_position.z - fwd.z * LEN * 0.5)
	var grade := (gf.y - gr.y) / LEN * signf(speed if absf(speed) > 0.1 else 1.0)
	var vmax := surface_max() * clampf(1.0 - (grade - CLIMB_SOFT) / (CLIMB_MAX - CLIMB_SOFT), 0.0, 1.0) if grade > CLIMB_SOFT else surface_max()
	vmax *= lerpf(0.55, 1.0, condition / 100.0)
	# longitudinal: punchy off the line, fading toward the surface's top speed
	var fade := clampf(1.0 - 0.6 * maxf(speed, 0.0) / maxf(vmax, 0.1), 0.25, 1.0)
	if airborne:   # the track spins in the air: no drive, no brake bite, only air drag
		speed = move_toward(speed, 0.0, (0.25 + 0.004 * speed * speed) * dt)
	elif throttle > 0.0 and speed < vmax:
		speed = minf(vmax, speed + ACCEL * fade * throttle * dt * (1.0 if last_surface != "deep" else 0.5))
	elif brake_in > 0.0:
		speed = speed - BRAKE * dt if speed > 0.0 else maxf(-MAX_REVERSE, speed - 1.6 * dt * float(engine_on))
	else:
		speed = move_toward(speed, 0.0, (DRAG + DRAG_V2 * speed * speed) * dt)
	if not airborne:
		if speed > vmax: speed = move_toward(speed, vmax, (BRAKE * 0.6 if grade > CLIMB_SOFT else DRAG * 3.0) * dt)
		speed -= 9.8 * (gf.y - gr.y) / LEN * 0.35 * dt   # gravity along the slope (slides back off a wall it cannot climb)
	# steering: the bars ease in, the yaw rate follows (tight at low speed, wider when fast, none when stopped)
	_steer_s = move_toward(_steer_s, steer_in, (STEER_IN if absf(steer_in) > absf(_steer_s) else STEER_OUT) * dt)
	var v := absf(speed)
	var cap := lerpf(YAW_LOW, YAW_HIGH, clampf((v - 5.0) / 15.0, 0.0, 1.0))
	var grip: float = GRIP.get(last_surface, 7.0) if not airborne else 0.4   # in the air the skis hold nothing
	cap = minf(cap, OVERSTEER * grip / maxf(v, 0.1))   # full lock may rotate it a little past what the skis hold: a drift
	var want_yaw := _steer_s * minf(v / R_MIN, cap) * signf(speed if speed != 0.0 else 1.0)
	if airborne: want_yaw = _steer_s * 0.25   # body english only
	yaw_rate = move_toward(yaw_rate, want_yaw, 9.0 * dt)
	var dyaw := yaw_rate * dt
	heading += dyaw
	# the skis hold the travel to the new heading up to their grip; past it the sled slides and scrubs speed
	lat -= speed * dyaw                          # momentum keeps going the old way: outward (right of a left turn)
	var hold := minf(absf(lat), grip * dt)
	lat -= signf(lat) * hold
	lat = clampf(lat, -SLIP_MAX * absf(speed), SLIP_MAX * absf(speed))   # a slide, never a spin
	if absf(lat) > 0.05: speed = move_toward(speed, 0.0, absf(lat) * 0.6 * dt)   # sliding sideways bleeds speed
	lat = move_toward(lat, 0.0, (2.0 + absf(lat)) * dt) if absf(speed) < 1.0 else lat
	# lean into the turn with the lateral acceleration actually held (+ a little extra while the bars are hard over)
	var a_lat := clampf(speed * yaw_rate, -grip, grip)
	var lean_want := clampf(a_lat / 9.8 * 0.55 + _steer_s * 0.06 * clampf(v / 6.0, 0.0, 1.0), -LEAN_MAX, LEAN_MAX) if not airborne else _steer_s * 0.08
	lean = lerpf(lean, lean_want, clampf(dt * 6.0, 0.0, 1.0))
	# move + collide
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var step := (fwd * speed - right * lat) * dt
	var p := global_position + step
	var hit := false
	if world.forest != null:
		var q: Vector2 = world.forest.resolve_trunks(p.x, p.z, RADIUS)
		if Vector2(q.x - p.x, q.y - p.z).length() > 0.02: hit = true; last_hit = "tree/obstacle"
		p.x = q.x; p.z = q.y
	for cb in world.colliders:
		if cb == null or not cb.has_method("resolve"): continue
		var q2: Vector2 = cb.resolve(p.x, p.z, RADIUS)
		if Vector2(q2.x - p.x, q2.y - p.z).length() > 0.02: hit = true; last_hit = String(cb.name)
		p.x = q2.x; p.z = q2.y
	p.x = clampf(p.x, -940.0, 940.0); p.z = clampf(p.z, -940.0, 940.0)
	if hit: _impact()
	_run_over(p, fwd)
	distance_m += Vector2(p.x - global_position.x, p.z - global_position.z).length()
	global_position = p
	_settle(dt)
	# fuel: distance under load plus idle burn on the game clock
	if engine_on:
		fuel_l = maxf(0.0, fuel_l - Vector2(step.x, step.z).length() / 1000.0 * L_PER_KM * lerpf(0.7, 1.4, throttle) - IDLE_L_PER_REAL_MIN * dt / 60.0)
		if fuel_l <= 0.0:
			stop_engine()
			if rider != null: world._say("The engine coughs and dies. Out of fuel.")
		if world.snow != null and not airborne: world.snow.trample(p.x, p.z, 0.6)
		_noise_t -= dt
		if _noise_t <= 0.0 and world.noise_bus != null:
			_noise_t = 0.5; world.noise_bus.emit_noise(global_position, lerpf(NOISE_IDLE, NOISE_FULL, maxf(throttle, absf(speed) / MAX_ROAD)), self)
	_seat_rider(dyaw)
	if rider != null and "cam_roll" in rider: rider.set("cam_roll", -(_roll - lean) * CAM_LEAN)
	_update_spray(grip)
	_engine(dt)
	if _bars != null:
		_bars_ang = lerpf(_bars_ang, steer_in * 0.42, clampf(dt * 8.0, 0.0, 1.0))
		_bars.basis = Basis(BARS_AXIS, _bars_ang)

func _impact() -> void:
	var v := absf(speed)
	if v > CRASH_SPEED:
		crashes += 1
		condition = maxf(0.0, condition - (v - CRASH_SPEED) * 6.0)
		if rider != null:
			var p := rider
			if p.has_method("hurt"): p.call("hurt", (v - CRASH_SPEED) * 5.0, "Thrown from a snowmobile")
			world._say("Thrown from the sled.")
			dismount()
	speed = 0.0 if v > 2.0 else speed * 0.3
	lat = 0.0; yaw_rate *= 0.3

## Infected in the path: hit hard at speed (they go down, the sled takes it and slows); slow, they can drag you
## off - the zombie's own attack handles that, the rider is the player.
func _run_over(p: Vector3, fwd: Vector3) -> void:
	if absf(speed) < 3.0 or world.zombies.is_empty(): return
	var nose := Vector2(p.x + fwd.x * 1.2, p.z + fwd.z * 1.2)
	for z in world.zombies:
		if z == null or not is_instance_valid(z) or not z.visible or (z.has_method("is_dead") and z.is_dead()): continue
		var zp: Vector3 = (z as Node3D).global_position
		if Vector2(zp.x, zp.z).distance_to(nose) < 1.0 and z.has_method("hit"):
			z.hit(absf(speed) * 9.0, global_position)
			condition = maxf(0.0, condition - absf(speed) * 0.8)
			speed *= 0.6

## Hull height and tilt follow the ground under the ski tips and track corners (smoothed).
## W25 S10 (Troy: "stuck to the ground over hills and jumps"): the hull has its own height and vertical speed. On the
## snow it rides the ground (the four contact points) and carries the ground's vertical speed; when the ground falls
## away faster than gravity can pull the sled down (a crest, a lip, a road bank at speed) it leaves it and flies a
## ballistic arc - nose easing toward the flight path (throttle lifts it, brake drops it), steering only body english -
## and lands: the suspension soaks a soft landing, a hard or nose-first one damages the sled, hurts or throws the rider.
const G := 9.8
const LAUNCH_K := 0.85         # the suspension soaks a little of the ground's lift at a crest
const TAKEOFF_G := 1.3         # the ground must fall away faster than this many g (keeps it planted on small bumps)
const LAND_HARD := 6.5         # m/s relative impact: damage begins
const LAND_HURT := 8.5         # the rider is hurt
const LAND_THROW := 11.0       # the rider is thrown
var airborne := false
var vy := 0.0                  # hull vertical speed, m/s
var air_time := 0.0
var last_air_s := 0.0          # last flight's duration / height / impact (tests, HUD)
var last_air_h := 0.0
var last_impact := 0.0
var landings_hard := 0
var flights := 0
var _hull_y := NAN
var _g_prev := NAN
var _vg := 0.0
var _air_top := 0.0
var _comp := 0.0               # suspension compression after a landing (m), lowers the body and the rider
func _settle(dt: float) -> void:
	var b := Basis(Vector3.UP, heading)
	var pts: Array[float] = []
	for o: Vector2 in [Vector2(-HALF_W, -LEN * 0.5), Vector2(HALF_W, -LEN * 0.5), Vector2(-HALF_W, LEN * 0.45), Vector2(HALF_W, LEN * 0.45)]:
		var w3: Vector3 = global_position + b * Vector3(o.x, 0, o.y)
		pts.append(float(world._ground(w3.x, w3.z).y))
	var front := (pts[0] + pts[1]) * 0.5; var back := (pts[2] + pts[3]) * 0.5
	var left := (pts[0] + pts[2]) * 0.5; var right := (pts[1] + pts[3]) * 0.5
	var tp := atan2(front - back, LEN * 0.95); var tr := atan2(left - right, HALF_W * 2.0)
	var g := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	if dt <= 0.0 or is_nan(_hull_y) or (not airborne and absf(g - _g_prev) > 2.5):   # placed / teleported: no fake fall
		_hull_y = g; _g_prev = g; vy = 0.0; _vg = 0.0; airborne = false
		_pitch = tp; _roll = tr
	else:
		var vg_raw := (g - _g_prev) / dt
		_g_prev = g
		_vg = lerpf(_vg, vg_raw, clampf(dt * 18.0, 0.0, 1.0))
		if airborne:
			vy -= G * dt
			_hull_y += vy * dt
			air_time += dt
			_air_top = maxf(_air_top, _hull_y - g)
			# the nose follows the flight path, slowly; throttle (track inertia) lifts it, the brake drops it
			var path := atan2(vy, maxf(absf(speed), 1.0))
			var want := path * 0.75 + 0.18 * throttle - 0.22 * brake_in
			_pitch = lerpf(_pitch, want, clampf(dt * 1.8, 0.0, 1.0))
			_roll = lerpf(_roll, 0.0, clampf(dt * 1.0, 0.0, 1.0))
			if _hull_y <= g:
				_land(_vg - vy, absf(angle_difference(_pitch, tp)))
				_hull_y = g; vy = _vg; airborne = false   # back on the snow: it moves with the ground again
		else:
			# leave the ground when it falls away faster than TAKEOFF_G (a crest / lip at speed); vy = the lift it had
			var a_g := (_vg - vy) / dt
			if absf(speed) > 7.0 and a_g < -G * TAKEOFF_G:
				airborne = true; air_time = 0.0; _air_top = 0.0; flights += 1
				vy = vy * LAUNCH_K if vy > 0.0 else vy
				_hull_y += vy * dt
			else:
				vy = _vg
				_hull_y = g
			var k := clampf(dt * 10.0, 0.0, 1.0)
			_pitch = lerpf(_pitch, tp, k); _roll = lerpf(_roll, tr, k)
	_comp = move_toward(_comp, 0.0, (0.9 + _comp * 6.0) * maxf(dt, 0.0))
	global_position.y = _hull_y
	global_basis = Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.FORWARD, _roll - lean)
	var body := get_node_or_null("Body") as Node3D
	if body != null:
		if not body.has_meta("y0"): body.set_meta("y0", body.position.y)
		body.position.y = float(body.get_meta("y0")) - _comp

## Touchdown: `impact` = how fast the ground came up to meet the hull (m/s), `misalign` = pitch error (rad).
func _land(impact: float, misalign: float) -> void:
	last_air_s = air_time; last_air_h = _air_top; last_impact = impact
	var hard := impact + misalign * 6.0     # landing nose- or tail-first is worse than flat on the down-slope
	_comp = clampf(impact * 0.035, 0.03, 0.22)
	speed *= 1.0 - clampf((hard - 3.0) * 0.03, 0.0, 0.35)
	if world != null and world.noise_bus != null and impact > 2.5:
		world.noise_bus.emit_noise(global_position, 40.0 + impact * 8.0, self)
	if hard < LAND_HARD: return
	landings_hard += 1
	condition = maxf(0.0, condition - (hard - LAND_HARD) * 4.0)
	if rider == null: return
	if hard >= LAND_HURT and rider.has_method("hurt"):
		rider.call("hurt", (hard - LAND_HURT) * 4.0, "Thrown from a snowmobile")
	if hard >= LAND_THROW:
		crashes += 1
		world._say("Thrown off on landing.")
		dismount()
	elif hard >= LAND_HURT:
		world._say("A bone-jarring landing.")

# ------------------------------------------------------------------ snow roost
## The track paddles throw snow up and back: a dense fine spray right off the track and a soft powder plume that hangs
## behind (world-space particles: the sled drives out of its own cloud). Strength follows speed, throttle, a slide and
## the surface (deep powder most, packed road little, ice almost none).
static var _soft_tex: GradientTexture2D
static func _soft() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_soft_tex = GradientTexture2D.new(); _soft_tex.gradient = g; _soft_tex.width = 64; _soft_tex.height = 64
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL; _soft_tex.fill_from = Vector2(0.5, 0.5); _soft_tex.fill_to = Vector2(1.0, 0.5)
	return _soft_tex

func _roost(nm: String, amount: int, life: float, size: Vector2, alpha: float, spread: float, grow: float) -> GPUParticles3D:
	var pr := GPUParticles3D.new(); pr.name = nm
	pr.amount = amount; pr.lifetime = life; pr.local_coords = false; pr.emitting = false
	pr.position = Vector3(0.0, 0.22, 1.55)   # under the rear of the tunnel (the sled faces -Z)
	pr.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 12, 24))
	pr.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	pr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pr.layers = ROOST_LAYER   # the red taillight skips it (a pink cloud in daylight); sun / sky / headlight still light it
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(0.28, 0.05, 0.1)
	pm.direction = Vector3(0.0, 0.55, 1.0); pm.spread = spread
	pm.initial_velocity_min = 2.0; pm.initial_velocity_max = 5.0
	pm.inherit_velocity_ratio = 1.0
	pm.gravity = Vector3(0, -5.5, 0); pm.damping_min = 1.5; pm.damping_max = 3.5
	pm.scale_min = size.x; pm.scale_max = size.y
	var sc := Curve.new(); sc.add_point(Vector2(0, 0.35)); sc.add_point(Vector2(1, grow))
	var st := CurveTexture.new(); st.curve = sc; pm.scale_curve = st
	var ramp := Gradient.new(); ramp.set_color(0, Color(1, 1, 1, alpha)); ramp.set_color(1, Color(1, 1, 1, 0))
	var rt := GradientTexture1D.new(); rt.gradient = ramp; pm.color_ramp = rt
	pr.process_material = pm
	var q := QuadMesh.new(); q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true; m.albedo_color = Color(0.98, 0.99, 1.0); m.albedo_texture = _soft()
	m.roughness = 1.0; m.metallic_specular = 0.0; m.disable_receive_shadows = true
	q.material = m; pr.draw_pass_1 = q
	add_child(pr)
	return pr

func _build_spray() -> void:
	_spray = _roost("RoostSpray", 140, 0.7, Vector2(0.18, 0.34), 0.85, 16.0, 1.6)
	_plume = _roost("RoostPlume", 72, 1.4, Vector2(0.45, 0.85), 0.42, 30.0, 2.3)
	(_plume.process_material as ParticleProcessMaterial).gravity = Vector3(0, -0.6, 0)

const ROOST_LAYER := 1 << 13
const ROOST := {"deep": 1.0, "powder": 0.9, "track": 0.6, "road": 0.4, "ice": 0.08}
var roost := 0.0                 # 0..1 current spray strength (tests / audio)
func _update_spray(grip: float) -> void:
	if _spray == null: return
	var v := absf(speed)
	var drive_k := clampf(v / 14.0, 0.0, 1.0) * lerpf(0.55, 1.0, throttle) + throttle * 0.25 * clampf(1.0 - v / 6.0, 0.0, 1.0)
	var slide_k := clampf(absf(lat) / 3.0, 0.0, 1.0) * 0.6
	roost = clampf((drive_k + slide_k) * float(ROOST.get(last_surface, 0.7)), 0.0, 1.0) if engine_on and v > 0.8 and not airborne else 0.0
	for pr: GPUParticles3D in [_spray, _plume]:
		pr.emitting = roost > 0.03
		pr.amount_ratio = clampf(roost if pr == _spray else pow(roost, 1.6), 0.05, 1.0)
		var pm := pr.process_material as ParticleProcessMaterial
		# the paddles throw snow back at about track speed: near-still in the world, kicked up and out
		pm.initial_velocity_min = 1.5 + v * 0.55; pm.initial_velocity_max = 3.0 + v * 0.85
	(_spray.process_material as ParticleProcessMaterial).direction = Vector3(-signf(lat) * 0.35 * slide_k, 0.6, 1.0)

# ------------------------------------------------------------------ engine: start / stop, sound, lights
## Chance one pull catches: a warm engine always does; cold, low and worn engines need several (each attempt is loud).
func start_chance() -> float:
	if _warm_s > 0.0: return 1.0
	var air: float = float(world.call("air_c")) if world != null and world.has_method("air_c") else -10.0
	return clampf(0.80 + air * 0.018, 0.30, 0.95) * lerpf(0.55, 1.0, condition / 100.0)

## F while seated, or the prompt beside it. Returns false if nothing happened (already starting / no fuel).
func toggle_engine() -> bool:
	if engine_on: stop_engine(); return true
	return try_start()

func try_start() -> bool:
	if _start_t >= 0.0 or engine_on: return false
	if fuel_l <= 0.0:
		world._say("Nothing. The tank is dry."); return false
	if condition <= 0.0:
		world._say("The engine is wrecked."); return false
	_start_ok = _rng.randf() < start_chance()
	_start_t = 0.0
	_shot.stream = load(START) if _start_ok and ResourceLoader.exists(START) else (load(SPUTTER) if ResourceLoader.exists(SPUTTER) else null)
	_shot.volume_db = ENGINE_DB_IDLE + 2.0; _shot.pitch_scale = 1.0
	if _shot.stream != null: _shot.play()
	if world.noise_bus != null: world.noise_bus.emit_noise(global_position, 70.0, self)   # the pull and the bark carry
	return true

func stop_engine() -> void:
	if not engine_on: return
	engine_on = false; _start_t = -1.0; _warm_s = 600.0
	if _shot.playing: _shot.stop()

func _engine(dt: float) -> void:
	if _start_t >= 0.0:
		_start_t += dt
		if _start_ok and _start_t >= START_CATCH_S and not engine_on:
			engine_on = true; _vol = 0.0
		if not _start_ok and _start_t >= 0.9:
			_start_t = -1.0
			if rider != null: world._say("It coughs and won't catch. Try again." if _rng.randf() < 0.7 else "It sputters and dies. Cold.")
		elif _start_ok and _start_t > 0.3 and (not _shot.playing or throttle > 0.0 or absf(speed) > 0.3):
			# W20f: one engine voice. The warm-up clip plays only while the sled sits; any throttle / movement cuts it
			# and the running loop takes over at once.
			if _shot.playing: _shot.stop()
			_start_t = -1.0
	if engine_on: _warm_s = 600.0
	else: _warm_s = maxf(0.0, _warm_s - dt)
	# revs: idle -> throttle, plus road load; rise faster than they fall
	var want := 0.0
	if engine_on: want = clampf(throttle * (0.95 if airborne else 0.65) + absf(speed) / MAX_ROAD * 0.40, 0.0, 1.0)   # unloaded in the air: it screams
	_rpm = move_toward(_rpm, want, dt * (1.6 if want > _rpm else 0.9))
	var vol_target := 1.0 if engine_on else 0.0
	_vol = move_toward(_vol, vol_target, dt * (0.6 if engine_on else 1.8))
	var settling := _start_t >= 0.0 and _start_ok
	if settling: _vol = 1.0   # the loop is silent under the warm-up clip, then full at once (no overlap, no fade gap)
	var idle_k := 0.0 if settling else _vol
	# W20f (Troy): quieter overall, revs stay close to the recorded pitch (1.0 -> 1.15, louder rather than higher),
	# and the engine ducks under any radio the player is hearing so the walkie always comes through.
	var duck := _duck(dt)
	_loop(_idle_lo, idle_k, lerpf(ENGINE_DB_IDLE, ENGINE_DB_FULL, _rpm) + duck, lerpf(1.0, PITCH_MAX, _rpm) * (lerpf(0.82, 1.0, _vol) if not engine_on else 1.0))
	if _shot.playing: _shot.volume_db = ENGINE_DB_IDLE + 2.0 + duck
	# lights follow the engine (alternator); the rider can kill the headlight to sneak
	var lit := engine_on and headlight_on
	_head.visible = lit; _tail.visible = engine_on
	if _lamp_mat != null: _lamp_mat.emission_energy_multiplier = 3.0 if lit else 0.0
	if lit: _light_lure(dt)

func _loop(a: AudioStreamPlayer3D, k: float, db: float, pitch: float) -> void:
	if a.stream == null: return
	if k <= 0.001:
		if a.playing: a.stop()
		return
	if not a.playing: a.play(_rng.randf() * 10.0)
	a.volume_db = db + linear_to_db(maxf(k, 0.0001)); a.pitch_scale = maxf(pitch, 0.05)

## A headlight at night is a lure like any lamp or torch (NoiseBus.emit_light): what the beam lights, and the lamp.
func _light_lure(dt: float) -> void:
	_lure_t -= dt
	if _lure_t > 0.0 or world.noise_bus == null: return
	_lure_t = 0.5
	var night: float = world.sky_rig.gameplay_night_factor if world.get("sky_rig") != null else 1.0
	if night < 0.3: return
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	world.noise_bus.emit_light(global_position + fwd * HEAD_RANGE * 0.55, HEAD_RANGE * 0.8, self)
	world.noise_bus.emit_light(global_position, 30.0, self)

func to_dict() -> Dictionary:
	return {"x": global_position.x, "z": global_position.z, "heading": heading, "fuel": fuel_l, "condition": condition,
		"owner": owner_note, "locked_until": locked_until_s, "cargo": cargo, "note_read": note_read, "headlight": headlight_on}
func restore(d: Dictionary) -> void:
	condition = float(d.get("condition", 100)); owner_note = String(d.get("owner", "")); locked_until_s = float(d.get("locked_until", 0.0))
	cargo = (d.get("cargo", {}) as Dictionary).duplicate(); note_read = bool(d.get("note_read", false)); headlight_on = bool(d.get("headlight", true))
	for k: String in cargo.keys(): cargo[k] = int(cargo[k])
