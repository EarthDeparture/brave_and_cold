class_name Snowmobile
extends Node3D
## W20 V0: a worn utility snowmobile (graybox). Custom kinematic controller on Terrain3D - not VehicleBody3D (wheel
## physics fights a tracked sled on a heightfield). Design: claude/w20-snowmobile-fuel-plan-2026-11-18.md.
## Its value is hauling and safer long trips, not raw speed: roads 12 m/s, powder 7, deep drifts 4 (can bog), slopes
## and trees limit it, the engine is loud (NoiseBus), and the last climb to the tower stays on foot.
const MAX_ROAD := 12.0
const MAX_TRACK := 10.0
const MAX_POWDER := 7.0
const MAX_DEEP := 4.0
const MAX_REVERSE := 2.0
const ACCEL := 3.2
const BRAKE := 7.0
const DRAG := 1.3                # coasting decel, m/s^2 (track and ski drag in snow; plus speed-dependent)
const STEER_LOW := 1.5           # rad/s at walking speed
const STEER_HIGH := 0.55         # rad/s at full speed: wide turns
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
const SEAT_EYE := Vector3(0.0, 1.50, 0.30)   # sled-local eye position when seated (sled faces -Z)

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
var _noise_t := 0.0
var _pitch := 0.0
var _roll := 0.0
var _audio: AudioStreamPlayer3D
var _gen: AudioStreamGeneratorPlayback
var _phase := 0.0
var _rpm := 0.0
var _rng := RandomNumberGenerator.new()

func setup(w: Node3D, x: float, z: float, yaw: float) -> void:
	world = w; heading = yaw; name = "Snowmobile"; _rng.seed = 20261118
	_build_model()
	var g: Vector3 = world._ground(x, z)
	global_position = g; _settle(0.0)
	_audio = AudioStreamPlayer3D.new(); add_child(_audio)
	var st := AudioStreamGenerator.new(); st.mix_rate = 22050; st.buffer_length = 0.12
	_audio.stream = st; _audio.unit_size = 9.0; _audio.max_distance = 260.0; _audio.volume_db = -6.0
	add_to_group("vehicles")

# ------------------------------------------------------------------ model (graybox, TLD palette)
func _mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; return m
func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = m
	mi.position = pos; mi.rotation = rot; parent.add_child(mi); return mi
func _build_model() -> void:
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
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false): mi.visibility_range_end = 400.0

# ------------------------------------------------------------------ riding
func can_mount(p: Node3D) -> bool:
	var d := p.global_position - global_position
	return rider == null and Vector2(d.x, d.z).length() < 2.4 and absf(d.y) < 2.6
func mount(p: Node3D) -> void:
	if rider != null: return
	rider = p; p.set("riding", self)
	engine_on = fuel_l > 0.0 and condition > 0.0
	if _audio != null and engine_on: _audio.play(); _gen = _audio.get_stream_playback()
	_seat_rider(0.0)
func dismount() -> void:
	if rider == null: return
	var p := rider; rider = null; p.set("riding", null)
	var side := global_transform.basis.x.normalized()
	var spot := global_position + side * 1.3
	if world.forest != null:
		var q: Vector2 = world.forest.resolve_trunks(spot.x, spot.z, 0.4); spot.x = q.x; spot.z = q.y
	if p.has_method("place"): p.call("place", spot.x, spot.z)
	var g: Vector3 = world._ground(spot.x, spot.z)
	p.position = Vector3(spot.x, g.y + float(p.get("eye_h")), spot.z)
	engine_on = false; speed = 0.0
	if _audio != null: _audio.stop(); _gen = null

func _seat_rider(dyaw: float) -> void:
	if rider == null: return
	rider.set("yaw", float(rider.get("yaw")) + dyaw)
	rider.position = to_global(SEAT_EYE)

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
	# longitudinal
	if throttle > 0.0 and speed < vmax:
		speed = minf(vmax, speed + ACCEL * throttle * dt * (1.0 if last_surface != "deep" else 0.5))
	elif brake_in > 0.0:
		speed = speed - BRAKE * dt if speed > 0.0 else maxf(-MAX_REVERSE, speed - 1.2 * dt * float(engine_on))
	else:
		speed = move_toward(speed, 0.0, (DRAG + 0.04 * speed * speed) * dt)
	if speed > vmax: speed = move_toward(speed, vmax, (BRAKE * 0.6 if grade > CLIMB_SOFT else DRAG * 4.0) * dt)
	speed -= 9.8 * (gf.y - gr.y) / LEN * 0.35 * dt   # gravity along the slope (slides back off a wall it cannot climb)
	# steering: tighter at low speed, none when stopped; skis bite less on ice
	var k := clampf(absf(speed) / 2.0, 0.0, 1.0) * lerpf(STEER_LOW, STEER_HIGH, clampf(absf(speed) / MAX_ROAD, 0.0, 1.0))
	if last_surface == "ice": k *= 0.6
	var dyaw := steer_in * k * dt * signf(speed if speed != 0.0 else 1.0)
	heading += dyaw
	# move + collide
	var step := fwd * speed * dt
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
			engine_on = false
			if rider != null: world._say("The engine coughs and dies. Out of fuel.")
		if world.snow != null: world.snow.trample(p.x, p.z, 0.6)
		_noise_t -= dt
		if _noise_t <= 0.0 and world.noise_bus != null:
			_noise_t = 0.5; world.noise_bus.emit_noise(global_position, lerpf(NOISE_IDLE, NOISE_FULL, maxf(throttle, absf(speed) / MAX_ROAD)), self)
	_seat_rider(dyaw)
	_engine_audio(dt)
	var lampm := ((get_node("Body/Headlamp") as MeshInstance3D).material_override as StandardMaterial3D)
	lampm.emission_energy_multiplier = 2.0 if engine_on else 0.0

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
func _settle(dt: float) -> void:
	var b := Basis(Vector3.UP, heading)
	var pts: Array[float] = []
	for o: Vector2 in [Vector2(-HALF_W, -LEN * 0.5), Vector2(HALF_W, -LEN * 0.5), Vector2(-HALF_W, LEN * 0.45), Vector2(HALF_W, LEN * 0.45)]:
		var w3: Vector3 = global_position + b * Vector3(o.x, 0, o.y)
		pts.append(float(world._ground(w3.x, w3.z).y))
	var front := (pts[0] + pts[1]) * 0.5; var back := (pts[2] + pts[3]) * 0.5
	var left := (pts[0] + pts[2]) * 0.5; var right := (pts[1] + pts[3]) * 0.5
	var tp := atan2(front - back, LEN * 0.95); var tr := atan2(left - right, HALF_W * 2.0)
	var k := 1.0 if dt <= 0.0 else clampf(dt * 10.0, 0.0, 1.0)
	_pitch = lerpf(_pitch, tp, k); _roll = lerpf(_roll, tr, k)
	global_position.y = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	global_basis = Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.FORWARD, _roll)

## Procedural two-stroke buzz: a pulse train whose rate follows the revs (placeholder until recorded audio, V4).
func _engine_audio(dt: float) -> void:
	if _gen == null or not engine_on: return
	var target := 0.25 + 0.75 * maxf(throttle * 0.8, absf(speed) / MAX_ROAD)
	_rpm = lerpf(_rpm, target, clampf(dt * 3.0, 0.0, 1.0))
	var f := 28.0 + 95.0 * _rpm
	var n := _gen.get_frames_available()
	for i in n:
		_phase = fposmod(_phase + f / 22050.0, 1.0)
		var s := (1.0 - _phase * 2.0) * 0.18 + (0.2 if _phase < 0.12 else 0.0) + _rng.randf_range(-0.05, 0.05) * _rpm
		_gen.push_frame(Vector2(s, s))

func to_dict() -> Dictionary:
	return {"x": global_position.x, "z": global_position.z, "heading": heading, "fuel": fuel_l, "condition": condition}
