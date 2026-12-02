class_name Snowmobile
extends Node3D
## W20 V0: a worn utility snowmobile (graybox). Custom kinematic controller on Terrain3D - not VehicleBody3D (wheel
## physics fights a tracked sled on a heightfield). Design: claude/w20-snowmobile-fuel-plan-2026-11-18.md.
## W25 S8 (Troy: "feels like a semi truck"): a light, quick mountain sled. Roads 20 m/s (72 km/h), packed 16, powder 13,
## deep drifts 6 (can bog). Steering is a yaw rate that eases in (~0.2 s), tight at low speed (3.2 m min radius), and
## the skis' grip caps the lateral force per surface, so a hard turn at speed slides (more on ice) and scrubs speed.
## The sled leans into turns (the rider's view leans half as much) and the track throws a snow roost behind it.
const MAX_ROAD := 26.0            # W25 S13 (Troy: "a bit higher"): ~94 km/h on the ploughed road
const MAX_TRACK := 21.0
const MAX_POWDER := 16.0
const MAX_DEEP := 7.5
const MAX_REVERSE := 3.0
const ACCEL := 7.0               # m/s^2 from a standstill, fading toward the surface's top speed
const BRAKE := 9.0
const DRAG := 1.4                # coasting decel, m/s^2 (track and ski drag in snow) + DRAG_V2 * v^2
const DRAG_V2 := 0.012
const R_MIN := 3.2               # tightest turn (m) at walking pace
const YAW_LOW := 1.9             # rad/s yaw cap at 5 m/s ...
const YAW_HIGH := 0.95           # ... and at 20 m/s (R 21 m before the skis let go)
const STEER_IN := 5.0            # steering eases in / out (1/s): keys are on/off, a sled's bars are not
const STEER_OUT := 7.0
const GRIP := {"road": 12.0, "track": 11.0, "powder": 10.0, "deep": 8.0, "ice": 2.2}   # lateral m/s^2 the skis hold (carving skis + a leaning rider: ~1 g on packed snow)
const OVERSTEER := 1.5          # yaw past the grip-limited turn rate at full lock (the rest is slide)
const SLIP_MAX := 0.3            # sideways : forward speed cap (~17 deg drift)
## W25 S12 (Troy: "on ice it should be much more slippery, carry momentum when stopping"): glare lake ice
const ICE_ACCEL := 0.45          # drive: the track spins
const ICE_BRAKE := 0.25          # the brake locks the track and it skates on
const ICE_DRAG := 0.3            # coasting: little to slow it
const ICE_YAW := 0.7             # the ski keels barely bite
const ICE_SPIN_BASE := 0.5      # rad/s the bars alone turn it on ice (at speed)
const ICE_SPIN_POWER := 2.3     # rad/s more with the throttle pinned (the track kicks the tail round)
const ICE_SPIN_MAX := 3.2       # rad/s: a full 360 in ~2 s
const ICE_SLIP_MAX := 0.9        # it slides wide (up to ~40 deg) and keeps sliding as it stops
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
var sim_preload := 0.0
var preload_in := 0.0
signal landed(hard: float)   # W25 S11: thump + snow puff            # W25 S11: Space - load the suspension, let go at the lip to pop higher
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
	if "fov_kick" in p: p.set("fov_kick", 0.0)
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
	if world.road != null and world.road.is_service_road(x,z): last_surface="track";return MAX_TRACK
	if world.ice != null and not is_nan(world.ice.ice_at(x, z)): last_surface = "ice"; return MAX_TRACK
	var tier: int = world.snow.tier_at(x, z) if world.snow != null else 2
	if world.snow != null and world.snow.is_trampled(x, z): last_surface = "track"; return MAX_TRACK
	if tier >= 4: last_surface = "deep"; return MAX_DEEP
	last_surface = "powder"; return MAX_POWDER

func _inputs() -> void:
	if sim_input:
		throttle = sim_throttle; steer_in = sim_steer; brake_in = sim_brake; preload_in = sim_preload; return
	if rider == null or bool(rider.get("ui_open")):
		suspend_controls(); return
	throttle = 1.0 if Input.is_key_pressed(KEY_W) else 0.0
	brake_in = 1.0 if Input.is_key_pressed(KEY_S) else 0.0
	preload_in = 1.0 if Input.is_key_pressed(KEY_SPACE) else 0.0
	steer_in = (1.0 if Input.is_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_key_pressed(KEY_D) else 0.0)

## Modal screens must not release a stored suspension jump when play resumes.
func suspend_controls() -> void:
	throttle = 0.0
	steer_in = 0.0
	brake_in = 0.0
	preload_in = 0.0
	_preload_t = 0.0

func _process(delta: float) -> void:
	if world == null: return
	var dt := minf(delta, 1.0 / 30.0)
	_inputs()
	if rider == null and not sim_input: throttle = 0.0; steer_in = 0.0
	if not engine_on or fuel_l <= 0.0: throttle = 0.0
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	# slope: grade along the heading from the ski tips to the track
	var gf := Vector3(0, _gnd(global_position.x + fwd.x * LEN * 0.5, global_position.z + fwd.z * LEN * 0.5), 0)
	var gr := Vector3(0, _gnd(global_position.x - fwd.x * LEN * 0.5, global_position.z - fwd.z * LEN * 0.5), 0)
	var grade := (gf.y - gr.y) / LEN * signf(speed if absf(speed) > 0.1 else 1.0)
	var vmax := surface_max() * clampf(1.0 - (grade - CLIMB_SOFT) / (CLIMB_MAX - CLIMB_SOFT), 0.0, 1.0) if grade > CLIMB_SOFT else surface_max()
	vmax *= lerpf(0.55, 1.0, condition / 100.0)
	# longitudinal: punchy off the line, fading toward the surface's top speed
	var fade := clampf(1.0 - 0.6 * maxf(speed, 0.0) / maxf(vmax, 0.1), 0.25, 1.0)
	var on_ice := last_surface == "ice" and not airborne
	if on_ice: fade *= ICE_ACCEL                    # the track spins on glare ice
	if airborne:   # the track spins in the air: no drive, no brake bite, only air drag
		speed = move_toward(speed, 0.0, (0.25 + 0.004 * speed * speed) * dt)
	elif throttle > 0.0 and speed < vmax:
		speed = minf(vmax, speed + ACCEL * fade * throttle * dt * (1.0 if last_surface != "deep" else 0.5))
	elif brake_in > 0.0:
		if speed > 0.0: speed -= BRAKE * (ICE_BRAKE if on_ice else 1.0) * dt
		elif speed < -MAX_REVERSE: speed = move_toward(speed, 0.0, BRAKE * (ICE_BRAKE if on_ice else 1.0) * dt)   # spun round, skating backwards
		else: speed = maxf(-MAX_REVERSE, speed - 1.6 * dt * float(engine_on))
	else:
		speed = move_toward(speed, 0.0, (DRAG + DRAG_V2 * speed * speed) * (ICE_DRAG if on_ice else 1.0) * dt)
	if not airborne:
		if speed > vmax: speed = move_toward(speed, vmax, (BRAKE * 0.6 if grade > CLIMB_SOFT else DRAG * 3.0) * dt)
		speed -= 9.8 * (gf.y - gr.y) / LEN * 0.35 * dt   # gravity along the slope (slides back off a wall it cannot climb)
	# steering: the bars ease in, the yaw rate follows (tight at low speed, wider when fast, none when stopped)
	_steer_s = move_toward(_steer_s, steer_in, (STEER_IN if absf(steer_in) > absf(_steer_s) else STEER_OUT) * dt)
	var v := absf(speed)
	var cap := lerpf(YAW_LOW, YAW_HIGH, clampf((v - 5.0) / 15.0, 0.0, 1.0))
	var grip: float = GRIP.get(last_surface, 7.0) if not airborne else 0.4   # in the air the skis hold nothing
	if not on_ice: cap = minf(cap, OVERSTEER * grip / maxf(v, 0.1))   # full lock may rotate it a little past what the skis hold: a drift
	var want_yaw := _steer_s * minf(v / R_MIN, cap) * signf(speed if speed != 0.0 else 1.0)
	if airborne: want_yaw = _steer_s * 0.25   # body english only
	elif on_ice:
		# W25 S13 (Troy: "not so locked - full throttle hard turn, spin it round like real life"): on glare ice the
		# skis barely bite but nothing holds the sled straight either. Steering yaws it (less than on snow) and the
		# track, driven while turned, kicks the tail out: a power spin. The travel lags (the slide), so you rotate
		# freely and then power out along the new heading.
		var spin := ICE_SPIN_BASE + ICE_SPIN_POWER * throttle
		want_yaw = _steer_s * minf(v / R_MIN * ICE_YAW + spin * clampf(v / 4.0, 0.0, 1.0), ICE_SPIN_MAX) * (signf(speed) if absf(speed) > 0.5 else 1.0)
	var yaw_acc := 9.0
	if on_ice: yaw_acc = 6.0 if absf(want_yaw) > absf(yaw_rate) else 2.2   # a spin carries on after the bars come back
	yaw_rate = move_toward(yaw_rate, want_yaw, yaw_acc * dt)
	var dyaw := yaw_rate * dt
	heading += dyaw
	# the skis hold the travel to the new heading up to their grip; past it the sled slides and scrubs speed
	var f0 := speed
	speed += lat * dyaw                          # the velocity keeps its direction while the frame turns under it ...
	lat -= f0 * dyaw                             # ... momentum keeps going the old way: outward (right of a left turn)
	var hold := minf(absf(lat), grip * dt)
	lat -= signf(lat) * hold
	var slip_max := ICE_SLIP_MAX if on_ice else SLIP_MAX
	var cap_l := slip_max * absf(speed)
	if on_ice: cap_l = maxf(cap_l, absf(lat))   # on ice a sideways skate outlives the forward speed
	lat = clampf(lat, -cap_l, cap_l)   # a slide, never a spin
	if absf(lat) > 0.05: speed = move_toward(speed, 0.0, absf(lat) * (0.15 if on_ice else 0.6) * dt)   # sliding sideways bleeds speed
	lat = move_toward(lat, 0.0, ((0.9 + 0.3 * absf(lat)) if on_ice else (2.0 + absf(lat))) * dt) if absf(speed) < 1.0 else lat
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
	if rider != null and "fov_kick" in rider:   # speed reads in the frame: up to +9 deg at the top of the road
		rider.set("fov_kick", lerpf(float(rider.get("fov_kick")), 9.0 * clampf((absf(speed) - 8.0) / (MAX_ROAD - 8.0), 0.0, 1.0), clampf(dt * 2.0, 0.0, 1.0)))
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

## W25 S11: what the skis and track stand on - the lake ice where it is frozen (Troy: the sled sank through the ice
## sheet: it used the bare terrain, i.e. the lake bed), the road's rendered surface and bridge decks (walk ribbons),
## else the terrain.
func _gnd(x: float, z: float) -> float:
	var h: float = world._ground_y(x, z)
	var probe: float = (global_position.y if is_finite(global_position.y) else h) + 0.5
	var ribbons = world.player.get("walk_ribbons") if world.player != null else null
	if ribbons is Array:
		for r in ribbons:
			if r == null or not r.has_method("floor_at_world"): continue
			var f: float = r.call("floor_at_world", Vector3(x, probe, z), h)
			if not is_nan(f) and f > h: h = f
	return h

## W25 S10/S11 (Troy: "stuck to the ground", then "more like the motocross games - weight and air time"): a sprung
## chassis. The hull is a mass on a spring-damper over the four contact points: approach a kicker and the spring
## loads up; at the lip the ground drops away and the loaded spring throws the sled up (the MX "pop"), and Space
## held / let go at the lip pre-loads it for more. Above the contacts there is nothing holding it: a crest at speed,
## a road bank or a drift lip launches it on a real arc. In the air the sled is a heavy body with pitch inertia -
## throttle (track torque) lifts the nose, the brake drops it, a little assist settles it toward the flight path -
## and lands into the same spring: a matched landing is soaked up, a flat-to-a-downslope or nose-first one bottoms
## the 0.28 m travel and hurts.
const G := 9.8
const K_SPRING := 110.0        # per unit mass: ~1.7 Hz, sag G / K = 9 cm (a third of the travel, like a real sled)
const C_COMP := 9.0            # compression damping (soft: it swallows bumps)
const C_REB := 12.0            # rebound damping (~0.55 critical: it pops, it does not pogo)
const TRAVEL := 0.32           # m of suspension before it bottoms
const PRELOAD_A := 24.0        # m/s^2 the rider's weight-drop adds while Space is held (~0.3 m: nearly bottomed)
const AIR_GRACE := 0.08        # s off the snow before it counts as airborne (steering / drive / roost)
const PITCH_K := 140.0         # ground pitch spring / damper (terrain + weight transfer)
const PITCH_C := 20.0
const AIR_PITCH_THROTTLE := 0.75  # rad/s^2 nose-up from the spinning track (held: settles a little above the arc)
const AIR_CHOP := 0.6             # rad/s^2 nose-down off the gas (the track slows)
const NOSE_BIAS := 0.12           # rad: the engine up front - left alone it flies a touch nose-down of the arc
const NOSE_TIP := 4.8             # rad/s^2 tipping about the rear contact once the skis are off a lip (CG ~0.35 m ahead of centre)
const AIR_PITCH_BRAKE := 2.4      # rad/s^2 nose-down from braking the track
const AIR_ASSIST := 3.0           # 1/s^2 toward the flight path (game feel: a rider who does nothing lands roughly right)
const LAND_HARD := 6.5         # m/s relative impact past the suspension: damage begins
const LAND_HURT := 8.5         # the rider is hurt
const LAND_THROW := 11.0       # the rider is thrown
var airborne := false          # gameplay: off the snow longer than AIR_GRACE
var contact := true            # physics: the spring touches the snow
var vy := 0.0                  # chassis vertical speed, m/s
var pitch_rate := 0.0
var air_time := 0.0
var last_air_s := 0.0          # last flight's duration / height / impact (tests, HUD)
var last_air_h := 0.0
var last_impact := 0.0
var landings_hard := 0
var flights := 0
var bottomed := 0
var _hull_y := NAN             # chassis (sprung mass) height; at rest = ground - sag
var _g_prev := NAN
var _vg := 0.0
var _air_top := 0.0
var _off_t := 0.0
var _comp := 0.0               # visual squat (m): body and rider eye
var _preload_t := 0.0
var pops := 0
const POP_V := 3.4             # m/s up when a full pre-load is let go (a ~0.6 m hop on the flat; more off a lip)
func _settle(dt: float) -> void:
	var b := Basis(Vector3.UP, heading)
	var pts: Array[float] = []
	for o: Vector2 in [Vector2(-HALF_W, -LEN * 0.5), Vector2(HALF_W, -LEN * 0.5), Vector2(-HALF_W, LEN * 0.45), Vector2(HALF_W, LEN * 0.45)]:
		var w3: Vector3 = global_position + b * Vector3(o.x, 0, o.y)
		pts.append(_gnd(w3.x, w3.z))
	var front := (pts[0] + pts[1]) * 0.5; var back := (pts[2] + pts[3]) * 0.5
	var left := (pts[0] + pts[2]) * 0.5; var right := (pts[1] + pts[3]) * 0.5
	var tp := atan2(front - back, LEN * 0.95); var tr := atan2(left - right, HALF_W * 2.0)
	var g := (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	var sag := G / K_SPRING
	if dt <= 0.0 or is_nan(_hull_y) or (contact and absf(g - _g_prev) > 2.5):   # placed / teleported: settle, no fake fall
		_hull_y = g - sag; _g_prev = g; vy = 0.0; _vg = 0.0; airborne = false; contact = true; _off_t = 0.0
		_pitch = tp; _roll = tr; pitch_rate = 0.0
	else:
		_vg = (g - _g_prev) / dt
		_g_prev = g
		var vy0 := vy
		# pre-load: the rider crouches into the springs (Space), then stands up and unweights at the lip - the MX "pop"
		if preload_in > 0.5 and contact: _preload_t += dt
		elif _preload_t > 0.0:
			if contact and _preload_t > 0.15: vy += POP_V * clampf(_preload_t / 0.45, 0.3, 1.0); pops += 1
			_preload_t = 0.0
		var steps := 2
		var h := dt / steps
		for _i in steps:
			var x := g - _hull_y                       # compression (> 0 = the spring touches the snow)
			var a := -G
			if x > 0.0:
				var rel := vy - _vg
				a += maxf(0.0, K_SPRING * x - (C_REB if rel > 0.0 else C_COMP) * rel)
				a -= PRELOAD_A * preload_in
			vy += a * h
			_hull_y += vy * h
			if g - _hull_y > TRAVEL:                   # bottomed out: the hull hits the stops
				if vy < _vg:
					if _vg - vy > 1.0: bottomed += 1
					vy = _vg
				_hull_y = g - TRAVEL
		var touch_v := maxf(0.0, _vg - vy0)
		contact = g - _hull_y > 0.0
		_off_t = 0.0 if contact else _off_t + dt
		if not airborne and _off_t > AIR_GRACE:
			airborne = true; air_time = _off_t; _air_top = 0.0; flights += 1
		if airborne:
			air_time += dt
			_air_top = maxf(_air_top, _hull_y + sag - g)
			if contact:
				airborne = false
				_land(touch_v, absf(angle_difference(_pitch, tp)))
		# pitch: a sprung body on the snow (terrain + squat / dive), a free body with inertia in the air
		if contact:
			var weight := 0.05 * throttle * clampf(1.0 - absf(speed) / 18.0, 0.2, 1.0) - 0.06 * brake_in * clampf(absf(speed) / 6.0, 0.0, 1.0)
			# over a lip / step the front (or back) hangs in the air: the sled pivots slowly on what still touches
			# instead of snapping to the void below (that nose-dived every big jump into a crash)
			var step_k := 1.0 if absf(front - back) < 0.5 else 0.2
			pitch_rate += (PITCH_K * step_k * (tp + weight - _pitch) - PITCH_C * pitch_rate) * dt
			# W25 S12 (Troy: "it feels back heavy - the engine is up front"): when the skis run off a lip before the
			# track does, the forward CG tips the sled about its last contact (the rear) - the nose goes down before
			# it ever leaves, which is what lets a fast, front-heavy sled fly level and land on the down-slope
			var over := clampf((back - front - 0.25) / 0.5, 0.0, 1.0)
			pitch_rate -= NOSE_TIP * over * dt
			_roll = lerpf(_roll, tr, clampf(dt * 10.0, 0.0, 1.0))
		else:
			var path := atan2(vy, maxf(absf(speed), 1.0))
			var chop := AIR_CHOP if engine_on and throttle < 0.1 and brake_in < 0.1 else 0.0   # off the gas the track slows: nose dips
			pitch_rate += (AIR_PITCH_THROTTLE * throttle - AIR_PITCH_BRAKE * brake_in - chop + AIR_ASSIST * (path - NOSE_BIAS - _pitch) - 1.2 * pitch_rate) * dt
			_roll = lerpf(_roll, 0.0, clampf(dt * 1.0, 0.0, 1.0))
		_pitch += pitch_rate * dt
		_pitch = clampf(_pitch, -1.2, 1.2)
	# show: skis on the snow while in contact (the body squats on the springs), the whole sled on the arc in the air
	var x2 := g - _hull_y
	_comp = clampf((x2 - sag) * 0.8, -0.06, 0.24) if contact else 0.0
	global_position.y = g if contact else _hull_y + sag
	global_basis = Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.FORWARD, _roll - lean)
	var body := get_node_or_null("Body") as Node3D
	if body != null:
		if not body.has_meta("y0"): body.set_meta("y0", body.position.y)
		body.position.y = float(body.get_meta("y0")) - _comp

## Touchdown: `impact` = how fast the ground came up to meet the hull (m/s), `misalign` = pitch error (rad).
func _land(impact: float, misalign: float) -> void:
	last_air_s = air_time; last_air_h = _air_top; last_impact = impact
	# the springs soak ~sqrt(K) * TRAVEL (~4 m/s) of a matched landing; past that it bottoms and the rest is felt
	var hard := maxf(0.0, impact - sqrt(K_SPRING) * TRAVEL) * 1.3 + maxf(0.0, misalign - 0.2) * 6.0
	speed *= 1.0 - clampf((hard - 3.0) * 0.03, 0.0, 0.35)
	landed.emit(hard)
	_land_fx(impact, hard)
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

## Touchdown feedback: a snow-whump (+ a frame thud on a hard one), a burst of powder off the skis and track.
var _land_snd: AudioStreamPlayer3D
var _land_puff: GPUParticles3D
func _land_fx(impact: float, hard: float) -> void:
	if impact < 1.2 or world == null: return
	if _land_snd == null:
		_land_snd = AudioStreamPlayer3D.new(); add_child(_land_snd); _land_snd.unit_size = 6.0; _land_snd.max_distance = 120.0
	_land_snd.stream = Sfx.get_stream("thud" if hard > 3.0 else "bodyfall_snow")
	_land_snd.volume_db = clampf(-14.0 + impact * 2.2, -14.0, 2.0)
	_land_snd.pitch_scale = clampf(1.15 - impact * 0.05, 0.7, 1.1)
	_land_snd.play()
	if _land_puff == null:
		_land_puff = _roost("LandPuff", 90, 1.1, Vector2(0.35, 0.8), 0.5, 75.0, 2.4)
		_land_puff.one_shot = true; _land_puff.explosiveness = 0.92; _land_puff.position = Vector3(0, 0.15, 0.2)
		var pm := _land_puff.process_material as ParticleProcessMaterial
		pm.emission_box_extents = Vector3(0.6, 0.05, 1.3); pm.direction = Vector3(0, 1, 0); pm.gravity = Vector3(0, -3.0, 0)
	var pm2 := _land_puff.process_material as ParticleProcessMaterial
	pm2.initial_velocity_min = 0.8 + impact * 0.25; pm2.initial_velocity_max = 1.5 + impact * 0.5
	_land_puff.amount_ratio = clampf(impact / 7.0, 0.25, 1.0) * float(ROOST.get(last_surface, 0.7)) + 0.1
	_land_puff.restart(); _land_puff.emitting = true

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
