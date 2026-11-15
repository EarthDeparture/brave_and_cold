class_name Deer
extends Node3D
## Huntable deer: grazes, bolts when it sees/hears the player (gunshots carry far), slowed by deep snow like everything else.
## Dead deer leave a carcass that can be harvested for venison.

enum State { GRAZE, ALERT, FLEE, DEAD }
signal damaged   # for GameAudio
signal died

const STAG_MODEL := "res://assets/models/animals/deer_rig.glb"   # R7 deer v3.1 (TLD refs): stag, big rack
const DOE_MODEL := "res://assets/models/animals/doe_rig.glb"     # doe: grey-brown, white throat, no antlers
const DOE_SHARE := 0.6
static var force_variant := ""   # "stag" / "doe" for captures and tests
var MODEL := STAG_MODEL
var is_stag := true
## R7 (tools/blender/gen_deer_rig.py + deer_anim.py). Locomotion clips are authored for these speeds at 1x.
const CLIP_SPEED := {"walk": 0.62, "trot": 2.22, "bound": 5.28}   # = deer_anim CLIP_SPEED (walk was 0.67: hooves slid 9 %)
const TURN_W := 0.69   # deer_anim turn_rate(28): see Wolf.turn_w
const LOOP_CLIPS := ["idle", "turn_l", "turn_r", "graze", "alert", "walk", "trot", "bound"]
const RIG_LIMBS := {"deer_leg_fl": "forearm.L", "deer_leg_fr": "forearm.R", "deer_leg_bl": "shin.L",
	"deer_leg_br": "shin.R", "deer_head": "head", "deer_neck": "neck1"}
var rigged := false
var anim: AnimationPlayer
var skel: Skeleton3D
var clip := ""
var _once_t := 0.0
var _browse_t := 0.0      # grazing <-> standing looking round
var _browsing := true
const GRAZE_SPEED := 0.8
const FLEE_SPEED := 9.0
const SIGHT_RANGE := 38.0
const MEAT_YIELD := 3

var terrain: Terrain3D
var snow: SnowField
var player: Player
var forest: ForestScatter
var state: State = State.GRAZE
var hp := 60.0
var speed_now := 0.0
var harvested := false
var bleed := false  # wounded: loses hp and leaves a blood trail
var _blood_d := 0.0
var _blood_next := 1.5
var _pool_t := 0.0
const BLEED_HP_S := 0.65   # a wounded deer runs, then staggers on and beds down: a ~150-250 m blood trail
const BED_HP := 12.0
var _target := Vector3.ZERO
var _state_t := 0.0
var _threat := Vector3.ZERO
var _phase := 0.0
var _legs: Dictionary = {}
var _lows: Dictionary = {}   # X2: lower legs (knee / hock down)
var _tail: Node3D
var _model: Node3D
var _rng := RandomNumberGenerator.new()


func setup(t: Terrain3D, s: SnowField, p: Player, f: ForestScatter, bus: NoiseBus, seed_value: int) -> void:
	terrain = t
	snow = s
	player = p
	forest = f
	_rng.seed = seed_value
	is_stag = _rng.randf() >= DOE_SHARE if force_variant == "" else force_variant == "stag"
	MODEL = STAG_MODEL if is_stag else DOE_MODEL
	bus.noise.connect(_on_noise)
	_model = (load(MODEL) as PackedScene).instantiate()
	add_child(_model)
	var mat := Wolf.fur_material(1.0)   # X3: soft fur look
	rigged = MODEL.ends_with("_rig.glb")
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = Zombie.ACTOR_LAYER   # track decals stay on the ground
		if rigged:   # painted diffuse: the shader's strands only add a little; rim takes the coat colour
			var src := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
			if src != null and src.albedo_texture != null:
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				mat.set_shader_parameter("use_tex", 1.0)
				mat.set_shader_parameter("strand", 0.4)
				mat.set_shader_parameter("rim_tint", 1.0)
				mat.set_shader_parameter("rim", 0.12)
		(mi as MeshInstance3D).material_override = mat
	if rigged:
		_setup_rig()
	else:
		for n in ["fl", "fr", "bl", "br"]:
			_legs[n] = _model.find_child("deer_leg_" + n, true, false)
			_lows[n] = _model.find_child("deer_leg_" + n + "_lo", true, false)
		_tail = _model.find_child("deer_tail", true, false)
	add_to_group("prey")
	_pick_graze()


func _setup_rig() -> void:
	_model.position.y = Wolf.FOOT_LIFT   # the drawn snow sits above the height data (see Wolf.FOOT_LIFT)
	_last_yaw = rotation.y
	anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := _model.find_children("*", "Skeleton3D", true, false)
	skel = sk[0] as Skeleton3D if not sk.is_empty() else null
	if anim != null:
		for n: String in LOOP_CLIPS:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_play("graze", 0.0)
		anim.seek(_rng.randf() * 4.0, true)
	_browse_t = _rng.randf_range(6.0, 16.0)
	if skel != null:
		for nm: String in RIG_LIMBS:
			var ba := BoneAttachment3D.new()
			ba.bone_name = RIG_LIMBS[nm]
			skel.add_child(ba)
			var limb := Node3D.new()   # limb space -Y runs down the bone (HitZones offsets are written that way)
			limb.name = nm
			limb.basis = Basis(Vector3.RIGHT, PI)
			ba.add_child(limb)


func _play(n: String, blend: float = 0.3) -> void:
	if anim == null or not anim.has_animation(n):
		return
	if n != clip:
		anim.play(n, blend)
		clip = n


func play_once(n: String) -> void:
	if anim == null or not anim.has_animation(n):
		return
	clip = ""
	_play(n, 0.08)
	anim.speed_scale = 1.0
	_once_t = anim.get_animation(n).length - 0.08


## Grazing deer: head down most of the time, now and then standing to look round; alarmed: frozen head-high with a
## stamp; flight: the bound with the tail flagged; a wounded deer staggers at a trot / walk.
func _animate_rig(delta: float) -> void:
	if anim == null:
		return
	_body_attitude(delta)
	if _once_t > 0.0:
		_once_t -= delta
		return
	var want := "idle"
	if state == State.FLEE or speed_now > 1.4:
		want = "bound" if speed_now > 3.6 else "trot"
	elif state == State.ALERT:
		want = "alert"
	elif speed_now > 0.12:
		want = "walk"
	else:
		_browse_t -= delta
		if _browse_t <= 0.0:
			_browsing = not _browsing
			_browse_t = _rng.randf_range(10.0, 22.0) if _browsing else _rng.randf_range(4.0, 8.0)
		want = "graze" if _browsing and not bleed else "idle"
		if absf(turn_rate) > Wolf.TURN_STEP:   # turning on the spot: it pivots, hooves stepping round
			want = Wolf.turn_clip(turn_rate)
	_play(want)
	if want.begins_with("turn_"):
		anim.speed_scale = clampf(absf(turn_rate) / TURN_W, 0.6, 3.0)
	else:
		anim.speed_scale = clampf(speed_now / float(CLIP_SPEED[want]), 0.55, 2.0) if CLIP_SPEED.has(want) else 1.0


var _last_yaw := 0.0
var turn_rate := 0.0
var lean := 0.0
var slope_pitch := 0.0
## Same as the wolf: lean into turns at speed, pitch with the ground slope.
func _body_attitude(delta: float) -> void:
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.0001)
	_last_yaw = rotation.y
	turn_rate = lerpf(turn_rate, yaw_rate, minf(1.0, delta * 10.0))
	lean = lerpf(lean, clampf(yaw_rate * speed_now * 0.04, -0.22, 0.22), minf(1.0, delta * 6.0))
	var want_pitch := 0.0
	if terrain != null and terrain.data != null:
		var f := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * 0.75
		var hf: float = terrain.data.get_height(global_position + f)
		var hb: float = terrain.data.get_height(global_position - f)
		if not is_nan(hf) and not is_nan(hb):
			want_pitch = clampf(atan2(hf - hb, 1.5), -0.38, 0.38)
	slope_pitch = lerpf(slope_pitch, want_pitch, minf(1.0, delta * 8.0))
	_model.rotation = Vector3(slope_pitch, 0.0, lean)
	_model.position.y = Wolf.FOOT_LIFT


func _pick_graze() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(4.0, 14.0)
	_target = global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)


func _on_noise(pos: Vector3, radius: float, source: Object) -> void:
	if state == State.DEAD or source == self:
		return
	if global_position.distance_to(pos) <= radius:
		_threat = pos
		if state != State.FLEE:
			_set_state(State.ALERT)


func _set_state(s: State) -> void:
	state = s
	_state_t = 0.0


func hit(dmg: float, from: Vector3) -> void:
	if state == State.DEAD:
		return
	hp -= dmg
	_threat = from
	if hp <= 0.0:
		_die()
	else:
		damaged.emit()
		if rigged: play_once("hit")
		if dmg >= 15.0:
			bleed = true
		var away := global_position - from
		away.y = 0.0
		if away.length() < 0.1: away = Vector3(1, 0, 0)
		_target = global_position + away.normalized() * 80.0   # bolt AWAY from the shot (it used to run to its old graze spot)
		_set_state(State.FLEE)


func _die() -> void:
	state = State.DEAD
	died.emit()
	remove_from_group("prey")
	add_to_group("carcasses")
	set_meta("born", Time.get_ticks_msec())
	set_meta("food_age_s",0.0)
	speed_now = 0.0
	if rigged and anim != null:
		play_once("death")   # falls onto its side in the clip and holds the last frame
		_once_t = 1e9
	else:
		var tw := create_tween()
		tw.tween_property(self, "rotation:z", PI / 2.0, 0.45)
	Carcass.blood(get_parent(), global_position, 1.1)


func _sees_player() -> bool:
	var to := player.position - global_position
	to.y = 0.0
	var d := to.length()
	var rng_m := SIGHT_RANGE * (0.5 if player.crouching else 1.0)
	if d >= rng_m:return false
	if d <= 4.0:return true
	if forest != null:
		var trunks:=forest.trunks_on_segment(global_position.x,global_position.z,player.position.x,player.position.z)
		if d > rng_m*maxf(.15,1-.25*trunks):return false
	# Use the same actual terrain supporting the animal, sampled along the
	# sightline. Being close on the other side of a ridge is not visible.
	if terrain != null and terrain.data != null:
		var eye:=global_position+Vector3.UP*1.15
		var steps:=maxi(2,int(ceil(d/2.0)))
		for i in range(1,steps):
			var point:=eye.lerp(player.position,float(i)/steps)
			var ground:float=terrain.data.get_height(point)
			if not is_nan(ground) and ground>point.y-.08:return false
	return true


## PF5 (W19o) simulation LOD: an animal past 150 m from the player thinks and animates every 4th frame (every
## 12th past 400 m) with the summed delta, its AnimationPlayer stepped by hand. 11 animals 1-1.4 km away cost 3.5 ms
## a frame at full rate (profile_airfield animals); inside 150 m nothing changes.
const SIM_NEAR := 150.0
const SIM_FAR := 400.0
var _sim_acc := 0.0
var _sim_n := -1
var _anim_manual := false
var sim_ticks := 0   # tests: AI steps taken
func _process(delta: float) -> void:
	if _sim_n < 0: _sim_n = int(get_instance_id() % 12)   # stagger the ticks across frames
	var every := 1
	if player != null and state != State.DEAD:
		var dd := global_position.distance_squared_to(player.global_position)
		if player.cam != null:   # through a scope a far animal is near on screen: judge by apparent distance
			var z := clampf(player.cam.fov / 70.0, 0.05, 1.0); dd *= z * z
		every = 1 if dd < SIM_NEAR * SIM_NEAR else (4 if dd < SIM_FAR * SIM_FAR else 12)
	var manual := every > 1 and anim != null
	if manual != _anim_manual and anim != null:
		_anim_manual = manual
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_sim_acc += delta
	_sim_n += 1
	if _sim_n < every: return
	var dt := _sim_acc
	_sim_acc = 0.0; _sim_n = 0
	_sim(dt)
	sim_ticks += 1
	if _anim_manual and anim != null and is_instance_valid(anim): anim.advance(dt)


func _sim(delta: float) -> void:
	if terrain == null or terrain.data == null or player == null:
		return
	if state == State.DEAD:
		return
	if bleed:
		hp -= BLEED_HP_S * delta
		_blood_d += speed_now * delta
		if _blood_d > _blood_next:
			_blood_d = 0.0
			_blood_next = _rng.randf_range(1.0, 2.6)
			Carcass.blood(get_parent(), global_position + Vector3(_rng.randf_range(-0.2, 0.2), 0, _rng.randf_range(-0.2, 0.2)), _rng.randf_range(0.22, 0.48))
		if speed_now < 0.2:   # standing / bedded: it pools
			_pool_t += delta
			if _pool_t > 4.0:
				_pool_t = 0.0
				Carcass.blood(get_parent(), global_position, _rng.randf_range(0.35, 0.55))
		if hp <= 0.0:
			_die()
			return
	_state_t += delta
	var want := 0.0
	if state == State.GRAZE and _sees_player():
		_threat = player.position
		_set_state(State.ALERT)
	match state:
		State.GRAZE when bleed:   # wounded: staggers on away from where it was hit, then beds down to die
			var away := global_position - _threat
			away.y = 0.0
			if away.length() < 0.1: away = Vector3(1, 0, 0)
			_target = global_position + away.normalized() * 20.0
			want = 2.2 if hp > BED_HP else 0.0
		State.GRAZE:
			var dd := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
			if dd < 1.0 or _state_t > 12.0:
				if _state_t > 5.0:
					_pick_graze()
					_state_t = 0.0
			else:
				want = GRAZE_SPEED
		State.ALERT:
			_face(_threat, delta, 6.0)
			if _state_t > 0.8:
				var away := global_position - _threat
				away.y = 0.0
				_target = global_position + away.normalized() * 80.0
				_set_state(State.FLEE)
		State.FLEE:
			want = FLEE_SPEED
			if _state_t > 9.0 and global_position.distance_to(player.position) > 55.0:
				_set_state(State.GRAZE)
				_pick_graze()
	_move(want, delta)
	_animate(delta)


func _face(p: Vector3, delta: float, rate: float) -> void:   # standing turn capped as Wolf._face
	var d := p - global_position
	var step := wrapf(atan2(-d.x, -d.z) - rotation.y, -PI, PI) * minf(1.0, delta * rate)
	if speed_now < Wolf.STAND_TURN_SPEED and rigged:
		var cap := TURN_W * Wolf.STAND_TURN_X * delta
		step = clampf(step, -cap, cap)
	rotation.y += step


func _move(want: float, delta: float) -> void:
	var pos := global_position
	var mult := pow(snow.zombie_speed_mult(pos.x, pos.z), 0.5)
	speed_now = lerpf(speed_now, want * mult, minf(1.0, delta * 5.0))
	if speed_now > 0.05:
		_face(_target, delta, 6.0)
		var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var np := pos + fwd * speed_now * delta
		np.y = pos.y
		if forest != null:
			var q := forest.resolve_trunks(np.x, np.z, 0.4)
			np.x = q.x
			np.z = q.y
		np.x = clampf(np.x, -980.0, 980.0)
		np.z = clampf(np.z, -980.0, 980.0)
		var road_q:=RoadNet.resolve_actor(np,pos,.4)
		np.x=road_q.x;np.z=road_q.y
		pos = np
	var h: float = RoadNet.lift(IceField.lift(terrain.data.get_height(Vector3(pos.x, 0.0, pos.z)), pos.x, pos.z),pos.x,pos.z,pos.y)
	if not is_nan(h):
		pos.y = lerpf(pos.y, h, minf(1.0, delta * 14.0))
	global_position = pos


func _animate(delta: float) -> void:
	if rigged:
		_animate_rig(delta)
		return
	_phase += delta * speed_now * 2.6
	var amp := clampf(speed_now / FLEE_SPEED, 0.0, 1.0) * 0.55 + (0.18 if speed_now > 0.1 else 0.0)   # X2: knees fold too
	var s := sin(_phase) * amp
	if _legs.get("fl") != null:
		(_legs["fl"] as Node3D).rotation.x = s
		(_legs["br"] as Node3D).rotation.x = s
		(_legs["fr"] as Node3D).rotation.x = -s
		(_legs["bl"] as Node3D).rotation.x = -s
	for n: String in ["fl", "fr", "bl", "br"]:   # X2: knees fold on the forward swing (the high-stepping deer gait)
		var lo := _lows.get(n) as Node3D
		if lo == null: continue
		var p := _phase if (n == "fl" or n == "br") else _phase + PI
		var swing := maxf(0.0, cos(p)) * amp
		lo.rotation.x = -1.3 * swing if n[0] == "f" else 0.6 * swing
	if _tail != null:
		_tail.rotation.x = -0.3 + (0.6 if state == State.FLEE else 0.0)


func is_dead() -> bool:
	return state == State.DEAD
